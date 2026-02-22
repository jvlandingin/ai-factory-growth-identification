# Financial Metrics - FMP API + tidyquant Data Fetching
# Uses Financial Modeling Prep API for financial statements
# Uses tidyquant for stock price data
#
# Note: Depends on fmp_client.R being sourced first (handled by _targets.R)

#' Fetch Financial Data for Company
#'
#' @param ticker Stock ticker symbol
#' @param years Number of years of historical data (default 3)
#' @return List with financial metrics
#' @export
fetch_company_financials <- function(ticker, years = 3) {
  message(glue::glue("Fetching financials for {ticker}..."))

  tryCatch(
    {
      # Get financial statements from FMP API
      fmp_data <- fmp_fetch_company_data(ticker, years = years)

      # Get stock price data from tidyquant
      stock_data <- tidyquant::tq_get(
        ticker,
        get = "stock.prices",
        from = Sys.Date() - lubridate::years(years)
      )

      # Track data availability
      data_errors <- character()
      if (is.null(fmp_data$income_statement) || nrow(fmp_data$income_statement) == 0) {
        data_errors <- c(data_errors, "No income statement data")
      }
      if (is.null(fmp_data$balance_sheet) || nrow(fmp_data$balance_sheet) == 0) {
        data_errors <- c(data_errors, "No balance sheet data")
      }

      result <- list(
        ticker = ticker,
        income_statement = fmp_data$income_statement,
        balance_sheet = fmp_data$balance_sheet,
        profile = fmp_data$profile,
        stock_data = stock_data,
        fetch_date = Sys.Date()
      )

      # Preserve FMP API error if present
      if (!is.null(fmp_data$error)) {
        result$api_errors <- fmp_data$error
      }
      if (length(data_errors) > 0) {
        result$data_errors <- data_errors
      }

      result
    },
    error = function(e) {
      warning(glue::glue(
        "Failed to fetch financials for {ticker}: {e$message}"
      ))
      list(
        ticker = ticker,
        api_errors = e$message,
        fetch_date = Sys.Date()
      )
    }
  )
}

#' Extract Operating Margin from Financials
#'
#' @param financials Output from fetch_company_financials()
#' @return List with current margin, YoY change, and trend
#' @export
extract_operating_margin <- function(financials) {
  if (!is.null(financials$api_errors) && is.null(financials$income_statement)) {
    return(list(
      current_margin = NA,
      yoy_change_bps = NA,
      trend = "Unknown"
    ))
  }

  tryCatch(
    {
      # Extract from income statement (FMP format - annual data)
      is_data <- financials$income_statement

      if (is.null(is_data) || nrow(is_data) == 0) {
        return(list(
          current_margin = NA,
          yoy_change_bps = NA,
          trend = "No Data"
        ))
      }

      # Validate required fields exist
      required_fields <- c("revenue", "operatingIncome", "fiscalYear")
      missing_fields <- setdiff(required_fields, names(is_data))
      if (length(missing_fields) > 0) {
        stop(sprintf(
          "Missing required fields in income statement: %s",
          paste(missing_fields, collapse = ", ")
        ))
      }

      # FMP data is already sorted by date descending (most recent first)
      # Row 1 = most recent fiscal year, Row 2 = prior year
      if (nrow(is_data) < 2) {
        # Only have current year data
        current_margin <- (is_data$operatingIncome[1] / is_data$revenue[1]) *
          100

        return(list(
          current_margin = round(current_margin, 2),
          yoy_change_bps = NA,
          trend = "Insufficient Data"
        ))
      }

      # Calculate current year operating margin
      current_margin <- (is_data$operatingIncome[1] / is_data$revenue[1]) * 100

      # Calculate prior year operating margin
      prior_margin <- (is_data$operatingIncome[2] / is_data$revenue[2]) * 100

      # YoY change in basis points
      yoy_change_bps <- (current_margin - prior_margin) * 100

      # Determine trend
      trend <- dplyr::case_when(
        yoy_change_bps > 300 ~ "Expanding",
        yoy_change_bps < -300 ~ "Compressing",
        TRUE ~ "Stable"
      )

      list(
        current_margin = round(current_margin, 2),
        yoy_change_bps = round(yoy_change_bps, 0),
        trend = trend,
        fiscal_year = is_data$fiscalYear[1],
        operating_income = is_data$operatingIncome[1],
        revenue = is_data$revenue[1]
      )
    },
    error = function(e) {
      warning(glue::glue(
        "Failed to extract operating margin for {financials$ticker}: {e$message}"
      ))
      list(
        current_margin = NA,
        yoy_change_bps = NA,
        trend = "Error",
        error = e$message
      )
    }
  )
}

