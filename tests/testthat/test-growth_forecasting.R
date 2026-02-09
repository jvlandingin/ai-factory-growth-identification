# Tests for Growth Forecasting Module

# Source the growth forecasting module
growth_forecasting_path <- file.path(
  dirname(dirname(getwd())),
  "R", "scoring", "growth_forecasting.R"
)

if (file.exists(growth_forecasting_path)) {
  source(growth_forecasting_path)
} else {
  # Try alternative path
  alt_path <- file.path("..", "..", "R", "scoring", "growth_forecasting.R")
  if (file.exists(alt_path)) {
    source(alt_path)
  }
}

# Helper function to create mock growth response
create_mock_growth_response <- function(historical = 18, ai_exposure = 60,
                                         base = 25, bull = 35, bear = 18) {
  jsonlite::toJSON(
    list(
      historical_cagr = historical,
      ai_exposure_pct = ai_exposure,
      base_cagr = base,
      bull_cagr = bull,
      bear_cagr = bear,
      narrative = "Strong growth driven by AI Factory expansion",
      key_risks = list("Market saturation", "Competition intensifies")
    ),
    auto_unbox = TRUE
  )
}

# ==============================================================================
# format_growth_data_for_agent Tests
# ==============================================================================

test_that("format_growth_data_for_agent formats complete data correctly", {
  growth_data <- list(
    historical_cagr = 22.5,
    recent_growth = 28.0,
    trend = "Accelerating"
  )

  company_info <- list(
    company_name = "NVIDIA",
    primary_segment = "Compute Hardware",
    ai_exposure_level = "High"
  )

  result <- format_growth_data_for_agent(growth_data, company_info, segment_cagr = 35)

  expect_type(result, "character")
  expect_true(grepl("22.5%", result))
  expect_true(grepl("28", result))
  expect_true(grepl("Accelerating", result))
  expect_true(grepl("NVIDIA", result))
  expect_true(grepl("Compute Hardware", result))
  expect_true(grepl("35", result))
})

test_that("format_growth_data_for_agent handles missing recent_growth", {
  growth_data <- list(
    historical_cagr = 18.0,
    trend = "Stable"
  )

  company_info <- list(company_name = "TestCo")

  result <- format_growth_data_for_agent(growth_data, company_info)

  expect_type(result, "character")
  expect_true(grepl("18", result))
  expect_true(grepl("N/A|Unknown", result))
})

test_that("format_growth_data_for_agent handles missing segment_cagr", {
  growth_data <- list(
    historical_cagr = 15.0,
    trend = "Stable"
  )

  company_info <- list(company_name = "TestCo")

  result <- format_growth_data_for_agent(growth_data, company_info, segment_cagr = NULL)

  expect_type(result, "character")
  expect_true(grepl("15", result))
  # Should not include segment CAGR line if NULL
})

test_that("format_growth_data_for_agent handles missing historical_cagr", {
  growth_data <- list(
    historical_cagr = NA,
    trend = "Unknown"
  )

  company_info <- list(company_name = "TestCo")

  result <- format_growth_data_for_agent(growth_data, company_info)

  expect_true(grepl("incomplete|unavailable", result, ignore.case = TRUE))
})

test_that("format_growth_data_for_agent handles error from extraction", {
  growth_data <- list(
    error = "Insufficient financial data"
  )

  company_info <- list(company_name = "TestCo")

  result <- format_growth_data_for_agent(growth_data, company_info)

  expect_true(grepl("unavailable", result, ignore.case = TRUE))
  expect_true(grepl("Insufficient financial data", result))
})

# ==============================================================================
# parse_growth_forecast Tests
# ==============================================================================

test_that("parse_growth_forecast extracts all scenario fields correctly", {
  json_response <- create_mock_growth_response(
    historical = 20, ai_exposure = 70, base = 30, bull = 40, bear = 22
  )

  result <- parse_growth_forecast(as.character(json_response))

  expect_true(result$parse_success)
  expect_equal(result$historical_cagr, 20)
  expect_equal(result$ai_exposure_pct, 70)
  expect_equal(result$base_cagr, 30)
  expect_equal(result$bull_cagr, 40)
  expect_equal(result$bear_cagr, 22)
})

