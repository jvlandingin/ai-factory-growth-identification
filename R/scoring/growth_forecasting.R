# Growth Forecasting Module
# Formats growth data for agents and parses growth forecast scenarios

# Source margin_scoring for helper functions
if (!exists("extract_json_from_response")) {
  # Try multiple paths to find margin_scoring.R
  possible_paths <- c(
    file.path("R", "scoring", "margin_scoring.R"),  # From project root
    file.path("..", "..", "R", "scoring", "margin_scoring.R"),  # From tests/testthat
    "margin_scoring.R"  # Same directory
  )

  for (path in possible_paths) {
    if (file.exists(path)) {
      source(path)
      break
    }
  }
}

#' Format Growth Data for Agent Prompt
#'
#' Formats historical growth data and AI Factory segment context for agent analysis.
#' Provides context for GrowthAgent to forecast 3-year AI-driven CAGR scenarios.
#'
#' @param growth_data List from extract_revenue_growth() with fields:
#'   historical_cagr, recent_growth, trend
#' @param company_info List with fields:
#'   company_name, primary_segment, ai_exposure_level
#' @param segment_cagr Numeric AI Factory segment growth estimate (%)
#' @return Character string formatted for agent consumption
#' @export
#' @examples
#' growth_data <- list(
#'   historical_cagr = 18.5,
#'   recent_growth = 22.0,
#'   trend = "Accelerating"
#' )
#' company_info <- list(
#'   company_name = "NVIDIA",
#'   primary_segment = "Compute Hardware",
#'   ai_exposure_level = "High"
#' )
#' format_growth_data_for_agent(growth_data, company_info, segment_cagr = 35)
format_growth_data_for_agent <- function(growth_data, company_info, segment_cagr = NULL) {
  # Handle error case from extract_revenue_growth
  if ("error" %in% names(growth_data)) {
    return(glue::glue(
      "Historical growth data unavailable: {growth_data$error}"
    ))
  }

  # Extract growth fields with defaults
  historical_cagr <- growth_data$historical_cagr %||% NA_real_
  recent_growth <- growth_data$recent_growth %||% NA_real_
  trend <- growth_data$trend %||% "Unknown"

  # Extract company fields
  company_name <- company_info$company_name %||% "Unknown"
  segment <- company_info$primary_segment %||% "Unknown"
  exposure <- company_info$ai_exposure_level %||% "Unknown"

  # Handle missing data
  if (is.na(historical_cagr)) {
    return("Historical growth data is incomplete or unavailable")
  }

  # Format historical growth section
  historical_text <- glue::glue(
    "Historical Revenue CAGR: {round(historical_cagr, 1)}%\n",
    "Recent Growth: {ifelse(!is.na(recent_growth), paste0(round(recent_growth, 1), '%'), 'N/A')}\n",
    "Trend: {trend}"
  )

  # Format AI context section
  ai_context <- glue::glue(
    "\nAI Factory Context:\n",
    "Company: {company_name}\n",
    "Segment: {segment}\n",
    "AI Exposure: {exposure}"
  )

  # Add segment growth if provided
  if (!is.null(segment_cagr) && !is.na(segment_cagr)) {
    ai_context <- glue::glue(
      "{ai_context}\n",
      "Segment AI Factory CAGR Estimate: {round(segment_cagr, 1)}%"
    )
  }

  # Combine sections
  glue::glue("{historical_text}{ai_context}")
}


#' Parse Growth Forecast from Agent Response
#'
#' Extracts 3-year growth forecast scenarios from GrowthAgent JSON response.
#' GrowthAgent provides base/bull/bear CAGR scenarios with AI exposure analysis.
#' Handles JSON embedded in markdown code blocks.
#'
#' @param agent_response Character string containing agent's JSON response
#' @return List with fields:
#'   - historical_cagr: Numeric historical CAGR %
#'   - ai_exposure_pct: Numeric (0-100) AI-driven revenue exposure
#'   - base_cagr: Numeric base case 3Y CAGR forecast
#'   - bull_cagr: Numeric bull case 3Y CAGR forecast
#'   - bear_cagr: Numeric bear case 3Y CAGR forecast
#'   - narrative: Character analysis text
#'   - key_risks: Character vector of growth risks
#'   - parse_success: Logical indicating successful parsing
#' @export
parse_growth_forecast <- function(agent_response) {
  # Default error response
  error_result <- list(
    historical_cagr = NA_real_,
    ai_exposure_pct = NA_real_,
    base_cagr = NA_real_,
    bull_cagr = NA_real_,
    bear_cagr = NA_real_,
    narrative = NA_character_,
    key_risks = list(),
    parse_success = FALSE,
    error = "Parsing failed"
  )

  tryCatch(
    {
      # Extract JSON from response
      json_text <- extract_json_from_response(agent_response)

      if (is.null(json_text)) {
        error_result$error <- "No JSON found in response"
        return(error_result)
      }

      # Parse JSON
      parsed <- jsonlite::fromJSON(json_text, simplifyVector = TRUE)

      # Extract fields
      historical_cagr <- as.numeric(parsed$historical_cagr %||% NA)
      ai_exposure_pct <- as.numeric(parsed$ai_exposure_pct %||% NA)
      base_cagr <- as.numeric(parsed$base_cagr %||% NA)
      bull_cagr <- as.numeric(parsed$bull_cagr %||% NA)
      bear_cagr <- as.numeric(parsed$bear_cagr %||% NA)
      narrative <- as.character(parsed$narrative %||% NA)
      key_risks <- parsed$key_risks

      # Ensure key_risks is a vector
      if (is.null(key_risks)) {
        key_risks <- character(0)
      } else if (!is.character(key_risks)) {
        key_risks <- as.character(key_risks)
      }

      result <- list(
        historical_cagr = historical_cagr,
        ai_exposure_pct = ai_exposure_pct,
        base_cagr = base_cagr,
        bull_cagr = bull_cagr,
        bear_cagr = bear_cagr,
        narrative = narrative,
        key_risks = key_risks,
        parse_success = TRUE
      )

      return(result)
    },
    error = function(e) {
      error_result$error <- as.character(e$message)
      warning(glue::glue("Failed to parse growth forecast: {e$message}"))
      return(error_result)
    }
  )
}


