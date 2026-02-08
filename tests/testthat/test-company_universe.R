# Tests for Company Universe (R/data/company_universe.R)
# These tests verify company lookup, filtering, and universe management

library(testthat)
library(tibble)
library(dplyr)

# Helper to create mock company universe
create_mock_universe <- function() {
  tibble(
    company_id = 1:5,
    company_name = c("NVIDIA", "AMD", "Intel", "Broadcom", "Marvell"),
    ticker = c("NVDA", "AMD", "INTC", "AVGO", "MRVL"),
    exchange = rep("NASDAQ", 5),
    market_cap_tier = c("Mega", "Large", "Large", "Mega", "Mid"),
    primary_segment = c("Compute", "Compute", "Compute", "Networking", "Networking"),
    ai_exposure_level = c("High", "High", "Medium", "High", "Medium"),
    exposure_rationale = rep("Test rationale", 5),
    status = rep("active", 5),
    added_date = rep(Sys.Date(), 5)
  )
}

# ==============================================================================
# build_company_universe Tests
# ==============================================================================

test_that("build_company_universe creates proper structure", {
  agent_output <- tibble(
    company_name = c("NVIDIA", "AMD"),
    ticker = c("nvda", "amd"),  # Lowercase to test uppercase conversion
    exchange = c("NASDAQ", "NASDAQ"),
    market_cap_tier = c("Mega", "Large"),
    primary_segment = c("Compute", "Compute"),
    ai_exposure_level = c("High", "High"),
    exposure_rationale = c("GPU leader", "CPU/GPU provider")
  )

  universe <- build_company_universe(agent_output)

  expect_s3_class(universe, "tbl_df")
  expect_equal(nrow(universe), 2)

  # Check required columns exist
  required_cols <- c("company_id", "company_name", "ticker", "exchange",
                     "market_cap_tier", "primary_segment", "ai_exposure_level",
                     "exposure_rationale", "status", "added_date")
  expect_true(all(required_cols %in% names(universe)))

  # Check tickers are uppercase
  expect_equal(universe$ticker, c("NVDA", "AMD"))

  # Check status is "active"
  expect_true(all(universe$status == "active"))

  # Check company_id is sequential
  expect_equal(universe$company_id, 1:2)
})

test_that("build_company_universe validates input", {
  # Not a data frame
  expect_error(
    build_company_universe("not a dataframe"),
    "data frame|tibble",
    ignore.case = TRUE
  )

  # Missing required columns
  incomplete_output <- tibble(
    company_name = c("NVIDIA"),
    ticker = c("NVDA")
    # Missing primary_segment, ai_exposure_level
  )

  expect_error(
    build_company_universe(incomplete_output),
    "Missing required columns",
    ignore.case = TRUE
  )
})

# ==============================================================================
# get_company_by_ticker Tests (Critical Bug Fix)
# ==============================================================================

test_that("get_company_by_ticker finds exact match", {
  universe <- create_mock_universe()

  result <- get_company_by_ticker(universe, "NVDA")

  expect_s3_class(result, "tbl_df")
  expect_equal(nrow(result), 1)
  expect_equal(result$company_name, "NVIDIA")
  expect_equal(result$ticker, "NVDA")
})

test_that("get_company_by_ticker is case insensitive", {
  universe <- create_mock_universe()

  # Test lowercase
  result_lower <- get_company_by_ticker(universe, "nvda")
  expect_equal(nrow(result_lower), 1)
  expect_equal(result_lower$ticker, "NVDA")

  # Test uppercase
  result_upper <- get_company_by_ticker(universe, "NVDA")
  expect_equal(nrow(result_upper), 1)
  expect_equal(result_upper$ticker, "NVDA")

  # Test mixed case
  result_mixed <- get_company_by_ticker(universe, "NvDa")
  expect_equal(nrow(result_mixed), 1)
  expect_equal(result_mixed$ticker, "NVDA")
})

test_that("get_company_by_ticker returns NULL for non-existent ticker", {
  universe <- create_mock_universe()

  expect_warning(
    result <- get_company_by_ticker(universe, "NOTFOUND"),
    "not found",
    ignore.case = TRUE
  )

  expect_null(result)
})

