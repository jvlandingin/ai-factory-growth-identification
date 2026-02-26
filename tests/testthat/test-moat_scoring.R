# Tests for Moat Scoring Module

# Source the moat scoring module
moat_scoring_path <- file.path(
  dirname(dirname(getwd())),
  "R", "scoring", "moat_scoring.R"
)

if (file.exists(moat_scoring_path)) {
  source(moat_scoring_path)
} else {
  # Try alternative path
  alt_path <- file.path("..", "..", "R", "scoring", "moat_scoring.R")
  if (file.exists(alt_path)) {
    source(alt_path)
  }
}

# Helper function to create mock moat response
create_mock_moat_response <- function(lock_in = 3, ecosystem = 4, switching = 3,
                                       scarcity = 4, overall = NULL) {
  if (is.null(overall)) {
    overall <- mean(c(lock_in, ecosystem, switching, scarcity))
  }

  jsonlite::toJSON(
    list(
      lock_in_score = lock_in,
      ecosystem_score = ecosystem,
      switching_costs_score = switching,
      scarcity_score = scarcity,
      overall_score = overall,
      narrative = "Strong moat analysis with competitive advantages",
      key_risks = list("Market competition", "Technology disruption")
    ),
    auto_unbox = TRUE
  )
}

# ==============================================================================
# format_moat_context Tests
# ==============================================================================

test_that("format_moat_context formats complete company info", {
  company_info <- list(
    company_name = "NVIDIA",
    primary_segment = "Compute Hardware",
    ai_exposure_level = "High",
    exposure_rationale = "Leading GPU provider for AI training workloads"
  )

  result <- format_moat_context(company_info)

  expect_type(result, "character")
  expect_true(grepl("NVIDIA", result))
  expect_true(grepl("Compute Hardware", result))
  expect_true(grepl("High", result))
  expect_true(grepl("GPU provider", result))
})

test_that("format_moat_context handles missing fields with defaults", {
  incomplete_info <- list(
    company_name = "TestCo"
  )

  result <- format_moat_context(incomplete_info)

  expect_type(result, "character")
  expect_true(grepl("TestCo", result))
  expect_true(grepl("Unknown", result))
})

test_that("format_moat_context handles empty list", {
  result <- format_moat_context(list())

  expect_type(result, "character")
  expect_true(grepl("Unknown", result))
})

# ==============================================================================
# parse_moat_score Tests
# ==============================================================================

test_that("parse_moat_score extracts all dimension scores correctly", {
  json_response <- create_mock_moat_response(
    lock_in = 4, ecosystem = 5, switching = 4, scarcity = 3
  )

  result <- parse_moat_score(as.character(json_response))

  expect_true(result$parse_success)
  expect_equal(result$lock_in_score, 4)
  expect_equal(result$ecosystem_score, 5)
  expect_equal(result$switching_costs_score, 4)
  expect_equal(result$scarcity_score, 3)
  expect_equal(result$overall_score, 4.0)  # Mean of 4,5,4,3
})

test_that("parse_moat_score calculates overall if not provided", {
  partial_json <- jsonlite::toJSON(
    list(
      lock_in_score = 3,
      ecosystem_score = 3,
      switching_costs_score = 3,
      scarcity_score = 3,
      narrative = "Moderate moat"
    ),
    auto_unbox = TRUE
  )

  result <- parse_moat_score(as.character(partial_json))

  expect_true(result$parse_success)
  expect_equal(result$overall_score, 3.0)
})

test_that("parse_moat_score handles JSON in markdown code blocks", {
  markdown_response <- paste0(
    "```json\n",
    create_mock_moat_response(lock_in = 5, ecosystem = 4, switching = 5, scarcity = 4),
    "\n```"
  )

  result <- parse_moat_score(markdown_response)

  expect_true(result$parse_success)
  expect_equal(result$lock_in_score, 5)
  expect_equal(result$ecosystem_score, 4)
})

test_that("parse_moat_score extracts narrative correctly", {
  json_response <- create_mock_moat_response()

  result <- parse_moat_score(as.character(json_response))

  expect_true(result$parse_success)
  expect_type(result$narrative, "character")
  expect_true(grepl("moat", result$narrative, ignore.case = TRUE))
})

test_that("parse_moat_score extracts key_risks as vector", {
  json_response <- create_mock_moat_response()

  result <- parse_moat_score(as.character(json_response))

  expect_true(result$parse_success)
  expect_type(result$key_risks, "character")
  expect_true(length(result$key_risks) >= 1)
})

