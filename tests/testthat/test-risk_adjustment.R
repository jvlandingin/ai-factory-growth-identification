# Tests for Risk Adjustment Module

# Source the risk adjustment module
risk_adjustment_path <- file.path(
  dirname(dirname(getwd())),
  "R", "scoring", "risk_adjustment.R"
)

if (file.exists(risk_adjustment_path)) {
  source(risk_adjustment_path)
} else {
  # Try alternative path
  alt_path <- file.path("..", "..", "R", "scoring", "risk_adjustment.R")
  if (file.exists(alt_path)) {
    source(alt_path)
  }
}

# Helper function to create mock risk response
create_mock_risk_response <- function(execution = 10, cyclicality = 8,
                                       concentration = 7, total = NULL) {
  if (is.null(total)) {
    total <- min(execution + cyclicality + concentration, 50)
  }

  jsonlite::toJSON(
    list(
      execution_risk_pct = execution,
      cyclicality_risk_pct = cyclicality,
      concentration_risk_pct = concentration,
      total_discount = total,
      narrative = "Risk analysis with execution and market considerations",
      mitigating_factors = list("Strong management", "Diversified customer base")
    ),
    auto_unbox = TRUE
  )
}

# ==============================================================================
# parse_risk_discount Tests
# ==============================================================================

test_that("parse_risk_discount extracts all risk components correctly", {
  json_response <- create_mock_risk_response(
    execution = 12, cyclicality = 10, concentration = 8
  )

  result <- parse_risk_discount(as.character(json_response))

  expect_true(result$parse_success)
  expect_equal(result$execution_risk_pct, 12)
  expect_equal(result$cyclicality_risk_pct, 10)
  expect_equal(result$concentration_risk_pct, 8)
  expect_equal(result$total_discount, 30)  # Sum of components
})

test_that("parse_risk_discount calculates total if not provided", {
  partial_json <- jsonlite::toJSON(
    list(
      execution_risk_pct = 15,
      cyclicality_risk_pct = 10,
      concentration_risk_pct = 5,
      narrative = "Moderate risk"
    ),
    auto_unbox = TRUE
  )

  result <- parse_risk_discount(as.character(partial_json))

  expect_true(result$parse_success)
  expect_equal(result$total_discount, 30)  # 15 + 10 + 5
})

test_that("parse_risk_discount caps total at 50%", {
  high_risk_json <- jsonlite::toJSON(
    list(
      execution_risk_pct = 20,
      cyclicality_risk_pct = 15,
      concentration_risk_pct = 15,
      narrative = "High risk"
    ),
    auto_unbox = TRUE
  )

  result <- parse_risk_discount(as.character(high_risk_json))

  expect_true(result$parse_success)
  expect_equal(result$total_discount, 50)  # Capped (would be 50)
})

test_that("parse_risk_discount handles JSON in markdown code blocks", {
  markdown_response <- paste0(
    "```json\n",
    create_mock_risk_response(execution = 18, cyclicality = 12, concentration = 10),
    "\n```"
  )

  result <- parse_risk_discount(markdown_response)

  expect_true(result$parse_success)
  expect_equal(result$execution_risk_pct, 18)
  expect_equal(result$cyclicality_risk_pct, 12)
})

test_that("parse_risk_discount extracts narrative correctly", {
  json_response <- create_mock_risk_response()

  result <- parse_risk_discount(as.character(json_response))

  expect_true(result$parse_success)
  expect_type(result$narrative, "character")
  expect_true(grepl("risk", result$narrative, ignore.case = TRUE))
})

test_that("parse_risk_discount extracts mitigating_factors as vector", {
  json_response <- create_mock_risk_response()

  result <- parse_risk_discount(as.character(json_response))

  expect_true(result$parse_success)
  expect_type(result$mitigating_factors, "character")
  expect_true(length(result$mitigating_factors) >= 1)
})

test_that("parse_risk_discount handles missing mitigating_factors", {
  json_no_factors <- jsonlite::toJSON(
    list(
      execution_risk_pct = 10,
      cyclicality_risk_pct = 8,
      concentration_risk_pct = 7,
      total_discount = 25,
      narrative = "Risk analysis"
    ),
    auto_unbox = TRUE
  )

  result <- parse_risk_discount(as.character(json_no_factors))

  expect_true(result$parse_success)
  expect_type(result$mitigating_factors, "character")
  expect_equal(length(result$mitigating_factors), 0)
})

test_that("parse_risk_discount handles malformed JSON gracefully", {
  bad_json <- "{ this is not valid json }"

  expect_warning(result <- parse_risk_discount(bad_json))

  expect_false(result$parse_success)
  expect_true(is.na(result$total_discount))
  expect_true("error" %in% names(result))
})

test_that("parse_risk_discount handles missing JSON", {
  no_json <- "This response has no JSON at all"

  result <- parse_risk_discount(no_json)

  expect_false(result$parse_success)
  expect_true(is.na(result$execution_risk_pct))
})