test_that("get_company_by_ticker handles empty universe", {
  empty_universe <- tibble(
    company_id = integer(),
    company_name = character(),
    ticker = character(),
    exchange = character(),
    market_cap_tier = character(),
    primary_segment = character(),
    ai_exposure_level = character(),
    exposure_rationale = character(),
    status = character(),
    added_date = as.Date(character())
  )

  expect_warning(
    result <- get_company_by_ticker(empty_universe, "NVDA"),
    "not found",
    ignore.case = TRUE
  )

  expect_null(result)
})

test_that("get_company_by_ticker does not match partial tickers", {
  universe <- create_mock_universe()

  # "NV" should not match "NVDA"
  expect_warning(
    result <- get_company_by_ticker(universe, "NV"),
    "not found",
    ignore.case = TRUE
  )

  expect_null(result)
})

# ==============================================================================
# get_companies_by_segment Tests
# ==============================================================================

test_that("get_companies_by_segment filters correctly", {
  universe <- create_mock_universe()

  result <- get_companies_by_segment(universe, "Compute")

  expect_s3_class(result, "tbl_df")
  expect_equal(nrow(result), 3)  # NVDA, AMD, INTC
  expect_true(all(result$primary_segment == "Compute"))
})

test_that("get_companies_by_segment requires exact case match", {
  universe <- create_mock_universe()

  # Test exact match
  result_exact <- get_companies_by_segment(universe, "Compute")
  expect_equal(nrow(result_exact), 3)

  # Test wrong case returns empty
  result_lower <- get_companies_by_segment(universe, "compute")
  expect_equal(nrow(result_lower), 0)

  result_upper <- get_companies_by_segment(universe, "COMPUTE")
  expect_equal(nrow(result_upper), 0)
})

test_that("get_companies_by_segment returns empty for non-existent segment", {
  universe <- create_mock_universe()

  result <- get_companies_by_segment(universe, "NonExistentSegment")

  expect_s3_class(result, "tbl_df")
  expect_equal(nrow(result), 0)
})

# ==============================================================================
# filter_universe_by_quality Tests
# ==============================================================================

test_that("filter_universe_by_quality removes incomplete data", {
  enriched_universe <- tibble(
    company_id = 1:4,
    company_name = c("Company A", "Company B", "Company C", "Company D"),
    ticker = c("A", "B", "C", "D"),
    status = rep("active", 4),
    data_quality = c("Complete", "Incomplete", "Complete", "Error"),
    market_cap_billions = c(100, 50, 200, 30)
  )

  result <- filter_universe_by_quality(enriched_universe, require_complete_data = TRUE)

  expect_equal(nrow(result), 2)  # Only A and C
  expect_true(all(result$data_quality == "Complete"))
})

test_that("filter_universe_by_quality handles empty result", {
  enriched_universe <- tibble(
    company_id = 1:2,
    company_name = c("Company A", "Company B"),
    ticker = c("A", "B"),
    status = rep("active", 2),
    data_quality = c("Incomplete", "Error"),
    market_cap_billions = c(10, 20)
  )

  result <- filter_universe_by_quality(enriched_universe, require_complete_data = TRUE)

  # Should return empty tibble
  expect_true(is.data.frame(result))
  expect_equal(nrow(result), 0)
})

# ==============================================================================
# create_universe_summary Tests
# ==============================================================================

test_that("create_universe_summary produces summary statistics", {
  universe <- create_mock_universe()

  summary <- create_universe_summary(universe)

  expect_type(summary, "list")
  expect_true("total_companies" %in% names(summary))
  expect_true("by_segment" %in% names(summary))
  expect_true("by_market_cap_tier" %in% names(summary))
  expect_true("by_exposure_level" %in% names(summary))

  expect_equal(summary$total_companies, 5)
})

test_that("create_universe_summary counts by segment correctly", {
  universe <- create_mock_universe()

  summary <- create_universe_summary(universe)

  # by_segment is a tibble with columns: primary_segment, count
  expect_s3_class(summary$by_segment, "tbl_df")
  expect_true("primary_segment" %in% names(summary$by_segment))
  expect_true("count" %in% names(summary$by_segment))

  # Check segment counts
  compute_count <- summary$by_segment %>%
    dplyr::filter(primary_segment == "Compute") %>%
    dplyr::pull(count)
  expect_equal(compute_count, 3)

  networking_count <- summary$by_segment %>%
    dplyr::filter(primary_segment == "Networking") %>%
    dplyr::pull(count)
  expect_equal(networking_count, 2)
})

