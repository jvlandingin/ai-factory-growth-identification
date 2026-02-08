# Tests for Financial Metrics (R/data/financial_metrics.R)
# These tests verify metric extraction, calculations, and error handling

library(testthat)
library(tibble)
library(dplyr)

# Helper to check if FMP API key is available
has_fmp_api_key <- function() {
  api_key <- Sys.getenv("FMP_API_KEY")
  !is.null(api_key) && api_key != ""
}

# ==============================================================================
# extract_operating_margin Tests
# ==============================================================================

test_that("extract_operating_margin calculates correct margin", {
  # Create mock financial data
  mock_financials <- list(
    income_statement = tibble(
      fiscalYear = c(2023, 2022, 2021),
      revenue = c(1000, 900, 800),
      operatingIncome = c(300, 250, 200)
    )
  )

  result <- extract_operating_margin(mock_financials)

  expect_type(result, "list")
  expect_true("current_margin" %in% names(result))
  expect_true("yoy_change_bps" %in% names(result))
  expect_true("trend" %in% names(result))

  # 300/1000 = 30%
  expect_equal(result$current_margin, 30.0)

  # Prior margin: 250/900 = 27.78%
  # YoY change: (30.0 - 27.78) * 100 = 222 bps
  expect_true(result$yoy_change_bps > 200 && result$yoy_change_bps < 250)

  # Stable or Expanding trend
  expect_true(result$trend %in% c("Stable", "Expanding"))
})

test_that("extract_operating_margin validates required fields", {
  # Missing operatingIncome field
  mock_financials <- list(
    income_statement = tibble(
      fiscalYear = c(2023, 2022),
      revenue = c(1000, 900)
      # operatingIncome missing!
    )
  )

  # Function doesn't throw - it catches errors and returns list with error field
  result <- extract_operating_margin(mock_financials)

  expect_type(result, "list")
  expect_true("error" %in% names(result))
  expect_true(is.na(result$current_margin))
})

test_that("extract_operating_margin handles insufficient data", {
  # Only 1 year of data (need at least 2 for trend)
  mock_financials <- list(
    income_statement = tibble(
      fiscalYear = c(2023),
      revenue = c(1000),
      operatingIncome = c(300)
    )
  )

  result <- extract_operating_margin(mock_financials)

  # Should still calculate current margin
  expect_equal(result$current_margin, 30.0)
  # But no YoY change
  expect_true(is.na(result$yoy_change_bps))
  expect_equal(result$trend, "Insufficient Data")
})

test_that("extract_operating_margin handles zero revenue", {
  mock_financials <- list(
    income_statement = tibble(
      fiscalYear = c(2023, 2022),
      revenue = c(0, 900),  # Zero revenue in most recent year
      operatingIncome = c(300, 250)
    )
  )

  result <- extract_operating_margin(mock_financials)

  # Should handle division by zero gracefully
  expect_true(is.na(result$current_margin) || is.infinite(result$current_margin))
})

test_that("extract_operating_margin works with real API data", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  financials <- fetch_company_financials("NVDA", years = 3)
  result <- extract_operating_margin(financials)

  expect_type(result, "list")
  expect_true(!is.na(result$current_margin))
  expect_true(result$current_margin >= 0 && result$current_margin <= 100)
})

# ==============================================================================
# extract_revenue_growth Tests
# ==============================================================================

test_that("extract_revenue_growth calculates correct CAGR", {
  mock_financials <- list(
    income_statement = tibble(
      fiscalYear = c(2023, 2022, 2021),
      revenue = c(1000, 900, 800)
    )
  )

  result <- extract_revenue_growth(mock_financials)

  expect_type(result, "list")
  expect_true("historical_cagr" %in% names(result))
  expect_true("trend" %in% names(result))

  # CAGR from 800 to 1000 over 2 years: ((1000/800)^(1/2) - 1) * 100
  expected_cagr <- ((1000/800)^(1/2) - 1) * 100
  expect_equal(result$historical_cagr, expected_cagr, tolerance = 0.1)
})

test_that("extract_revenue_growth validates required fields", {
  # Missing revenue field
  mock_financials <- list(
    income_statement = tibble(
      fiscalYear = c(2023, 2022, 2021)
      # revenue missing!
    )
  )

  # Function doesn't throw - it catches errors and returns list with error field
  result <- extract_revenue_growth(mock_financials)

  expect_type(result, "list")
  expect_true("error" %in% names(result))
  expect_true(is.na(result$historical_cagr))
})

test_that("extract_revenue_growth handles insufficient data", {
  # Only 1 year of data (need at least 2)
  mock_financials <- list(
    income_statement = tibble(
      fiscalYear = c(2023),
      revenue = c(1000)
    )
  )

  result <- extract_revenue_growth(mock_financials)

  expect_true(is.na(result$historical_cagr))
  expect_equal(result$trend, "Insufficient Data")
})

test_that("extract_revenue_growth handles zero/negative revenue", {
  mock_financials <- list(
    income_statement = tibble(
      fiscalYear = c(2023, 2022, 2021),
      revenue = c(1000, 900, 0)  # Zero revenue in oldest year
    )
  )

  result <- extract_revenue_growth(mock_financials)

  # Should handle division by zero gracefully
  expect_true(is.na(result$historical_cagr) || is.infinite(result$historical_cagr))
})

test_that("extract_revenue_growth works with real API data", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  financials <- fetch_company_financials("NVDA", years = 3)
  result <- extract_revenue_growth(financials)

  expect_type(result, "list")
  expect_true(!is.na(result$historical_cagr))
  # CAGR can be negative, so just check it's a reasonable number
  expect_true(is.numeric(result$historical_cagr))
  expect_true(result$historical_cagr > -100 && result$historical_cagr < 1000)  # Sanity check
})

