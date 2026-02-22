# Alpha Vantage API Client
# Fallback data source for tickers with incomplete FMP data.
# Fetches income statement and balance sheet, normalizes to FMP schema.

#' Check AV API Response for Errors
#'
#' AV returns HTTP 200 even on errors, embedding messages in JSON keys like
#' "Error Message", "Note" (rate limit), or "Information".
#'
#' @param response Parsed JSON list from AV API
#' @param ticker Ticker symbol (for logging)
#' @param endpoint Which endpoint was called (for logging)
av_check_response <- function(response, ticker, endpoint) {
  # AV embeds errors in these keys instead of using HTTP status codes
  error_keys <- c("Error Message", "Note", "Information")
  messages <- character()

  for (key in error_keys) {
    if (!is.null(response[[key]])) {
      msg <- response[[key]]
      cli::cli_alert_warning(
        "AV API {endpoint} for {.val {ticker}}: {msg}"
      )
      messages <- c(messages, paste0(key, ": ", msg))
    }
  }

  messages
}

#' Fetch Raw Data from Alpha Vantage API
#'
#' @param ticker Stock ticker symbol
#' @param api_key Alpha Vantage API key (default: AV_API_KEY env var)
#' @return List with raw $income_statement and $balance_sheet JSON
av_fetch_raw <- function(ticker, api_key = Sys.getenv("AV_API_KEY")) {
  if (api_key == "") {
    stop(
      "AV_API_KEY not found in environment.\n",
      "Set it in your .Renviron file:\n",
      "  AV_API_KEY='your_key_here'"
    )
  }

  base_url <- "https://www.alphavantage.co/query"

  cli::cli_h3("Fetching Alpha Vantage data for {.val {ticker}}")

  cli::cli_alert_info("Requesting INCOME_STATEMENT...")
  income_statement <- httr2::request(base_url) |>
    httr2::req_url_query(
      `function` = "INCOME_STATEMENT",
      symbol = ticker,
      apikey = api_key
    ) |>
    httr2::req_timeout(30) |>
    httr2::req_retry(max_tries = 3, backoff = ~2) |>
    httr2::req_perform() |>
    httr2::resp_body_json()

  # Check for AV API-level errors (e.g. rate limit, invalid key, bad symbol)
  is_api_errors <- av_check_response(income_statement, ticker, "INCOME_STATEMENT")

  # AV free tier: 5 calls/min — wait between requests
  Sys.sleep(2)

  cli::cli_alert_info("Requesting BALANCE_SHEET...")
  balance_sheet <- httr2::request(base_url) |>
    httr2::req_url_query(
      `function` = "BALANCE_SHEET",
      symbol = ticker,
      apikey = api_key
    ) |>
    httr2::req_timeout(30) |>
    httr2::req_retry(max_tries = 3, backoff = ~2) |>
    httr2::req_perform() |>
    httr2::resp_body_json()

  bs_api_errors <- av_check_response(balance_sheet, ticker, "BALANCE_SHEET")

  api_errors <- c(
    if (length(is_api_errors) > 0) setNames(is_api_errors, rep("INCOME_STATEMENT", length(is_api_errors))),
    if (length(bs_api_errors) > 0) setNames(bs_api_errors, rep("BALANCE_SHEET", length(bs_api_errors)))
  )

  list(
    income_statement = income_statement,
    balance_sheet = balance_sheet,
    api_errors = api_errors
  )
}

#' Normalize AV Income Statement to FMP Schema
#'
#' Converts AV annualReports list to a tibble with FMP-compatible column names.
#' AV returns all values as strings; this coerces numeric fields.
#'
#' @param av_annual_reports List of annual report entries from AV API
#' @param years Number of years to keep
#' @return Tibble matching FMP income statement schema, or NULL if no data
av_normalize_income_statement <- function(av_annual_reports, years = 3) {
  if (is.null(av_annual_reports) || length(av_annual_reports) == 0) {
    return(NULL)
  }

  # Convert list of lists to tibble
  raw <- dplyr::bind_rows(lapply(av_annual_reports, as.data.frame))

  # Rename AV → FMP field names
  rename_map <- c(
    # AV name = FMP name
    "totalRevenue" = "revenue",
    "costofGoodsAndServicesSold" = "costAndExpenses",
    "sellingGeneralAndAdministrative" = "sellingGeneralAndAdministrativeExpenses",
    "researchAndDevelopment" = "researchAndDevelopmentExpenses"
  )

  for (av_name in names(rename_map)) {
    fmp_name <- rename_map[[av_name]]
    if (fmp_name %in% names(raw) && !(av_name %in% names(raw))) {
      names(raw)[names(raw) == fmp_name] <- av_name
    }
  }

  # Derive fiscalYear from fiscalDateEnding
  if ("fiscalDateEnding" %in% names(raw)) {
    raw$fiscalYear <- as.integer(substr(raw$fiscalDateEnding, 1, 4))
  }

  # Coerce numeric fields (AV returns everything as character)
  numeric_cols <- setdiff(
    names(raw),
    c("fiscalDateEnding", "reportedCurrency", "fiscalYear")
  )
  for (col in numeric_cols) {
    if (col %in% names(raw)) {
      raw[[col]] <- suppressWarnings(as.numeric(raw[[col]]))
    }
  }

  # Sort descending by fiscal year (most recent first) — matches FMP ordering
  result <- raw |>
    dplyr::arrange(dplyr::desc(fiscalYear)) |>
    utils::head(years)

  tibble::as_tibble(result)
}