#' Extract Revenue Growth from Financials
#'
#' @param financials Output from fetch_company_financials()
#' @return List with historical CAGR and trend
#' @export
extract_revenue_growth <- function(financials) {
  if (!is.null(financials$api_errors) && is.null(financials$income_statement)) {
    return(list(
      historical_cagr = NA,
      trend = "Unknown"
    ))
  }

  tryCatch(
    {
      is_data <- financials$income_statement

      if (is.null(is_data) || nrow(is_data) == 0) {
        return(list(
          historical_cagr = NA,
          trend = "No Data"
        ))
      }

      # Validate required fields exist
      required_fields <- c("revenue", "fiscalYear")
      missing_fields <- setdiff(required_fields, names(is_data))
      if (length(missing_fields) > 0) {
        stop(sprintf(
          "Missing required fields in income statement: %s",
          paste(missing_fields, collapse = ", ")
        ))
      }

      # FMP data is annual, sorted by date descending
      # Row 1 = most recent year, Row 2 = prior year, etc.
      n_years <- nrow(is_data)

      if (n_years < 2) {
        return(list(
          historical_cagr = NA,
          trend = "Insufficient Data"
        ))
      }

      # Calculate CAGR using all available years (up to 5)
      initial_revenue <- is_data$revenue[n_years] # Oldest year
      final_revenue <- is_data$revenue[1] # Most recent year
      years_span <- n_years - 1

      if (initial_revenue > 0 && years_span > 0) {
        cagr <- ((final_revenue / initial_revenue)^(1 / years_span) - 1) * 100
      } else {
        cagr <- NA
      }

      # Recent YoY growth (most recent year vs prior year)
      recent_growth <- ((is_data$revenue[1] / is_data$revenue[2]) - 1) * 100

      # Determine trend
      trend <- dplyr::case_when(
        is.na(cagr) ~ "Unknown",
        recent_growth > cagr + 5 ~ "Accelerating",
        recent_growth < cagr - 5 ~ "Decelerating",
        TRUE ~ "Stable"
      )

      list(
        historical_cagr = round(cagr, 2),
        recent_growth = round(recent_growth, 2),
        trend = trend,
        years_span = years_span,
        current_year_revenue = final_revenue,
        initial_year_revenue = initial_revenue
      )
    },
    error = function(e) {
      warning(glue::glue(
        "Failed to extract revenue growth for {financials$ticker}: {e$message}"
      ))
      list(
        historical_cagr = NA,
        trend = "Error",
        error = e$message
      )
    }
  )
}

#' Get Market Capitalization
#'
#' @param financials Output from fetch_company_financials()
#' @return Market cap in billions USD
#' @export
get_market_cap <- function(financials) {
  if (!is.null(financials$api_errors) && is.null(financials$income_statement)) {
    return(NA)
  }

  tryCatch(
    {
      # Calculate from stock price and commonStockSharesOutstanding
      # Consistent field across FMP (as-reported) and AV (balance sheet)
      if (!is.null(financials$stock_data)) {
        # Get latest stock price
        latest_price <- financials$stock_data %>%
          dplyr::arrange(dplyr::desc(date)) %>%
          dplyr::slice(1) %>%
          dplyr::pull(adjusted)

        # Primary: commonStockSharesOutstanding (FMP as-reported or AV balance sheet)
        shares_outstanding <- NULL
        if (!is.null(financials$shares_outstanding)) {
          shares_outstanding <- financials$shares_outstanding$commonStockSharesOutstanding[1]
        }
        if (is.null(shares_outstanding) || is.na(shares_outstanding)) {
          shares_outstanding <- financials$balance_sheet$commonStockSharesOutstanding[1]
        }
        # Fallback: weightedAverageShsOut from FMP income statement
        if (is.null(shares_outstanding) || is.na(shares_outstanding)) {
          shares_outstanding <- financials$income_statement$weightedAverageShsOut[1]
        }

        if (
          !is.null(shares_outstanding) &&
            !is.na(latest_price) &&
            !is.na(shares_outstanding) &&
            shares_outstanding > 0
        ) {
          # Return market cap in billions
          return((latest_price * shares_outstanding) / 1e9)
        }
      }

      # Fallback: try to get market cap from profile (if available)
      if (
        !is.null(financials$profile) &&
          "marketCap" %in% names(financials$profile)
      ) {
        market_cap <- financials$profile$marketCap[1]
        if (!is.na(market_cap) && market_cap > 0) {
          return(market_cap / 1e9)
        }
      }

      # If we can't calculate market cap, return NA
      NA
    },
    error = function(e) {
      warning(glue::glue(
        "Failed to get market cap for {financials$ticker}: {e$message}"
      ))
      NA
    }
  )
}