test_that("parse_moat_score handles missing key_risks", {
  json_no_risks <- jsonlite::toJSON(
    list(
      lock_in_score = 3,
      ecosystem_score = 3,
      switching_costs_score = 3,
      scarcity_score = 3,
      overall_score = 3,
      narrative = "Analysis"
    ),
    auto_unbox = TRUE
  )

  result <- parse_moat_score(as.character(json_no_risks))

  expect_true(result$parse_success)
  expect_type(result$key_risks, "character")
  expect_equal(length(result$key_risks), 0)
})

test_that("parse_moat_score handles malformed JSON gracefully", {
  bad_json <- "{ this is not valid json }"

  expect_warning(result <- parse_moat_score(bad_json))

  expect_false(result$parse_success)
  expect_true(is.na(result$overall_score))
  expect_true("error" %in% names(result))
})

test_that("parse_moat_score handles missing JSON", {
  no_json <- "This response has no JSON at all"

  result <- parse_moat_score(no_json)

  expect_false(result$parse_success)
  expect_true(is.na(result$lock_in_score))
})

test_that("parse_moat_score handles empty response", {
  result <- parse_moat_score("")

  expect_false(result$parse_success)
  expect_true(is.na(result$overall_score))
})

test_that("parse_moat_score handles NULL response", {
  result <- parse_moat_score(NULL)

  expect_false(result$parse_success)
  expect_true(is.na(result$overall_score))
})

test_that("parse_moat_score handles partial dimension scores", {
  partial_json <- jsonlite::toJSON(
    list(
      lock_in_score = 4,
      ecosystem_score = 3,
      overall_score = 3.5,
      narrative = "Partial analysis"
    ),
    auto_unbox = TRUE
  )

  result <- parse_moat_score(as.character(partial_json))

  # Should parse successfully but validation may fail
  expect_true(result$parse_success)
  expect_equal(result$lock_in_score, 4)
  expect_equal(result$ecosystem_score, 3)
  expect_true(is.na(result$switching_costs_score))
})

# ==============================================================================
# validate_moat_score Tests
# ==============================================================================

test_that("validate_moat_score accepts valid complete score", {
  valid_result <- list(
    lock_in_score = 4,
    ecosystem_score = 3,
    switching_costs_score = 4,
    scarcity_score = 3,
    overall_score = 3.5,
    narrative = "Good moat",
    key_risks = c("Risk 1"),
    parse_success = TRUE
  )

  expect_true(validate_moat_score(valid_result))
})

test_that("validate_moat_score rejects failed parse", {
  failed_parse <- list(
    lock_in_score = NA,
    overall_score = NA,
    parse_success = FALSE
  )

  expect_false(validate_moat_score(failed_parse))
})

test_that("validate_moat_score rejects missing dimension scores", {
  missing_dims <- list(
    lock_in_score = 4,
    ecosystem_score = 3,
    switching_costs_score = NA,  # Missing
    scarcity_score = 3,
    overall_score = 3.3,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_moat_score(missing_dims))
  expect_false(is_valid)
})

test_that("validate_moat_score rejects out-of-range dimension scores", {
  out_of_range <- list(
    lock_in_score = 6,  # > 5
    ecosystem_score = 3,
    switching_costs_score = 4,
    scarcity_score = 3,
    overall_score = 4,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_moat_score(out_of_range))
  expect_false(is_valid)
})

test_that("validate_moat_score rejects negative dimension scores", {
  negative <- list(
    lock_in_score = -1,
    ecosystem_score = 3,
    switching_costs_score = 4,
    scarcity_score = 3,
    overall_score = 2.25,
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_moat_score(negative))
  expect_false(is_valid)
})

test_that("validate_moat_score rejects out-of-range overall score", {
  bad_overall <- list(
    lock_in_score = 3,
    ecosystem_score = 3,
    switching_costs_score = 3,
    scarcity_score = 3,
    overall_score = 6.5,  # > 5
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_moat_score(bad_overall))
  expect_false(is_valid)
})

test_that("validate_moat_score rejects misaligned overall score", {
  # Dimension scores average to 3.5, but overall is 5.0
  misaligned <- list(
    lock_in_score = 3,
    ecosystem_score = 4,
    switching_costs_score = 3,
    scarcity_score = 4,
    overall_score = 5.0,  # Should be 3.5
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_moat_score(misaligned))
  expect_false(is_valid)
})