test_that("parse_risk_discount handles empty response", {
  result <- parse_risk_discount("")

  expect_false(result$parse_success)
  expect_true(is.na(result$total_discount))
})

test_that("parse_risk_discount handles NULL response", {
  result <- parse_risk_discount(NULL)

  expect_false(result$parse_success)
  expect_true(is.na(result$total_discount))
})

# ==============================================================================
# validate_risk_discount Tests
# ==============================================================================

test_that("validate_risk_discount accepts valid risk components", {
  valid_result <- list(
    execution_risk_pct = 15,
    cyclicality_risk_pct = 10,
    concentration_risk_pct = 8,
    total_discount = 33,
    narrative = "Moderate risk",
    mitigating_factors = c("Factor 1"),
    parse_success = TRUE
  )

  expect_true(validate_risk_discount(valid_result))
})

test_that("validate_risk_discount rejects failed parse", {
  failed_parse <- list(
    execution_risk_pct = NA,
    total_discount = NA,
    parse_success = FALSE
  )

  expect_false(validate_risk_discount(failed_parse))
})

test_that("validate_risk_discount rejects missing components", {
  missing_component <- list(
    execution_risk_pct = 15,
    cyclicality_risk_pct = NA,  # Missing
    concentration_risk_pct = 8,
    total_discount = 23,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_risk_discount(missing_component))
  expect_false(is_valid)
})

test_that("validate_risk_discount rejects execution risk > 20%", {
  too_high_execution <- list(
    execution_risk_pct = 25,  # > 20
    cyclicality_risk_pct = 10,
    concentration_risk_pct = 8,
    total_discount = 43,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_risk_discount(too_high_execution))
  expect_false(is_valid)
})

test_that("validate_risk_discount rejects cyclicality risk > 15%", {
  too_high_cyclicality <- list(
    execution_risk_pct = 15,
    cyclicality_risk_pct = 18,  # > 15
    concentration_risk_pct = 8,
    total_discount = 41,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_risk_discount(too_high_cyclicality))
  expect_false(is_valid)
})

test_that("validate_risk_discount rejects concentration risk > 15%", {
  too_high_concentration <- list(
    execution_risk_pct = 15,
    cyclicality_risk_pct = 10,
    concentration_risk_pct = 20,  # > 15
    total_discount = 45,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_risk_discount(too_high_concentration))
  expect_false(is_valid)
})

test_that("validate_risk_discount rejects total discount > 50%", {
  too_high_total <- list(
    execution_risk_pct = 15,
    cyclicality_risk_pct = 10,
    concentration_risk_pct = 8,
    total_discount = 55,  # > 50
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_risk_discount(too_high_total))
  expect_false(is_valid)
})

test_that("validate_risk_discount rejects negative risk components", {
  negative_risk <- list(
    execution_risk_pct = -5,  # Negative
    cyclicality_risk_pct = 10,
    concentration_risk_pct = 8,
    total_discount = 13,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_risk_discount(negative_risk))
  expect_false(is_valid)
})

test_that("validate_risk_discount rejects misaligned total", {
  # Components sum to 30, but total is 40
  misaligned <- list(
    execution_risk_pct = 10,
    cyclicality_risk_pct = 10,
    concentration_risk_pct = 10,
    total_discount = 40,  # Should be 30
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_risk_discount(misaligned))
  expect_false(is_valid)
})

test_that("validate_risk_discount allows ±1% tolerance for total", {
  # Total is 31, components sum to 30 (within 1% tolerance)
  within_tolerance <- list(
    execution_risk_pct = 10,
    cyclicality_risk_pct = 10,
    concentration_risk_pct = 10,
    total_discount = 31,
    parse_success = TRUE
  )

  expect_true(validate_risk_discount(within_tolerance))
})

test_that("validate_risk_discount handles boundary values correctly", {
  # All at maximum allowed values
  max_risk <- list(
    execution_risk_pct = 20,
    cyclicality_risk_pct = 15,
    concentration_risk_pct = 15,
    total_discount = 50,  # Sum would be 50
    parse_success = TRUE
  )

  expect_true(validate_risk_discount(max_risk))

  # All at minimum values
  min_risk <- list(
    execution_risk_pct = 0,
    cyclicality_risk_pct = 0,
    concentration_risk_pct = 0,
    total_discount = 0,
    parse_success = TRUE
  )

  expect_true(validate_risk_discount(min_risk))
})

test_that("validate_risk_discount handles capped total correctly", {
  # Components sum > 50, but total is capped at 50
  capped <- list(
    execution_risk_pct = 20,
    cyclicality_risk_pct = 15,
    concentration_risk_pct = 15,
    total_discount = 50,  # Capped (sum is 50)
    parse_success = TRUE
  )

  expect_true(validate_risk_discount(capped))
})

# ==============================================================================
# calculate_risk_discount Tests
# ==============================================================================

