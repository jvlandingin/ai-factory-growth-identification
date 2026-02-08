# Tests for FMP API Client (R/data/fmp_client.R)
# These tests verify robust error handling, rate limit detection, and data fetching

library(testthat)
library(tibble)
library(httr2)

# Helper to check if FMP API key is available
has_fmp_api_key <- function() {
  api_key <- Sys.getenv("FMP_API_KEY")
  !is.null(api_key) && api_key != ""
}

# ==============================================================================
# API Key Management Tests
# ==============================================================================

test_that("get_fmp_api_key returns valid key when set", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")

  api_key <- get_fmp_api_key()

  expect_type(api_key, "character")
  expect_true(nchar(api_key) > 0)
})

test_that("get_fmp_api_key throws error when key not set", {
  # Temporarily unset the key
  original_key <- Sys.getenv("FMP_API_KEY")
  Sys.unsetenv("FMP_API_KEY")

  expect_error(get_fmp_api_key(), "FMP_API_KEY")

  # Restore original key
  if (original_key != "") {
    Sys.setenv(FMP_API_KEY = original_key)
  }
})

# ==============================================================================
# fmp_get_income_statement Tests
# ==============================================================================

test_that("fmp_get_income_statement fetches valid data for real ticker", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  result <- fmp_get_income_statement("NVDA", limit = 3)

  expect_s3_class(result, "tbl_df")
  expect_true(nrow(result) > 0)
  expect_true("revenue" %in% names(result))
  expect_true("operatingIncome" %in% names(result))
  expect_true("fiscalYear" %in% names(result))
})

test_that("fmp_get_income_statement throws clear error for invalid ticker", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  expect_error(
    fmp_get_income_statement("INVALIDTICKER12345"),
    "not found|invalid|delisted|No income statement",
    ignore.case = TRUE
  )
})

test_that("fmp_get_income_statement respects limit parameter", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  result <- fmp_get_income_statement("AAPL", limit = 2)

  expect_true(nrow(result) <= 2)
})

test_that("fmp_get_income_statement validates empty responses", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  # Use a ticker that might return empty data
  # FMP API may return 402 (premium required), 404, or other errors
  expect_error(
    fmp_get_income_statement("ZZZZZ"),
    "FMP API error|No income statement data|not found",
    ignore.case = TRUE
  )
})

# ==============================================================================
# fmp_get_balance_sheet Tests
# ==============================================================================

test_that("fmp_get_balance_sheet fetches valid data", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  result <- fmp_get_balance_sheet("NVDA", limit = 3)

  expect_s3_class(result, "tbl_df")
  expect_true(nrow(result) > 0)
  expect_true("totalAssets" %in% names(result) || "cashAndShortTermInvestments" %in% names(result))
})

test_that("fmp_get_balance_sheet handles errors gracefully", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  expect_error(
    fmp_get_balance_sheet("INVALIDTICKER12345"),
    "FMP API error|not found|No balance sheet",
    ignore.case = TRUE
  )
})

# ==============================================================================
# fmp_get_profile Tests
# ==============================================================================

test_that("fmp_get_profile fetches valid data", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  result <- fmp_get_profile("NVDA")

  expect_s3_class(result, "tbl_df")

  # Profile can be empty (warning) or have data
  if (nrow(result) > 0) {
    expect_true("symbol" %in% names(result) || "companyName" %in% names(result))
  }
})

test_that("fmp_get_profile returns empty tibble for invalid ticker with warning", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  # Profile should warn but not error (non-fatal)
  expect_warning(
    result <- fmp_get_profile("INVALIDTICKER12345"),
    "No profile data|not found",
    ignore.case = TRUE
  )

  expect_s3_class(result, "tbl_df")
  expect_equal(nrow(result), 0)
})

# ==============================================================================
# Rate Limit Detection Tests
# ==============================================================================

test_that("fmp_get_income_statement detects low rate limit", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()
  skip("Manual test - only run when rate limit is low")

  # This test is skipped by default
  # When rate limit is low (<20), should see warning
  expect_warning(
    fmp_get_income_statement("NVDA"),
    "rate limit low",
    ignore.case = TRUE
  )
})

test_that("fmp_get_income_statement handles 429 rate limit error", {
  skip("Manual test - requires actually hitting rate limit")

  # This would test 429 response handling
  # Can't test without actually hitting the limit
  expect_error(
    fmp_get_income_statement("NVDA"),
    "rate limit exceeded",
    ignore.case = TRUE
  )
})

# ==============================================================================
# HTTP Error Handling Tests
# ==============================================================================

test_that("HTTP errors return clear error message", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  # FMP API may return various HTTP errors (402, 404, etc.)
  expect_error(
    fmp_get_income_statement("NOTAREALTHING999"),
    "FMP API error|404|not found|402",
    ignore.case = TRUE
  )
})

test_that("fmp_fetch_company_data aggregates all three endpoints", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  result <- fmp_fetch_company_data("NVDA")

  expect_type(result, "list")
  expect_true("income_statement" %in% names(result))
  expect_true("balance_sheet" %in% names(result))
  expect_true("profile" %in% names(result))
  expect_true("ticker" %in% names(result))
  expect_equal(result$ticker, "NVDA")
})

test_that("fmp_fetch_company_data handles errors gracefully", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  result <- fmp_fetch_company_data("INVALIDTICKER12345")

  expect_type(result, "list")
  expect_true("error" %in% names(result))
  expect_true(!is.null(result$error))
})

# ==============================================================================
# Data Structure Validation Tests
# ==============================================================================

test_that("Income statement has required fields", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  is_data <- fmp_get_income_statement("AAPL", limit = 3)

  required_fields <- c("revenue", "operatingIncome", "fiscalYear")

  for (field in required_fields) {
    expect_true(
      field %in% names(is_data),
      info = sprintf("Field '%s' missing from income statement", field)
    )
  }
})

test_that("Balance sheet has typical fields", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  bs_data <- fmp_get_balance_sheet("AAPL", limit = 3)

  # At least one of these should be present
  expect_true(
    any(c("totalAssets", "cashAndShortTermInvestments", "totalLiabilities") %in% names(bs_data)),
    info = "Balance sheet missing standard fields"
  )
})

# ==============================================================================
# Integration Tests
# ==============================================================================

test_that("Can fetch data for multiple companies sequentially", {
  skip_if(!has_fmp_api_key(), "FMP_API_KEY not available")
  skip_if_offline()

  tickers <- c("NVDA", "AMD")
  results <- list()

  for (ticker in tickers) {
    results[[ticker]] <- fmp_get_income_statement(ticker, limit = 2)
    Sys.sleep(0.5)  # Rate limiting
  }

  expect_equal(length(results), 2)
  expect_true(all(sapply(results, nrow) > 0))
})