# Margin Scoring Module
# Converts operating margin % to 0-5 score and provides margin context for agents

#' Calculate Margin Score from Operating Margin %
#'
#' Converts operating margin percentage to a normalized 0-5 score.
#' Base scale: ≥40% → 5, ≥30% → 4, ≥20% → 3, ≥10% → 2, ≥5% → 1, else 0
#' Adjusts for momentum: +0.5 if YoY change > 300 bps, -0.5 if < -300 bps
#'
#' @param operating_margin_pct Current operating margin as percentage (0-100)
#' @param yoy_change_bps Year-over-year change in basis points (default 0)
#' @return Numeric margin score (0-5)
#' @export
#' @examples
#' calculate_margin_score(45.0)  # High margin → 5.0
#' calculate_margin_score(25.0, 350)  # Mid margin + strong expansion → 3.5
#' calculate_margin_score(35.0, -400)  # Mid-high margin + contraction → 3.5
calculate_margin_score <- function(operating_margin_pct, yoy_change_bps = 0) {
  # Handle NA or invalid inputs
  if (is.na(operating_margin_pct) || !is.numeric(operating_margin_pct)) {
    warning("Invalid operating_margin_pct, returning NA")
    return(NA_real_)
  }

  # Base score from operating margin %
  base_score <- dplyr::case_when(
    operating_margin_pct >= 40 ~ 5.0,
    operating_margin_pct >= 30 ~ 4.0,
    operating_margin_pct >= 20 ~ 3.0,
    operating_margin_pct >= 10 ~ 2.0,
    operating_margin_pct >= 5  ~ 1.0,
    TRUE ~ 0.0
  )

  # Adjust for YoY momentum
  adjustment <- 0.0
  if (!is.na(yoy_change_bps) && is.numeric(yoy_change_bps)) {
    if (yoy_change_bps > 300) {
      adjustment <- 0.5  # Expanding margins
    } else if (yoy_change_bps < -300) {
      adjustment <- -0.5  # Compressing margins
    }
  }

  # Apply adjustment and clamp to [0, 5]
  final_score <- base_score + adjustment
  final_score <- max(0.0, min(5.0, final_score))

  return(final_score)
}


#' Format Margin Data for Agent Prompt
#'
#' Formats margin data from extract_operating_margin() into a string suitable
#' for inclusion in agent prompts.
#'
#' @param margin_data List from extract_operating_margin() with fields:
#'   current_margin, yoy_change_bps, trend, fiscal_year
#' @return Character string formatted for agent consumption
#' @export
#' @examples
#' margin_data <- list(
#'   current_margin = 28.5,
#'   yoy_change_bps = 220,
#'   trend = "Expanding",
#'   fiscal_year = 2023
#' )
#' format_margin_data_for_agent(margin_data)
format_margin_data_for_agent <- function(margin_data) {
  # Handle error case from extract_operating_margin
  if ("error" %in% names(margin_data)) {
    return(glue::glue(
      "Operating margin data unavailable: {margin_data$error}"
    ))
  }

  # Extract fields with defaults
  current_margin <- margin_data$current_margin %||% NA_real_
  yoy_change_bps <- margin_data$yoy_change_bps %||% 0
  trend <- margin_data$trend %||% "Unknown"
  fiscal_year <- margin_data$fiscal_year %||% "N/A"

  # Handle missing data
  if (is.na(current_margin)) {
    return("Operating margin data is incomplete or unavailable")
  }

  # Format YoY change with sign
  yoy_text <- if (!is.na(yoy_change_bps) && yoy_change_bps != 0) {
    sign_char <- ifelse(yoy_change_bps > 0, "+", "")
    glue::glue("{sign_char}{yoy_change_bps} bps YoY")
  } else {
    "No YoY data"
  }

  # Build formatted string
  glue::glue(
    "Operating Margin (FY{fiscal_year}): {round(current_margin, 1)}%\n",
    "Trend: {trend} ({yoy_text})"
  )
}