test_that("create_universe_summary handles empty universe", {
  empty_universe <- tibble(
    company_id = integer(),
    company_name = character(),
    ticker = character(),
    exchange = character(),
    market_cap_tier = character(),
    primary_segment = character(),
    ai_exposure_level = character(),
    exposure_rationale = character(),
    status = character(),
    added_date = as.Date(character())
  )

  summary <- create_universe_summary(empty_universe)

  expect_equal(summary$total_companies, 0)
})

# ==============================================================================
# export_universe_to_csv Tests
# ==============================================================================

test_that("export_universe_to_csv creates file", {
  universe <- create_mock_universe()
  temp_file <- tempfile(fileext = ".csv")

  # Export
  export_universe_to_csv(universe, output_path = temp_file)

  # Check file exists
  expect_true(file.exists(temp_file))

  # Read back and verify
  imported <- readr::read_csv(temp_file, show_col_types = FALSE)
  expect_equal(nrow(imported), 5)
  expect_true("ticker" %in% names(imported))

  # Cleanup
  unlink(temp_file)
})

test_that("export_universe_to_csv creates directory if needed", {
  universe <- create_mock_universe()
  temp_dir <- tempfile()
  temp_file <- file.path(temp_dir, "universe.csv")

  # Export (should create directory)
  export_universe_to_csv(universe, output_path = temp_file)

  # Check directory and file exist
  expect_true(dir.exists(temp_dir))
  expect_true(file.exists(temp_file))

  # Cleanup
  unlink(temp_dir, recursive = TRUE)
})

# ==============================================================================
# Integration Tests
# ==============================================================================

test_that("Complete workflow: build → filter → lookup", {
  # Build universe
  agent_output <- tibble(
    company_name = c("NVIDIA", "AMD", "Intel"),
    ticker = c("nvda", "amd", "intc"),
    exchange = rep("NASDAQ", 3),
    market_cap_tier = c("Mega", "Large", "Large"),
    primary_segment = rep("Compute", 3),
    ai_exposure_level = c("High", "High", "Medium"),
    exposure_rationale = rep("Test", 3)
  )

  universe <- build_company_universe(agent_output)

  # Lookup by ticker
  nvda <- get_company_by_ticker(universe, "NVDA")
  expect_equal(nvda$company_name, "NVIDIA")

  # Filter by segment
  compute_companies <- get_companies_by_segment(universe, "Compute")
  expect_equal(nrow(compute_companies), 3)

  # Create summary
  summary <- create_universe_summary(universe)
  expect_equal(summary$total_companies, 3)
})

test_that("Universe handles duplicate tickers gracefully", {
  agent_output <- tibble(
    company_name = c("NVIDIA", "NVIDIA Duplicate"),
    ticker = c("NVDA", "NVDA"),  # Duplicate ticker
    exchange = rep("NASDAQ", 2),
    market_cap_tier = rep("Mega", 2),
    primary_segment = rep("Compute", 2),
    ai_exposure_level = rep("High", 2),
    exposure_rationale = rep("Test", 2)
  )

  universe <- build_company_universe(agent_output)

  # Lookup should return both matches (or handle as implementation decides)
  result <- get_company_by_ticker(universe, "NVDA")

  # Depending on implementation, this might return multiple rows or warn
  expect_true(nrow(result) >= 1)
})

test_that("Universe preserves data types", {
  agent_output <- tibble(
    company_name = c("NVIDIA"),
    ticker = c("NVDA"),
    exchange = "NASDAQ",
    market_cap_tier = "Mega",
    primary_segment = "Compute",
    ai_exposure_level = "High",
    exposure_rationale = "GPU leader"
  )

  universe <- build_company_universe(agent_output)

  # Check data types
  expect_type(universe$company_id, "integer")
  expect_type(universe$company_name, "character")
  expect_type(universe$ticker, "character")
  expect_s3_class(universe$added_date, "Date")
})