test_that("validate_moat_score allows ±0.1 tolerance for overall", {
  # Overall is 3.6, dimensions average to 3.5 (within 0.1 tolerance)
  within_tolerance <- list(
    lock_in_score = 3,
    ecosystem_score = 4,
    switching_costs_score = 3,
    scarcity_score = 4,
    overall_score = 3.6,
    parse_success = TRUE
  )

  expect_true(validate_moat_score(within_tolerance))
})

test_that("validate_moat_score handles boundary scores (1 and 5)", {
  boundary_scores <- list(
    lock_in_score = 5,
    ecosystem_score = 1,
    switching_costs_score = 5,
    scarcity_score = 1,
    overall_score = 3.0,
    parse_success = TRUE
  )

  expect_true(validate_moat_score(boundary_scores))
})

# ==============================================================================
# calculate_moat_score Tests
# ==============================================================================

test_that("calculate_moat_score calculates average correctly", {
  expect_equal(calculate_moat_score(4, 4, 4, 4), 4.0)
  expect_equal(calculate_moat_score(3, 4, 3, 4), 3.5)
  expect_equal(calculate_moat_score(5, 4, 3, 2), 3.5)
  expect_equal(calculate_moat_score(1, 1, 1, 1), 1.0)
  expect_equal(calculate_moat_score(5, 5, 5, 5), 5.0)
})

test_that("calculate_moat_score handles mixed scores", {
  result <- calculate_moat_score(2.5, 3.5, 4.0, 3.0)
  expect_equal(result, 3.25)
})

test_that("calculate_moat_score handles NA inputs", {
  expect_warning(result <- calculate_moat_score(NA, 3, 4, 5))
  expect_true(is.na(result))

  expect_warning(result2 <- calculate_moat_score(3, 4, NA, 5))
  expect_true(is.na(result2))
})

test_that("calculate_moat_score handles non-numeric inputs", {
  expect_warning(result <- calculate_moat_score("3", 4, 4, 4))
  expect_true(is.na(result))
})

test_that("calculate_moat_score produces score in [0, 5] range", {
  # Extreme cases
  expect_true(calculate_moat_score(0, 0, 0, 0) >= 0)
  expect_true(calculate_moat_score(5, 5, 5, 5) <= 5)

  # Random valid scores
  for (i in 1:20) {
    scores <- runif(4, 0, 5)
    result <- calculate_moat_score(scores[1], scores[2], scores[3], scores[4])
    expect_true(result >= 0 && result <= 5,
                info = glue::glue("Failed for scores: {paste(scores, collapse=', ')}"))
  }
})

# ==============================================================================
# Integration Tests
# ==============================================================================

test_that("parse and validate work together for valid response", {
  json_response <- create_mock_moat_response(
    lock_in = 4.5, ecosystem = 3.5, switching = 4.0, scarcity = 4.0
  )

  parsed <- parse_moat_score(as.character(json_response))
  is_valid <- validate_moat_score(parsed)

  expect_true(parsed$parse_success)
  expect_true(is_valid)
})

test_that("parse and validate reject invalid response", {
  bad_json <- jsonlite::toJSON(
    list(
      lock_in_score = 6,  # Invalid: > 5
      ecosystem_score = 3,
      switching_costs_score = 4,
      scarcity_score = 3,
      overall_score = 4,
      narrative = "Bad score"
    ),
    auto_unbox = TRUE
  )

  parsed <- parse_moat_score(as.character(bad_json))
  expect_true(parsed$parse_success)  # Parsing succeeds

  expect_warning(is_valid <- validate_moat_score(parsed))
  expect_false(is_valid)  # But validation fails
})

test_that("Full workflow: format → agent → parse → validate", {
  # 1. Format context
  company_info <- list(
    company_name = "TestCo",
    primary_segment = "Compute",
    ai_exposure_level = "High",
    exposure_rationale = "Test"
  )
  context <- format_moat_context(company_info)
  expect_type(context, "character")

  # 2. Simulate agent response
  agent_response <- create_mock_moat_response()

  # 3. Parse response
  parsed <- parse_moat_score(as.character(agent_response))
  expect_true(parsed$parse_success)

  # 4. Validate
  is_valid <- validate_moat_score(parsed)
  expect_true(is_valid)
})
