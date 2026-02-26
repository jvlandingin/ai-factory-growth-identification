# Tests for Margin Scoring Module

# Source the margin scoring module
margin_scoring_path <- file.path(
  dirname(dirname(getwd())),
  "R", "scoring", "margin_scoring.R"
)

if (file.exists(margin_scoring_path)) {
  source(margin_scoring_path)
} else {
  # Try alternative path (when running from tests directory)
  alt_path <- file.path("..", "..", "R", "scoring", "margin_scoring.R")
  if (file.exists(alt_path)) {
    source(alt_path)
  }
}

# ==============================================================================
# calculate_margin_score Tests
# ==============================================================================

test_that("calculate_margin_score handles high margins correctly", {
  # ≥40% → 5.0
  expect_equal(calculate_margin_score(45.0), 5.0)
  expect_equal(calculate_margin_score(40.0), 5.0)
  expect_equal(calculate_margin_score(55.0), 5.0)
})

test_that("calculate_margin_score handles mid-high margins correctly", {
  # ≥30% → 4.0
  expect_equal(calculate_margin_score(35.0), 4.0)
  expect_equal(calculate_margin_score(30.0), 4.0)
  expect_equal(calculate_margin_score(39.9), 4.0)
})

test_that("calculate_margin_score handles mid margins correctly", {
  # ≥20% → 3.0
  expect_equal(calculate_margin_score(25.0), 3.0)
  expect_equal(calculate_margin_score(20.0), 3.0)
  expect_equal(calculate_margin_score(29.9), 3.0)
})

test_that("calculate_margin_score handles low-mid margins correctly", {
  # ≥10% → 2.0
  expect_equal(calculate_margin_score(15.0), 2.0)
  expect_equal(calculate_margin_score(10.0), 2.0)
  expect_equal(calculate_margin_score(19.9), 2.0)
})

test_that("calculate_margin_score handles low margins correctly", {
  # ≥5% → 1.0
  expect_equal(calculate_margin_score(8.0), 1.0)
  expect_equal(calculate_margin_score(5.0), 1.0)
  expect_equal(calculate_margin_score(9.9), 1.0)
})

test_that("calculate_margin_score handles very low/negative margins correctly", {
  # <5% → 1.0 (floor)
  expect_equal(calculate_margin_score(3.0), 1.0)
  expect_equal(calculate_margin_score(0.0), 1.0)
  expect_equal(calculate_margin_score(-5.0), 1.0)
})

test_that("calculate_margin_score applies positive momentum adjustment", {
  # YoY change > 300 bps → +0.5
  expect_equal(calculate_margin_score(25.0, 350), 3.5)  # 3.0 + 0.5
  expect_equal(calculate_margin_score(35.0, 400), 4.5)  # 4.0 + 0.5
  expect_equal(calculate_margin_score(45.0, 500), 5.0)  # 5.0 + 0.5, clamped to 5.0
})

test_that("calculate_margin_score applies negative momentum adjustment", {
  # YoY change < -300 bps → -0.5
  expect_equal(calculate_margin_score(25.0, -350), 2.5)  # 3.0 - 0.5
  expect_equal(calculate_margin_score(35.0, -400), 3.5)  # 4.0 - 0.5
  expect_equal(calculate_margin_score(8.0, -500), 1.0)   # 1.0 - 0.5, clamped to 1.0
})

test_that("calculate_margin_score does not adjust for small YoY changes", {
  # -300 < YoY < 300 bps → no adjustment
  expect_equal(calculate_margin_score(25.0, 200), 3.0)
  expect_equal(calculate_margin_score(25.0, -200), 3.0)
  expect_equal(calculate_margin_score(25.0, 0), 3.0)
})

test_that("calculate_margin_score clamps to [1, 5] range", {
  # Test upper clamp
  expect_equal(calculate_margin_score(50.0, 500), 5.0)  # Would be 5.5

  # Test lower clamp
  expect_equal(calculate_margin_score(3.0, -500), 1.0)  # Base 1.0 - 0.5 = 0.5, clamped to 1.0
})

test_that("calculate_margin_score handles NA inputs gracefully", {
  expect_warning(result <- calculate_margin_score(NA))
  expect_true(is.na(result))

  expect_warning(result2 <- calculate_margin_score("not_a_number"))
  expect_true(is.na(result2))
})

test_that("calculate_margin_score handles NA yoy_change_bps", {
  # Should ignore NA YoY and return base score
  expect_equal(calculate_margin_score(25.0, NA), 3.0)
})