#' Classify Market Cap Tier
#'
#' @param market_cap_billions Market cap in billions USD
#' @return Tier classification
#' @export
classify_market_cap_tier <- function(market_cap_billions) {
  dplyr::case_when(
    is.na(market_cap_billions) ~ "Unknown",
    market_cap_billions >= 200 ~ "Mega",
    market_cap_billions >= 10 ~ "Large",
    market_cap_billions >= 2 ~ "Mid",
    market_cap_billions >= 0.5 ~ "Small",
    TRUE ~ "Micro"
  )
}

#' Fetch Financials for Multiple Companies
#'
#' @param tickers Vector of ticker symbols
#' @param years Number of years of historical data
#' @param parallel Use parallel processing (default FALSE for rate limit safety)
#' @param delay_secs Delay between requests in seconds (default 0.5, ignored if parallel=TRUE)
#' @return Named list of financial data
#' @export
fetch_multiple_financials <- function(
  tickers,
  years = 3,
  parallel = FALSE,
  delay_secs = 0.5
) {
  message(glue::glue("Fetching financials for {length(tickers)} companies..."))

  if (parallel) {
    warning(
      "Parallel fetching may hit rate limits. ",
      "Consider parallel=FALSE with delay_secs for large batches."
    )
  }

  if (parallel && requireNamespace("furrr", quietly = TRUE)) {
    # Parallel processing (use with caution - can hit rate limits)
    future::plan(future::multisession, workers = min(4, length(tickers)))

    results <- furrr::future_map(
      tickers,
      ~ fetch_company_financials(.x, years = years),
      .options = furrr::furrr_options(seed = TRUE)
    )

    future::plan(future::sequential)
  } else {
    # Sequential processing with rate limiting
    results <- purrr::map(
      tickers,
      function(ticker) {
        result <- fetch_company_financials(ticker, years = years)
        # Add delay between requests to respect rate limits (except last ticker)
        if (ticker != tail(tickers, 1)) {
          Sys.sleep(delay_secs)
        }
        result
      }
    )
  }

  names(results) <- tickers

  # Report any failures
  failed <- sum(purrr::map_lgl(results, ~ !is.null(.x$api_errors) && is.null(.x$income_statement)))
  if (failed > 0) {
    warning(glue::glue(
      "{failed} out of {length(tickers)} companies failed to fetch. ",
      "Check individual error messages."
    ))
  }

  results
}