test_that("parse_growth_forecast handles JSON in markdown code blocks", {
  markdown_response <- paste0(
    "```json\n",
    create_mock_growth_response(historical = 25, ai_exposure = 50, base = 28, bull = 35, bear = 20),
    "\n```"
  )

  result <- parse_growth_forecast(markdown_response)

  expect_true(result$parse_success)
  expect_equal(result$historical_cagr, 25)
  expect_equal(result$base_cagr, 28)
})

test_that("parse_growth_forecast extracts narrative correctly", {
  json_response <- create_mock_growth_response()

  result <- parse_growth_forecast(as.character(json_response))

  expect_true(result$parse_success)
  expect_type(result$narrative, "character")
  expect_true(grepl("growth|AI", result$narrative, ignore.case = TRUE))
})

test_that("parse_growth_forecast extracts key_risks as vector", {
  json_response <- create_mock_growth_response()

  result <- parse_growth_forecast(as.character(json_response))

  expect_true(result$parse_success)
  expect_type(result$key_risks, "character")
  expect_true(length(result$key_risks) >= 1)
})

test_that("parse_growth_forecast handles missing key_risks", {
  json_no_risks <- jsonlite::toJSON(
    list(
      historical_cagr = 18,
      ai_exposure_pct = 50,
      base_cagr = 22,
      bull_cagr = 28,
      bear_cagr = 16,
      narrative = "Growth forecast"
    ),
    auto_unbox = TRUE
  )

  result <- parse_growth_forecast(as.character(json_no_risks))

  expect_true(result$parse_success)
  expect_type(result$key_risks, "character")
  expect_equal(length(result$key_risks), 0)
})

test_that("parse_growth_forecast handles malformed JSON gracefully", {
  bad_json <- "{ this is not valid json }"

  expect_warning(result <- parse_growth_forecast(bad_json))

  expect_false(result$parse_success)
  expect_true(is.na(result$base_cagr))
  expect_true("error" %in% names(result))
})

test_that("parse_growth_forecast handles missing JSON", {
  no_json <- "This response has no JSON at all"

  result <- parse_growth_forecast(no_json)

  expect_false(result$parse_success)
  expect_true(is.na(result$base_cagr))
})

test_that("parse_growth_forecast handles empty response", {
  result <- parse_growth_forecast("")

  expect_false(result$parse_success)
  expect_true(is.na(result$base_cagr))
})

test_that("parse_growth_forecast handles NULL response", {
  result <- parse_growth_forecast(NULL)

  expect_false(result$parse_success)
  expect_true(is.na(result$base_cagr))
})

# ==============================================================================
# validate_growth_forecast Tests
# ==============================================================================

test_that("validate_growth_forecast accepts valid scenarios", {
  valid_result <- list(
    historical_cagr = 20,
    ai_exposure_pct = 60,
    base_cagr = 28,
    bull_cagr = 35,
    bear_cagr = 22,
    narrative = "Good growth",
    key_risks = c("Risk 1"),
    parse_success = TRUE
  )

  expect_true(validate_growth_forecast(valid_result))
})

test_that("validate_growth_forecast rejects failed parse", {
  failed_parse <- list(
    base_cagr = NA,
    parse_success = FALSE
  )

  expect_false(validate_growth_forecast(failed_parse))
})

test_that("validate_growth_forecast rejects missing CAGR values", {
  missing_cagr <- list(
    historical_cagr = 20,
    ai_exposure_pct = 60,
    base_cagr = 28,
    bull_cagr = NA,  # Missing
    bear_cagr = 22,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_growth_forecast(missing_cagr))
  expect_false(is_valid)
})

test_that("validate_growth_forecast rejects base CAGR out of range", {
  too_high <- list(
    base_cagr = 150,  # > 100
    bull_cagr = 160,
    bear_cagr = 140,
    ai_exposure_pct = 60,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_growth_forecast(too_high))
  expect_false(is_valid)

  too_low <- list(
    base_cagr = -25,  # < -20
    bull_cagr = -20,
    bear_cagr = -30,
    ai_exposure_pct = 60,
    parse_success = TRUE
  )

  expect_warning(is_valid2 <- validate_growth_forecast(too_low))
  expect_false(is_valid2)
})