# ==============================================================================
# format_margin_data_for_agent Tests
# ==============================================================================

test_that("format_margin_data_for_agent formats complete data correctly", {
  margin_data <- list(
    current_margin = 28.5,
    yoy_change_bps = 220,
    trend = "Expanding",
    fiscal_year = 2023
  )

  result <- format_margin_data_for_agent(margin_data)

  expect_type(result, "character")
  expect_true(grepl("28.5%", result))
  expect_true(grepl("\\+220 bps", result))
  expect_true(grepl("Expanding", result))
  expect_true(grepl("FY2023", result))
})

test_that("format_margin_data_for_agent handles negative YoY change", {
  margin_data <- list(
    current_margin = 22.0,
    yoy_change_bps = -150,
    trend = "Compressing",
    fiscal_year = 2023
  )

  result <- format_margin_data_for_agent(margin_data)

  expect_true(grepl("-150 bps", result))
  expect_true(grepl("Compressing", result))
})

test_that("format_margin_data_for_agent handles zero YoY change", {
  margin_data <- list(
    current_margin = 30.0,
    yoy_change_bps = 0,
    trend = "Stable",
    fiscal_year = 2023
  )

  result <- format_margin_data_for_agent(margin_data)

  expect_true(grepl("No YoY data", result) || grepl("Stable", result))
})

test_that("format_margin_data_for_agent handles missing YoY data", {
  margin_data <- list(
    current_margin = 25.0,
    trend = "Unknown",
    fiscal_year = 2023
  )

  result <- format_margin_data_for_agent(margin_data)

  expect_type(result, "character")
  expect_true(grepl("25", result))
})

test_that("format_margin_data_for_agent handles missing margin", {
  margin_data <- list(
    current_margin = NA,
    yoy_change_bps = 100,
    trend = "Expanding",
    fiscal_year = 2023
  )

  result <- format_margin_data_for_agent(margin_data)

  expect_true(grepl("incomplete|unavailable", result, ignore.case = TRUE))
})

test_that("format_margin_data_for_agent handles error from extraction", {
  margin_data <- list(
    error = "Insufficient financial data"
  )

  result <- format_margin_data_for_agent(margin_data)

  expect_true(grepl("unavailable", result, ignore.case = TRUE))
  expect_true(grepl("Insufficient financial data", result))
})

# ==============================================================================
# parse_margin_score Tests
# ==============================================================================

test_that("parse_margin_score extracts valid JSON correctly", {
  json_response <- jsonlite::toJSON(
    list(
      current_margin_pct = 32.5,
      yoy_change_bps = 180,
      margin_score = 4.0,
      trend_assessment = "Expanding",
      narrative = "Strong margin expansion driven by operating leverage"
    ),
    auto_unbox = TRUE
  )

  result <- parse_margin_score(as.character(json_response))

  expect_true(result$parse_success)
  expect_equal(result$current_margin_pct, 32.5)
  expect_equal(result$yoy_change_bps, 180)
  expect_equal(result$margin_score, 4.0)
  expect_equal(result$trend_assessment, "Expanding")
  expect_true(grepl("operating leverage", result$narrative))
})

test_that("parse_margin_score handles JSON in markdown code blocks", {
  markdown_response <- "```json\n{\"current_margin_pct\": 28.0, \"yoy_change_bps\": 120, \"margin_score\": 3.0, \"trend_assessment\": \"Stable\", \"narrative\": \"Margins stable\"}\n```"

  result <- parse_margin_score(markdown_response)

  expect_true(result$parse_success)
  expect_equal(result$current_margin_pct, 28.0)
  expect_equal(result$margin_score, 3.0)
})

test_that("parse_margin_score handles malformed JSON gracefully", {
  bad_json <- "{ this is not valid json }"

  expect_warning(result <- parse_margin_score(bad_json))

  expect_false(result$parse_success)
  expect_true(is.na(result$margin_score))
  expect_true("error" %in% names(result))
})

test_that("parse_margin_score handles missing JSON", {
  no_json <- "This response has no JSON in it at all"

  result <- parse_margin_score(no_json)

  expect_false(result$parse_success)
  expect_true(is.na(result$margin_score))
})

test_that("parse_margin_score handles empty response", {
  result <- parse_margin_score("")

  expect_false(result$parse_success)
  expect_true(is.na(result$margin_score))
})