#' Extract Moat-Relevant Financial Signals
#'
#' Extracts financial metrics that serve as evidence for moat dimensions:
#' gross margin (pricing power / intangible assets proxy), R&D intensity
#' (intangible asset investment proxy), and gross margin trend (moat widening).
#' These are separate from operating margin used by MarginAgent — gross margin
#' is a cleaner signal of structural pricing power before SG&A noise.
#'
#' FMP income statement provides grossProfitRatio and
#' researchAndDevelopmentExpenses natively.
#'
#' @param financials Output from fetch_company_financials()
#' @return List with moat-relevant financial signals:
#'   - gross_margin_pct: Current gross profit margin (%) — pricing power proxy
#'   - gross_margin_prior_pct: Prior year gross margin (%) for trend
#'   - gross_margin_trend: Expanding/Stable/Compressing (>200bps threshold)
#'   - rd_pct_revenue: R&D as % of revenue — intangible asset investment proxy
#'   - revenue_cagr_3y: Already computed but included for completeness
#' @export
extract_moat_signals <- function(financials) {
  default <- list(
    gross_margin_pct = NA_real_,
    gross_margin_prior_pct = NA_real_,
    gross_margin_trend = "Unknown",
    rd_pct_revenue = NA_real_
  )

  if (is.null(financials$income_statement) || nrow(financials$income_statement) == 0) {
    return(default)
  }

  tryCatch(
    {
      is_data <- financials$income_statement

      # --- Gross Margin ---
      # FMP provides grossProfitRatio (0-1 scale) or we can compute from
      # grossProfit / revenue
      gross_margin_pct <- NA_real_
      gross_margin_prior_pct <- NA_real_

      if ("grossProfitRatio" %in% names(is_data) && !is.na(is_data$grossProfitRatio[1])) {
        gross_margin_pct <- round(as.numeric(is_data$grossProfitRatio[1]) * 100, 2)
        if (nrow(is_data) >= 2 && !is.na(is_data$grossProfitRatio[2])) {
          gross_margin_prior_pct <- round(as.numeric(is_data$grossProfitRatio[2]) * 100, 2)
        }
      } else if (
        all(c("grossProfit", "revenue") %in% names(is_data)) &&
        !is.na(is_data$revenue[1]) && is_data$revenue[1] > 0
      ) {
        gross_margin_pct <- round((is_data$grossProfit[1] / is_data$revenue[1]) * 100, 2)
        if (nrow(is_data) >= 2 && !is.na(is_data$revenue[2]) && is_data$revenue[2] > 0) {
          gross_margin_prior_pct <- round((is_data$grossProfit[2] / is_data$revenue[2]) * 100, 2)
        }
      }

      # Gross margin trend (>200bps threshold — lower than operating margin
      # because gross margin is more stable)
      gross_margin_trend <- "Unknown"
      if (!is.na(gross_margin_pct) && !is.na(gross_margin_prior_pct)) {
        gm_change_bps <- (gross_margin_pct - gross_margin_prior_pct) * 100
        gross_margin_trend <- dplyr::case_when(
          gm_change_bps > 200 ~ "Expanding",
          gm_change_bps < -200 ~ "Compressing",
          TRUE ~ "Stable"
        )
      }

      # --- R&D Intensity ---
      rd_pct_revenue <- NA_real_
      rd_col <- intersect(
        c("researchAndDevelopmentExpenses", "researchAndDevelopment", "rdExpenses"),
        names(is_data)
      )[1]

      if (
        !is.na(rd_col) &&
        !is.na(is_data[[rd_col]][1]) &&
        !is.na(is_data$revenue[1]) &&
        is_data$revenue[1] > 0
      ) {
        rd_pct_revenue <- round(
          (abs(as.numeric(is_data[[rd_col]][1])) / is_data$revenue[1]) * 100,
          2
        )
      }

      list(
        gross_margin_pct = gross_margin_pct,
        gross_margin_prior_pct = gross_margin_prior_pct,
        gross_margin_trend = gross_margin_trend,
        rd_pct_revenue = rd_pct_revenue
      )
    },
    error = function(e) {
      warning(glue::glue(
        "Failed to extract moat signals for {financials$ticker}: {e$message}"
      ))
      default
    }
  )
}


#' Create Financial Summary for Company
#'
#' @param financials Output from fetch_company_financials()
#' @return Tibble with summary metrics
#' @export
create_financial_summary <- function(financials) {
  margin_data <- extract_operating_margin(financials)
  growth_data <- extract_revenue_growth(financials)
  market_cap <- get_market_cap(financials)

  tibble::tibble(
    ticker = financials$ticker,
    market_cap_billions = market_cap,
    market_cap_tier = classify_market_cap_tier(market_cap),
    operating_margin_pct = margin_data$current_margin,
    margin_yoy_change_bps = margin_data$yoy_change_bps,
    margin_trend = margin_data$trend,
    revenue_cagr_3y = growth_data$historical_cagr,
    revenue_trend = growth_data$trend,
    data_quality = ifelse(
      is.na(margin_data$current_margin) | is.na(growth_data$historical_cagr),
      "Incomplete",
      "Complete"
    )
  )
}
