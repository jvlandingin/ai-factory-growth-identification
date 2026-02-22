# Financial Modeling Prep API Client
# Uses the new "stable" endpoint structure (not legacy v3)

#' Get FMP API Key from Environment
#'
#' @return API key string
#' @export
get_fmp_api_key <- function() {
  api_key <- Sys.getenv("FMP_API_KEY")
  if (api_key == "") {
    stop(
      "FMP_API_KEY not found in environment.\n",
      "Set it in your .Renviron file:\n",
      "  FMP_API_KEY='your_key_here'\n",
      "Then restart R session."
    )
  }
  api_key
}

#' Fetch Income Statement from FMP API (stable endpoint)
#'
#' @param symbol Stock ticker symbol (e.g., "AAPL", "NVDA")
#' @param limit Number of periods to fetch (default: 5 for 5 years)
#' @param period "annual" or "quarter" (default: "annual")
#' @return List of income statement data
#' @export
fmp_get_income_statement <- function(symbol, limit = 5, period = "annual") {
  api_key <- get_fmp_api_key()

  # New stable endpoint structure
  url <- "https://financialmodelingprep.com/stable/income-statement"

  # Make request with error handling, retry, and timeout
  response <- httr2::request(url) %>%
    httr2::req_url_query(
      symbol = symbol,
      limit = limit,
      period = period,
      apikey = api_key
    ) %>%
    httr2::req_timeout(30) %>% # 30 second timeout
    httr2::req_retry(max_tries = 3, backoff = ~2) %>% # Retry with exponential backoff
    httr2::req_error(is_error = \(resp) FALSE) %>% # Don't auto-throw on HTTP errors
    httr2::req_perform()

  # Check HTTP status
  status <- httr2::resp_status(response)

  if (status == 429) {
    # Rate limit exceeded
    stop(sprintf(
      "FMP API rate limit exceeded for %s. Free tier: 250 calls/day. Please wait and try again later.",
      symbol
    ))
  } else if (status == 404) {
    stop(sprintf(
      "Symbol '%s' not found. Ticker may be invalid or delisted.",
      symbol
    ))
  } else if (status == 403) {
    stop(sprintf(
      "FMP API access forbidden for %s. Check your API key and subscription status.",
      symbol
    ))
  } else if (status != 200) {
    body <- httr2::resp_body_string(response)
    stop(sprintf(
      "FMP API error %d for %s: %s",
      status,
      symbol,
      substr(body, 1, 200) # First 200 chars of error message
    ))
  }

  # Check rate limit headers (if available)
  rate_limit_remaining <- httr2::resp_header(response, "X-RateLimit-Remaining")
  if (!is.null(rate_limit_remaining)) {
    remaining <- as.integer(rate_limit_remaining)
    if (remaining < 20) {
      warning(sprintf(
        "FMP API rate limit low: %d calls remaining today",
        remaining
      ))
    }
  }

  # Parse JSON response
  data <- httr2::resp_body_json(response, simplifyVector = TRUE)

  # Validate response is not empty
  if (length(data) == 0 || (is.data.frame(data) && nrow(data) == 0)) {
    stop(sprintf(
      "No income statement data returned for '%s'. Ticker may be invalid, delisted, or have no financial filings.",
      symbol
    ))
  }

  # Return as tibble
  tibble::as_tibble(data)
}

#' Fetch Balance Sheet from FMP API (stable endpoint)
#'
#' @param symbol Stock ticker symbol
#' @param limit Number of periods to fetch (default: 5)
#' @param period "annual" or "quarter" (default: "annual")
#' @return List of balance sheet data
#' @export
fmp_get_balance_sheet <- function(symbol, limit = 5, period = "annual") {
  api_key <- get_fmp_api_key()

  url <- "https://financialmodelingprep.com/stable/balance-sheet-statement"

  response <- httr2::request(url) %>%
    httr2::req_url_query(
      symbol = symbol,
      limit = limit,
      period = period,
      apikey = api_key
    ) %>%
    httr2::req_timeout(30) %>%
    httr2::req_retry(max_tries = 3, backoff = ~2) %>%
    httr2::req_error(is_error = \(resp) FALSE) %>%
    httr2::req_perform()

  # Check HTTP status
  status <- httr2::resp_status(response)
  if (status != 200) {
    if (status == 429) {
      stop("FMP API rate limit exceeded. Please wait and try again later.")
    }
    stop(sprintf(
      "FMP API error %d for %s: %s",
      status,
      symbol,
      httr2::resp_body_string(response)
    ))
  }

  data <- httr2::resp_body_json(response, simplifyVector = TRUE)

  # Validate response
  if (length(data) == 0 || (is.data.frame(data) && nrow(data) == 0)) {
    stop(sprintf(
      "No balance sheet data returned for '%s'.",
      symbol
    ))
  }

  tibble::as_tibble(data)
}