#' Validate Growth Forecast Result
#'
#' Validates that growth forecast scenarios are reasonable:
#' - Base CAGR is in reasonable range (-20% to 100%)
#' - Bull > Base > Bear (logical scenario ordering)
#' - AI exposure is 0-100%
#' - Scenario spread is reasonable
#'
#' @param growth_result List from parse_growth_forecast()
#' @return Logical TRUE if valid, FALSE otherwise
#' @export
validate_growth_forecast <- function(growth_result) {
  # Check parse success
  if (!isTRUE(growth_result$parse_success)) {
    return(FALSE)
  }

  # Extract CAGRs
  base <- growth_result$base_cagr
  bull <- growth_result$bull_cagr
  bear <- growth_result$bear_cagr
  ai_exposure <- growth_result$ai_exposure_pct

  # Check all CAGRs are present and numeric
  cagrs <- c(base, bull, bear)

  if (any(is.na(cagrs)) || !all(sapply(cagrs, is.numeric))) {
    warning("Missing or non-numeric CAGR values")
    return(FALSE)
  }

  # Check base CAGR is in reasonable range [-20, 100]
  if (base < -20 || base > 100) {
    warning(glue::glue("Base CAGR {base}% out of reasonable range [-20, 100]"))
    return(FALSE)
  }

  # Check scenario ordering: bull > base > bear
  if (!(bull > base && base > bear)) {
    warning(glue::glue(
      "Invalid scenario ordering: Bull ({bull}%) should > Base ({base}%) should > Bear ({bear}%)"
    ))
    return(FALSE)
  }

  # Check AI exposure is in [0, 100] range
  if (!is.na(ai_exposure) && is.numeric(ai_exposure)) {
    if (ai_exposure < 0 || ai_exposure > 100) {
      warning(glue::glue("AI exposure {ai_exposure}% out of range [0, 100]"))
      return(FALSE)
    }
  }

  # Check scenario spread is reasonable (bull not > 2x base, bear not < -2x base)
  bull_spread <- bull - base
  bear_spread <- base - bear

  if (bull_spread > (2 * abs(base)) && abs(base) > 5) {
    warning(glue::glue(
      "Bull scenario spread {bull_spread}% seems excessive relative to base {base}%"
    ))
    return(FALSE)
  }

  if (bear_spread > (2 * abs(base)) && abs(base) > 5) {
    warning(glue::glue(
      "Bear scenario spread {bear_spread}% seems excessive relative to base {base}%"
    ))
    return(FALSE)
  }

  return(TRUE)
}


#' Calculate Blended CAGR
#'
#' Calculates AI-blended CAGR estimate by weighting historical and segment growth.
#' Formula: (historical × (1 - ai_exposure)) + (segment × ai_exposure)
#' Helper function for agents to build base case forecasts.
#'
#' @param historical_cagr Numeric historical revenue CAGR %
#' @param segment_cagr Numeric AI Factory segment CAGR %
#' @param ai_exposure_pct Numeric (0-100) AI-driven revenue exposure
#' @return Numeric blended CAGR estimate
#' @export
#' @examples
#' calculate_blended_cagr(15, 35, 60)  # Returns 27 (15*0.4 + 35*0.6)
calculate_blended_cagr <- function(historical_cagr, segment_cagr, ai_exposure_pct) {
  # Handle NA inputs
  if (any(is.na(c(historical_cagr, segment_cagr, ai_exposure_pct)))) {
    warning("NA values in blended CAGR calculation")
    return(NA_real_)
  }

  if (!all(sapply(c(historical_cagr, segment_cagr, ai_exposure_pct), is.numeric))) {
    warning("Non-numeric values in blended CAGR calculation")
    return(NA_real_)
  }

  # Validate ai_exposure_pct is in [0, 100]
  if (ai_exposure_pct < 0 || ai_exposure_pct > 100) {
    warning(glue::glue("AI exposure {ai_exposure_pct}% out of range [0, 100]"))
    return(NA_real_)
  }

  # Convert percentage to decimal
  ai_weight <- ai_exposure_pct / 100

  # Calculate blended CAGR
  blended <- (historical_cagr * (1 - ai_weight)) + (segment_cagr * ai_weight)

  return(blended)
}


#' Null-coalescing Operator (if not already defined)
#'
#' Returns the right-hand side if left-hand side is NULL.
#'
#' @param a Left-hand side value
#' @param b Right-hand side value (default if a is NULL)
#' @return a if not NULL, otherwise b
#' @keywords internal
if (!exists("%||%")) {
  `%||%` <- function(a, b) {
    if (is.null(a)) b else a
  }
}