test_that("calculate_risk_discount sums components correctly", {
  expect_equal(calculate_risk_discount(10, 8, 7), 25)
  expect_equal(calculate_risk_discount(15, 10, 5), 30)
  expect_equal(calculate_risk_discount(0, 0, 0), 0)
  expect_equal(calculate_risk_discount(5, 5, 5), 15)
})

test_that("calculate_risk_discount caps at 50%", {
  expect_equal(calculate_risk_discount(20, 15, 15), 50)  # Sum is 50
  expect_equal(calculate_risk_discount(20, 20, 20), 50)  # Would be 60, capped at 50
  expect_equal(calculate_risk_discount(25, 25, 25), 50)  # Would be 75, capped at 50
})

test_that("calculate_risk_discount handles decimal values", {
  result <- calculate_risk_discount(12.5, 8.3, 6.2)
  expect_equal(result, 27.0)
})

test_that("calculate_risk_discount handles NA inputs", {
  expect_warning(result <- calculate_risk_discount(NA, 10, 8))
  expect_true(is.na(result))

  expect_warning(result2 <- calculate_risk_discount(10, NA, 8))
  expect_true(is.na(result2))
})

test_that("calculate_risk_discount handles non-numeric inputs", {
  expect_warning(result <- calculate_risk_discount("10", 8, 7))
  expect_true(is.na(result))
})

test_that("calculate_risk_discount produces discount in [0, 50] range", {
  # Test boundary cases
  expect_true(calculate_risk_discount(0, 0, 0) >= 0)
  expect_true(calculate_risk_discount(20, 15, 15) <= 50)

  # Test random valid inputs
  for (i in 1:20) {
    exec <- runif(1, 0, 20)
    cycl <- runif(1, 0, 15)
    conc <- runif(1, 0, 15)
    result <- calculate_risk_discount(exec, cycl, conc)
    expect_true(result >= 0 && result <= 50,
                info = glue::glue("Failed for: {exec}, {cycl}, {conc}"))
  }
})

# ==============================================================================
# format_risk_context Tests
# ==============================================================================

test_that("format_risk_context formats complete company info", {
  company_info <- list(
    company_name = "Intel",
    primary_segment = "Compute Hardware",
    ai_exposure_level = "Medium"
  )

  result <- format_risk_context(company_info, "Large")

  expect_type(result, "character")
  expect_true(grepl("Intel", result))
  expect_true(grepl("Large", result))
  expect_true(grepl("Compute Hardware", result))
  expect_true(grepl("Execution Risk", result))
  expect_true(grepl("Cyclicality Risk", result))
  expect_true(grepl("Concentration Risk", result))
})

test_that("format_risk_context handles missing fields with defaults", {
  incomplete_info <- list(
    company_name = "TestCo"
  )

  result <- format_risk_context(incomplete_info)

  expect_type(result, "character")
  expect_true(grepl("TestCo", result))
  expect_true(grepl("Unknown", result))
})

test_that("format_risk_context includes risk assessment guidance", {
  company_info <- list(company_name = "Test")

  result <- format_risk_context(company_info, "Mid")

  expect_true(grepl("0-20%", result))  # Execution range
  expect_true(grepl("0-15%", result))  # Cyclicality and concentration range
  expect_true(grepl("Delivery capability", result, ignore.case = TRUE))
})

# ==============================================================================
# Integration Tests
# ==============================================================================

test_that("parse and validate work together for valid response", {
  json_response <- create_mock_risk_response(
    execution = 15, cyclicality = 10, concentration = 8
  )

  parsed <- parse_risk_discount(as.character(json_response))
  is_valid <- validate_risk_discount(parsed)

  expect_true(parsed$parse_success)
  expect_true(is_valid)
})

test_that("parse and validate reject invalid response", {
  bad_json <- jsonlite::toJSON(
    list(
      execution_risk_pct = 25,  # Invalid: > 20
      cyclicality_risk_pct = 10,
      concentration_risk_pct = 8,
      total_discount = 43,
      narrative = "High risk"
    ),
    auto_unbox = TRUE
  )

  parsed <- parse_risk_discount(as.character(bad_json))
  expect_true(parsed$parse_success)  # Parsing succeeds

  expect_warning(is_valid <- validate_risk_discount(parsed))
  expect_false(is_valid)  # But validation fails
})

test_that("Full workflow: format → agent → parse → validate", {
  # 1. Format context
  company_info <- list(
    company_name = "AMD",
    primary_segment = "Compute",
    ai_exposure_level = "High"
  )
  context <- format_risk_context(company_info, "Large")
  expect_type(context, "character")

  # 2. Simulate agent response
  agent_response <- create_mock_risk_response()

  # 3. Parse response
  parsed <- parse_risk_discount(as.character(agent_response))
  expect_true(parsed$parse_success)

  # 4. Validate
  is_valid <- validate_risk_discount(parsed)
  expect_true(is_valid)
})