#' Fetch Company Profile from FMP API (stable endpoint)
#'
#' @param symbol Stock ticker symbol
#' @return List with company profile data
#' @export
fmp_get_profile <- function(symbol) {
  api_key <- get_fmp_api_key()

  url <- "https://financialmodelingprep.com/stable/profile"

  response <- httr2::request(url) %>%
    httr2::req_url_query(
      symbol = symbol,
      apikey = api_key
    ) %>%
    httr2::req_timeout(30) %>%
    httr2::req_retry(max_tries = 3, backoff = ~2) %>%
    httr2::req_error(is_error = \(resp) FALSE) %>%
    httr2::req_perform()

  # Check HTTP status
  status <- httr2::resp_status(response)
  if (status != 200) {
    if (status == 429) {
      stop("FMP API rate limit exceeded. Please wait and try again later.")
    }
    stop(sprintf(
      "FMP API error %d for %s: %s",
      status,
      symbol,
      httr2::resp_body_string(response)
    ))
  }

  data <- httr2::resp_body_json(response, simplifyVector = TRUE)

  # Validate response
  if (length(data) == 0 || (is.data.frame(data) && nrow(data) == 0)) {
    warning(sprintf(
      "No profile data returned for '%s'. Continuing without profile data.",
      symbol
    ))
    return(tibble::tibble()) # Return empty tibble, not fatal
  }

  tibble::as_tibble(data)
}

#' Fetch Shares Outstanding from FMP As-Reported Balance Sheet
#'
#' Uses the as-reported endpoint which includes commonStockSharesOutstanding,
#' unlike the standardized balance-sheet-statement endpoint.
#'
#' @param symbol Stock ticker symbol
#' @param limit Number of periods to fetch (default: 5)
#' @param period "annual" or "quarter" (default: "annual")
#' @return Tibble with fiscalYear and commonStockSharesOutstanding columns
#' @export
fmp_get_shares_outstanding <- function(symbol, limit = 5, period = "annual") {
  api_key <- get_fmp_api_key()

  url <- "https://financialmodelingprep.com/stable/balance-sheet-statement-as-reported"

  response <- httr2::request(url) %>%
    httr2::req_url_query(
      symbol = symbol,
      limit = limit,
      period = period,
      apikey = api_key
    ) %>%
    httr2::req_timeout(30) %>%
    httr2::req_retry(max_tries = 3, backoff = ~2) %>%
    httr2::req_error(is_error = \(resp) FALSE) %>%
    httr2::req_perform()

  status <- httr2::resp_status(response)
  if (status != 200) {
    if (status == 429) {
      stop("FMP API rate limit exceeded. Please wait and try again later.")
    }
    stop(sprintf(
      "FMP API error %d for %s: %s",
      status,
      symbol,
      substr(httr2::resp_body_string(response), 1, 200)
    ))
  }

  data <- httr2::resp_body_json(response)

  if (length(data) == 0) {
    stop(sprintf(
      "No as-reported balance sheet data returned for '%s'.",
      symbol
    ))
  }

  # As-reported data is nested: each element has $fiscalYear and $data (list of fields)
  result <- purrr::map_dfr(data, function(entry) {
    shares <- entry$data$commonstocksharesoutstanding
    if (is.null(shares)) shares <- entry$data$commonStockSharesOutstanding
    tibble::tibble(
      fiscalYear = entry$fiscalYear %||% NA_integer_,
      commonStockSharesOutstanding = as.numeric(shares %||% NA_real_)
    )
  })

  if (all(is.na(result$commonStockSharesOutstanding))) {
    stop(sprintf("No shares outstanding field found in as-reported data for '%s'.", symbol))
  }

  result
}

#' Fetch Financial Data for a Company
#'
#' Convenience wrapper that fetches income statement, balance sheet, and profile
#'
#' @param symbol Stock ticker symbol
#' @param years Number of years of historical data (default: 5)
#' @return List with income_statement, balance_sheet, profile
#' @export
fmp_fetch_company_data <- function(symbol, years = 5) {
  cat("Fetching FMP data for", symbol, "...\n")

  tryCatch(
    {
      # Fetch shares outstanding separately (non-fatal if it fails)
      shares_outstanding <- tryCatch(
        fmp_get_shares_outstanding(symbol, limit = years),
        error = function(e) {
          warning("Could not fetch shares outstanding for ", symbol, ": ", e$message)
          NULL
        }
      )

      list(
        income_statement = fmp_get_income_statement(symbol, limit = years),
        balance_sheet = fmp_get_balance_sheet(symbol, limit = years),
        shares_outstanding = shares_outstanding,
        profile = fmp_get_profile(symbol),
        ticker = symbol,
        fetch_date = Sys.Date()
      )
    },
    error = function(e) {
      warning("Failed to fetch FMP data for ", symbol, ": ", e$message)
      list(
        income_statement = NULL,
        balance_sheet = NULL,
        shares_outstanding = NULL,
        profile = NULL,
        ticker = symbol,
        fetch_date = Sys.Date(),
        error = e$message
      )
    }
  )
}