test_that("validate_growth_forecast rejects invalid scenario ordering", {
  # Base > Bull (invalid)
  invalid_order1 <- list(
    base_cagr = 30,
    bull_cagr = 25,  # Should be > base
    bear_cagr = 20,
    ai_exposure_pct = 60,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_growth_forecast(invalid_order1))
  expect_false(is_valid)

  # Bear > Base (invalid)
  invalid_order2 <- list(
    base_cagr = 25,
    bull_cagr = 30,
    bear_cagr = 28,  # Should be < base
    ai_exposure_pct = 60,
    parse_success = TRUE
  )

  expect_warning(is_valid2 <- validate_growth_forecast(invalid_order2))
  expect_false(is_valid2)
})

test_that("validate_growth_forecast rejects AI exposure out of range", {
  too_high_exposure <- list(
    base_cagr = 25,
    bull_cagr = 30,
    bear_cagr = 20,
    ai_exposure_pct = 120,  # > 100
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_growth_forecast(too_high_exposure))
  expect_false(is_valid)

  negative_exposure <- list(
    base_cagr = 25,
    bull_cagr = 30,
    bear_cagr = 20,
    ai_exposure_pct = -10,  # < 0
    parse_success = TRUE
  )

  expect_warning(is_valid2 <- validate_growth_forecast(negative_exposure))
  expect_false(is_valid2)
})

test_that("validate_growth_forecast rejects excessive scenario spread", {
  # Bull spread > 2x base (for base > 5%)
  excessive_bull <- list(
    base_cagr = 20,
    bull_cagr = 70,  # Spread is 50, > 2*20
    bear_cagr = 15,
    ai_exposure_pct = 60,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_growth_forecast(excessive_bull))
  expect_false(is_valid)

  # Bear spread > 2x base
  excessive_bear <- list(
    base_cagr = 20,
    bull_cagr = 25,
    bear_cagr = -25,  # Spread is 45, > 2*20
    ai_exposure_pct = 60,
    parse_success = TRUE
  )

  expect_warning(is_valid2 <- validate_growth_forecast(excessive_bear))
  expect_false(is_valid2)
})

test_that("validate_growth_forecast allows reasonable scenario spreads", {
  reasonable <- list(
    base_cagr = 25,
    bull_cagr = 35,  # +10
    bear_cagr = 18,  # -7
    ai_exposure_pct = 60,
    parse_success = TRUE
  )

  expect_true(validate_growth_forecast(reasonable))
})

test_that("validate_growth_forecast handles boundary CAGR values", {
  low_bound <- list(
    base_cagr = -20,  # Minimum allowed
    bull_cagr = -10,
    bear_cagr = -25,  # Below base
    ai_exposure_pct = 30,
    parse_success = TRUE
  )

  # Will fail because bear (-25) < base (-20) is incorrect
  # But if we fix the ordering:
  low_bound_fixed <- list(
    base_cagr = -10,
    bull_cagr = -5,
    bear_cagr = -15,
    ai_exposure_pct = 30,
    parse_success = TRUE
  )

  expect_true(validate_growth_forecast(low_bound_fixed))

  high_bound <- list(
    base_cagr = 80,
    bull_cagr = 100,  # Maximum allowed
    bear_cagr = 60,
    ai_exposure_pct = 90,
    parse_success = TRUE
  )

  expect_true(validate_growth_forecast(high_bound))
})

# ==============================================================================
# calculate_blended_cagr Tests
# ==============================================================================

test_that("calculate_blended_cagr calculates correctly", {
  # 50/50 blend
  expect_equal(calculate_blended_cagr(20, 40, 50), 30)

  # 100% historical (0% AI)
  expect_equal(calculate_blended_cagr(20, 40, 0), 20)

  # 100% segment (100% AI)
  expect_equal(calculate_blended_cagr(20, 40, 100), 40)

  # 60% AI exposure
  # (15 * 0.4) + (35 * 0.6) = 6 + 21 = 27
  expect_equal(calculate_blended_cagr(15, 35, 60), 27)
})