#' Parse Margin Score from Agent Response
#'
#' Extracts margin score and analysis from MarginAgent JSON response.
#' Handles JSON embedded in markdown code blocks.
#'
#' @param agent_response Character string containing agent's JSON response
#' @return List with fields:
#'   - current_margin_pct: Numeric operating margin %
#'   - yoy_change_bps: Numeric YoY change in basis points
#'   - margin_score: Numeric score (0-5)
#'   - trend_assessment: Character ("Expanding", "Stable", "Compressing")
#'   - narrative: Character analysis text
#'   - parse_success: Logical indicating successful parsing
#' @export
parse_margin_score <- function(agent_response) {
  # Default error response
  error_result <- list(
    current_margin_pct = NA_real_,
    yoy_change_bps = NA_real_,
    margin_score = NA_real_,
    trend_assessment = NA_character_,
    narrative = NA_character_,
    parse_success = FALSE,
    error = "Parsing failed"
  )

  tryCatch(
    {
      # Extract JSON from response (handles markdown code blocks)
      json_text <- extract_json_from_response(agent_response)

      if (is.null(json_text)) {
        error_result$error <- "No JSON found in response"
        return(error_result)
      }

      # Parse JSON
      parsed <- jsonlite::fromJSON(json_text, simplifyVector = TRUE)

      # Extract required fields
      result <- list(
        current_margin_pct = as.numeric(parsed$current_margin_pct %||% NA),
        yoy_change_bps = as.numeric(parsed$yoy_change_bps %||% NA),
        margin_score = as.numeric(parsed$margin_score %||% NA),
        trend_assessment = as.character(parsed$trend_assessment %||% NA),
        narrative = as.character(parsed$narrative %||% NA),
        parse_success = TRUE
      )

      return(result)
    },
    error = function(e) {
      error_result$error <- as.character(e$message)
      warning(glue::glue("Failed to parse margin score: {e$message}"))
      return(error_result)
    }
  )
}


#' Validate Margin Score Result
#'
#' Validates that margin score is in valid range and aligns with the
#' actual operating margin percentage.
#'
#' @param margin_result List from parse_margin_score()
#' @param expected_margin_pct Expected operating margin % from financial data
#' @return Logical TRUE if valid, FALSE otherwise
#' @export
validate_margin_score <- function(margin_result, expected_margin_pct = NULL) {
  # Check parse success
  if (!isTRUE(margin_result$parse_success)) {
    return(FALSE)
  }

  # Extract score
  score <- margin_result$margin_score

  # Check score is numeric and in range
  if (is.na(score) || !is.numeric(score)) {
    return(FALSE)
  }

  if (score < 0 || score > 5) {
    return(FALSE)
  }

  # If expected margin provided, check alignment
  if (!is.null(expected_margin_pct) && !is.na(expected_margin_pct)) {
    # Calculate expected score
    expected_score <- calculate_margin_score(
      expected_margin_pct,
      margin_result$yoy_change_bps %||% 0
    )

    # Allow ±0.5 tolerance
    if (!is.na(expected_score)) {
      if (abs(score - expected_score) > 0.5) {
        warning(glue::glue(
          "Margin score {score} does not align with expected {expected_score} ",
          "(from {expected_margin_pct}% margin)"
        ))
        return(FALSE)
      }
    }
  }

  # Check trend assessment is valid
  valid_trends <- c("Expanding", "Stable", "Compressing")
  if (!is.na(margin_result$trend_assessment)) {
    if (!margin_result$trend_assessment %in% valid_trends) {
      warning(glue::glue(
        "Invalid trend_assessment: {margin_result$trend_assessment}"
      ))
      return(FALSE)
    }
  }

  return(TRUE)
}


#' Extract JSON from Agent Response
#'
#' Helper function to extract JSON from markdown code blocks or plain text.
#' Used by parser functions across scoring modules.
#'
#' @param response Character string containing JSON (possibly in markdown)
#' @return Character string with extracted JSON, or NULL if not found
#' @keywords internal
extract_json_from_response <- function(response) {
  if (is.null(response) || !is.character(response) || nchar(response) == 0) {
    return(NULL)
  }

  # Try to extract from markdown code block: ```json ... ```
  json_pattern <- "```(?:json)?\\s*\\n?(\\{.*?\\})\\s*\\n?```"
  matches <- stringr::str_match(response, json_pattern)

  if (!is.na(matches[1, 2])) {
    return(matches[1, 2])
  }

  # Try to extract raw JSON object { ... }
  json_pattern2 <- "(\\{[^{}]*(?:\\{[^{}]*\\}[^{}]*)*\\})"
  matches2 <- stringr::str_match(response, json_pattern2)

  if (!is.na(matches2[1, 2])) {
    return(matches2[1, 2])
  }

  # If no match, return NULL
  return(NULL)
}


#' Null-coalescing Operator
#'
#' Returns the right-hand side if left-hand side is NULL.
#' Similar to %||% in rlang.
#'
#' @param a Left-hand side value
#' @param b Right-hand side value (default if a is NULL)
#' @return a if not NULL, otherwise b
#' @keywords internal
`%||%` <- function(a, b) {
  if (is.null(a)) b else a
}