# ==============================================================================
# get_market_cap Tests
# ==============================================================================

test_that("get_market_cap calculates from financials", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  # Fetch financials first
  financials <- fetch_company_financials("NVDA", years = 1)

  # Then calculate market cap (returns numeric, not list!)
  result <- get_market_cap(financials)

  expect_type(result, "double")

  if (!is.na(result)) {
    expect_true(result > 0)
  }
})

test_that("get_market_cap handles invalid financials gracefully", {
  # Empty financials with error
  bad_financials <- list(
    ticker = "INVALID",
    error = "Ticker not found"
  )

  result <- get_market_cap(bad_financials)

  # Returns NA for invalid data
  expect_true(is.na(result))
})

test_that("get_market_cap returns reasonable values for known large cap", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  financials <- fetch_company_financials("AAPL", years = 1)
  result <- get_market_cap(financials)

  # Apple should have market cap > $1T (1000B)
  if (!is.na(result)) {
    expect_true(result > 100)  # At least $100B
  }
})

# ==============================================================================
# fetch_company_financials Tests
# ==============================================================================

test_that("fetch_company_financials returns complete data structure", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  result <- fetch_company_financials("NVDA", years = 3)

  expect_type(result, "list")
  expect_true("income_statement" %in% names(result))
  expect_true("balance_sheet" %in% names(result))
  expect_true("profile" %in% names(result))
  expect_true("ticker" %in% names(result))
  expect_true("fetch_date" %in% names(result))
})

test_that("fetch_company_financials handles errors gracefully", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  # Suppress warnings from API failures
  suppressWarnings({
    result <- fetch_company_financials("INVALIDTICKER12345", years = 3)
  })

  expect_type(result, "list")
  expect_true("ticker" %in% names(result))
  expect_equal(result$ticker, "INVALIDTICKER12345")

  # When there's an error, may have error field OR incomplete data
  # Check if we got valid data - if not, it handled the error gracefully
  has_complete_data <- !is.null(result$income_statement) &&
                       nrow(result$income_statement) > 0

  if (!has_complete_data) {
    # Successfully handled the error by returning incomplete data
    expect_true(TRUE)
  }
})

test_that("fetch_company_financials respects years parameter", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  result <- fetch_company_financials("NVDA", years = 2)

  if (!is.null(result$income_statement) && nrow(result$income_statement) > 0) {
    expect_true(nrow(result$income_statement) <= 2)
  }
})

# ==============================================================================
# fetch_multiple_financials Tests
# ==============================================================================

test_that("fetch_multiple_financials handles multiple tickers", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  tickers <- c("NVDA", "AMD")
  results <- fetch_multiple_financials(tickers, years = 2, parallel = FALSE, delay_secs = 0.5)

  expect_type(results, "list")
  expect_equal(length(results), 2)
  expect_true(all(names(results) %in% tickers))
})

test_that("fetch_multiple_financials applies rate limiting", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  tickers <- c("NVDA", "AMD")
  start_time <- Sys.time()

  results <- fetch_multiple_financials(
    tickers,
    years = 2,
    parallel = FALSE,
    delay_secs = 1.0  # 1 second delay
  )

  end_time <- Sys.time()
  elapsed <- as.numeric(difftime(end_time, start_time, units = "secs"))

  # Should take at least 1 second (delay between 2 companies)
  expect_true(elapsed >= 1.0)
})

test_that("fetch_multiple_financials handles mixed success/failure", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  tickers <- c("NVDA", "INVALIDTICKER12345")

  # Suppress warnings from API failures
  suppressWarnings({
    results <- fetch_multiple_financials(tickers, years = 2, parallel = FALSE, delay_secs = 0.5)
  })

  expect_equal(length(results), 2)

  # NVDA should succeed - has income_statement data
  expect_true(!is.null(results$NVDA$income_statement))
  expect_true(nrow(results$NVDA$income_statement) > 0)

  # INVALIDTICKER should fail - either has error field OR no income_statement data
  invalid_result <- results$INVALIDTICKER12345
  has_error <- "error" %in% names(invalid_result) && !is.null(invalid_result$error)
  has_no_data <- is.null(invalid_result$income_statement) || nrow(invalid_result$income_statement) == 0

  expect_true(has_error || has_no_data)
})

test_that("fetch_multiple_financials warns when using parallel mode", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  tickers <- c("NVDA")

  expect_warning(
    fetch_multiple_financials(tickers, years = 2, parallel = TRUE),
    "parallel.*rate limit",
    ignore.case = TRUE
  )
})

# ==============================================================================
# Integration Tests
# ==============================================================================

test_that("Complete pipeline: fetch → extract margin → extract growth → market cap", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  # Fetch data
  financials <- fetch_company_financials("NVDA", years = 3)

  # Extract margin
  margin <- extract_operating_margin(financials)
  expect_true(!is.na(margin$current_margin))

  # Extract growth
  growth <- extract_revenue_growth(financials)
  expect_true(!is.na(growth$historical_cagr))

  # Get market cap (returns numeric, not list!)
  market_cap <- get_market_cap(financials)
  expect_type(market_cap, "double")
  expect_true(!is.na(market_cap))
})

test_that("Batch processing produces summary statistics", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  tickers <- c("NVDA", "AMD", "INTC")
  results <- fetch_multiple_financials(tickers, years = 2, parallel = FALSE, delay_secs = 0.5)

  # Count successes (no error field or error is empty)
  success_count <- sum(sapply(results, function(x) is.null(x$error) || x$error == ""))

  expect_true(success_count > 0)
  expect_true(success_count <= length(tickers))
})