test_that("calculate_blended_cagr handles decimal AI exposure", {
  result <- calculate_blended_cagr(18, 32, 65.5)
  # (18 * 0.345) + (32 * 0.655) = 6.21 + 20.96 = 27.17
  expect_equal(round(result, 2), 27.17)
})

test_that("calculate_blended_cagr handles negative historical CAGR", {
  result <- calculate_blended_cagr(-5, 25, 70)
  # (-5 * 0.3) + (25 * 0.7) = -1.5 + 17.5 = 16
  expect_equal(result, 16)
})

test_that("calculate_blended_cagr handles NA inputs", {
  expect_warning(result <- calculate_blended_cagr(NA, 30, 50))
  expect_true(is.na(result))

  expect_warning(result2 <- calculate_blended_cagr(20, NA, 50))
  expect_true(is.na(result2))

  expect_warning(result3 <- calculate_blended_cagr(20, 30, NA))
  expect_true(is.na(result3))
})

test_that("calculate_blended_cagr handles non-numeric inputs", {
  expect_warning(result <- calculate_blended_cagr("20", 30, 50))
  expect_true(is.na(result))
})

test_that("calculate_blended_cagr rejects AI exposure out of range", {
  expect_warning(result <- calculate_blended_cagr(20, 30, 150))  # > 100
  expect_true(is.na(result))

  expect_warning(result2 <- calculate_blended_cagr(20, 30, -10))  # < 0
  expect_true(is.na(result2))
})

test_that("calculate_blended_cagr produces reasonable outputs", {
  # Result should be between historical and segment
  result1 <- calculate_blended_cagr(10, 50, 40)
  expect_true(result1 >= 10 && result1 <= 50)

  result2 <- calculate_blended_cagr(30, 20, 60)
  expect_true(result2 >= 20 && result2 <= 30)
})

# ==============================================================================
# Integration Tests
# ==============================================================================

test_that("parse and validate work together for valid response", {
  json_response <- create_mock_growth_response(
    historical = 22, ai_exposure = 65, base = 30, bull = 38, bear = 24
  )

  parsed <- parse_growth_forecast(as.character(json_response))
  is_valid <- validate_growth_forecast(parsed)

  expect_true(parsed$parse_success)
  expect_true(is_valid)
})

test_that("parse and validate reject invalid response", {
  bad_json <- jsonlite::toJSON(
    list(
      historical_cagr = 20,
      ai_exposure_pct = 60,
      base_cagr = 30,
      bull_cagr = 25,  # Invalid: bull < base
      bear_cagr = 20,
      narrative = "Bad ordering"
    ),
    auto_unbox = TRUE
  )

  parsed <- parse_growth_forecast(as.character(bad_json))
  expect_true(parsed$parse_success)  # Parsing succeeds

  expect_warning(is_valid <- validate_growth_forecast(parsed))
  expect_false(is_valid)  # But validation fails
})

test_that("Full workflow: format → agent → parse → validate", {
  # 1. Format growth data
  growth_data <- list(
    historical_cagr = 18,
    recent_growth = 22,
    trend = "Accelerating"
  )
  company_info <- list(
    company_name = "AMD",
    primary_segment = "Compute",
    ai_exposure_level = "High"
  )
  context <- format_growth_data_for_agent(growth_data, company_info, segment_cagr = 35)
  expect_type(context, "character")

  # 2. Simulate agent response
  agent_response <- create_mock_growth_response()

  # 3. Parse response
  parsed <- parse_growth_forecast(as.character(agent_response))
  expect_true(parsed$parse_success)

  # 4. Validate
  is_valid <- validate_growth_forecast(parsed)
  expect_true(is_valid)

  # 5. Calculate blended CAGR
  blended <- calculate_blended_cagr(
    parsed$historical_cagr,
    35,  # segment CAGR
    parsed$ai_exposure_pct
  )
  expect_true(!is.na(blended))
  expect_true(is.numeric(blended))
})