#' Normalize AV Balance Sheet to FMP Schema
#'
#' @param av_annual_reports List of annual report entries from AV API
#' @param years Number of years to keep
#' @return Tibble matching FMP balance sheet schema, or NULL if no data
av_normalize_balance_sheet <- function(av_annual_reports, years = 3) {
  if (is.null(av_annual_reports) || length(av_annual_reports) == 0) {
    return(NULL)
  }

  raw <- dplyr::bind_rows(lapply(av_annual_reports, as.data.frame))

  # Derive fiscalYear from fiscalDateEnding
  if ("fiscalDateEnding" %in% names(raw)) {
    raw$fiscalYear <- as.integer(substr(raw$fiscalDateEnding, 1, 4))
  }

  # Coerce numeric fields
  numeric_cols <- setdiff(
    names(raw),
    c("fiscalDateEnding", "reportedCurrency", "fiscalYear")
  )
  for (col in numeric_cols) {
    if (col %in% names(raw)) {
      raw[[col]] <- suppressWarnings(as.numeric(raw[[col]]))
    }
  }

  result <- raw |>
    dplyr::arrange(dplyr::desc(fiscalYear)) |>
    utils::head(years)

  tibble::as_tibble(result)
}

#' Fetch and Normalize Company Financials from Alpha Vantage
#'
#' Fetches income statement and balance sheet from AV, normalizes to FMP schema.
#' Does NOT fetch stock data — that's already available from the original FMP fetch.
#' The backfill function preserves existing stock_data from the FMP financial_data object.
#'
#' @param ticker Stock ticker symbol
#' @param years Number of years of historical data
#' @param api_key Alpha Vantage API key
#' @return List with ticker, income_statement, balance_sheet, errors, fetch_date
#' @export
av_fetch_company_financials <- function(
  ticker,
  years = 3,
  api_key = Sys.getenv("AV_API_KEY")
) {
  # Fetch raw data outside tryCatch so api_errors are accessible in error handler
  av_raw <- tryCatch(
    av_fetch_raw(ticker, api_key = api_key),
    error = function(e) {
      cli::cli_alert_danger(
        "Failed to fetch Alpha Vantage data for {.val {ticker}}: {e$message}"
      )
      return(list(api_errors = e$message))
    }
  )

  tryCatch(
    {
      # Normalize each statement independently
      income_statement <- av_normalize_income_statement(
        av_raw$income_statement$annualReports,
        years = years
      )
      balance_sheet <- av_normalize_balance_sheet(
        av_raw$balance_sheet$annualReports,
        years = years
      )

      # Track which statements we got
      errors <- character()
      has_is <- !is.null(income_statement) && nrow(income_statement) > 0
      has_bs <- !is.null(balance_sheet) && nrow(balance_sheet) > 0

      if (!has_is) {
        errors <- c(errors, "No income statement data")
        cli::cli_alert_danger("No income statement data for {.val {ticker}}")
      } else {
        cli::cli_alert_success(
          "Income statement: {nrow(income_statement)} years"
        )
      }

      if (!has_bs) {
        errors <- c(errors, "No balance sheet data")
        cli::cli_alert_danger("No balance sheet data for {.val {ticker}}")
      } else {
        cli::cli_alert_success("Balance sheet: {nrow(balance_sheet)} years")
      }

      # Fail only if we got nothing at all
      if (!has_is && !has_bs) {
        stop("No financial data returned from Alpha Vantage")
      }

      result <- list(
        ticker = ticker,
        income_statement = if (has_is) income_statement else NULL,
        balance_sheet = if (has_bs) balance_sheet else NULL,
        fetch_date = Sys.Date()
      )

      if (length(errors) > 0) result$data_errors <- errors
      if (length(av_raw$api_errors) > 0) result$api_errors <- av_raw$api_errors

      result
    },
    error = function(e) {
      cli::cli_alert_danger(
        "Failed to fetch Alpha Vantage data for {.val {ticker}}: {e$message}"
      )
      result <- list(
        ticker = ticker,
        data_errors = e$message,
        fetch_date = Sys.Date()
      )
      # Preserve api_errors so rate limit detection works downstream
      if (length(av_raw$api_errors) > 0) result$api_errors <- av_raw$api_errors
      result
    }
  )
}