test_that("parse_margin_score handles NULL response", {
  result <- parse_margin_score(NULL)

  expect_false(result$parse_success)
  expect_true(is.na(result$margin_score))
})

# ==============================================================================
# validate_margin_score Tests
# ==============================================================================

test_that("validate_margin_score accepts valid score", {
  valid_result <- list(
    current_margin_pct = 30.0,
    yoy_change_bps = 150,
    margin_score = 4.0,
    trend_assessment = "Expanding",
    narrative = "Good margins",
    parse_success = TRUE
  )

  expect_true(validate_margin_score(valid_result))
})

test_that("validate_margin_score rejects failed parse", {
  failed_parse <- list(
    current_margin_pct = NA,
    margin_score = NA,
    parse_success = FALSE
  )

  expect_false(validate_margin_score(failed_parse))
})

test_that("validate_margin_score rejects out-of-range scores", {
  too_high <- list(
    margin_score = 6.5,
    parse_success = TRUE
  )
  expect_false(validate_margin_score(too_high))

  too_low <- list(
    margin_score = -1.0,
    parse_success = TRUE
  )
  expect_false(validate_margin_score(too_low))
})

test_that("validate_margin_score rejects NA score", {
  na_score <- list(
    margin_score = NA,
    parse_success = TRUE
  )

  expect_false(validate_margin_score(na_score))
})

test_that("validate_margin_score checks alignment with expected margin", {
  # Score 4.0 should align with ~30-40% margin
  result <- list(
    current_margin_pct = 35.0,
    yoy_change_bps = 100,
    margin_score = 4.0,
    trend_assessment = "Expanding",
    parse_success = TRUE
  )

  expect_true(validate_margin_score(result, expected_margin_pct = 35.0))
})

test_that("validate_margin_score rejects misaligned score", {
  # Score 5.0 doesn't align with 20% margin (should be 3.0)
  result <- list(
    current_margin_pct = 20.0,
    yoy_change_bps = 0,
    margin_score = 5.0,
    trend_assessment = "Stable",
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_margin_score(result, expected_margin_pct = 20.0))
  expect_false(is_valid)
})

test_that("validate_margin_score allows ±0.5 tolerance", {
  # 25% margin → base score 3.0, agent returns 3.4 (within tolerance)
  result <- list(
    current_margin_pct = 25.0,
    yoy_change_bps = 0,
    margin_score = 3.4,
    trend_assessment = "Stable",
    parse_success = TRUE
  )

  expect_true(validate_margin_score(result, expected_margin_pct = 25.0))
})

test_that("validate_margin_score rejects invalid trend assessment", {
  invalid_trend <- list(
    current_margin_pct = 30.0,
    margin_score = 4.0,
    trend_assessment = "InvalidTrend",
    parse_success = TRUE
  )

  expect_warning(is_valid <- validate_margin_score(invalid_trend))
  expect_false(is_valid)
})

test_that("validate_margin_score accepts valid trend assessments", {
  valid_trends <- c("Expanding", "Stable", "Compressing")

  for (trend in valid_trends) {
    result <- list(
      margin_score = 3.0,
      trend_assessment = trend,
      parse_success = TRUE
    )
    expect_true(validate_margin_score(result), info = glue::glue("Failed for trend: {trend}"))
  }
})

# ==============================================================================
# Helper Function Tests
# ==============================================================================

test_that("extract_json_from_response extracts from markdown", {
  markdown <- '```json\n{"key": "value"}\n```'
  result <- extract_json_from_response(markdown)

  expect_type(result, "character")
  expect_true(grepl("key", result))
})

test_that("extract_json_from_response extracts raw JSON", {
  raw_json <- '{"key": "value", "nested": {"inner": 123}}'
  result <- extract_json_from_response(raw_json)

  expect_type(result, "character")
  expect_true(grepl("key", result))
})

test_that("extract_json_from_response returns NULL for no JSON", {
  no_json <- "This has no JSON"
  result <- extract_json_from_response(no_json)

  expect_null(result)
})

test_that("extract_json_from_response handles empty input", {
  expect_null(extract_json_from_response(""))
  expect_null(extract_json_from_response(NULL))
})

test_that("null-coalescing operator works correctly", {
  expect_equal(NULL %||% "default", "default")
  expect_equal("value" %||% "default", "value")
  expect_equal(0 %||% "default", 0)
  expect_equal(FALSE %||% "default", FALSE)
})
