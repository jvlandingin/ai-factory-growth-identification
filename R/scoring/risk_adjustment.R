# Risk Adjustment Module
# Parses risk discount from RiskAgent and validates risk components

# Source margin_scoring for helper functions
if (!exists("extract_json_from_response")) {
  risk_helper_path <- file.path(dirname(sys.frame(1)$ofile), "margin_scoring.R")
  if (file.exists(risk_helper_path)) {
    source(risk_helper_path)
  }
}

#' Parse Risk Discount from Agent Response
#'
#' Extracts risk discount analysis from RiskAgent JSON response.
#' RiskAgent assesses 3 risk dimensions: execution, cyclicality, concentration.
#' Handles JSON embedded in markdown code blocks.
#'
#' @param agent_response Character string containing agent's JSON response
#' @return List with fields:
#'   - execution_risk_pct: Numeric (0-20) execution risk percentage
#'   - cyclicality_risk_pct: Numeric (0-15) cyclicality risk percentage
#'   - concentration_risk_pct: Numeric (0-15) concentration risk percentage
#'   - total_discount: Numeric (0-50) total risk discount percentage
#'   - narrative: Character analysis text
#'   - mitigating_factors: Character vector of risk mitigations
#'   - parse_success: Logical indicating successful parsing
#' @export
parse_risk_discount <- function(agent_response) {
  # Default error response
  error_result <- list(
    execution_risk_pct = NA_real_,
    cyclicality_risk_pct = NA_real_,
    concentration_risk_pct = NA_real_,
    total_discount = NA_real_,
    narrative = NA_character_,
    mitigating_factors = list(),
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

      # Extract risk components
      execution <- as.numeric(parsed$execution_risk_pct %||% NA)
      cyclicality <- as.numeric(parsed$cyclicality_risk_pct %||% NA)
      concentration <- as.numeric(parsed$concentration_risk_pct %||% NA)

      # Extract or calculate total discount
      total <- as.numeric(parsed$total_discount %||% NA)

      # If total not provided, calculate from components
      if (is.na(total) && !any(is.na(c(execution, cyclicality, concentration)))) {
        total <- sum(c(execution, cyclicality, concentration), na.rm = FALSE)
        # Cap at 50%
        total <- min(total, 50)
      }

      # Extract narrative and mitigating factors
      narrative <- as.character(parsed$narrative %||% NA)
      mitigating_factors <- parsed$mitigating_factors

      # Ensure mitigating_factors is a vector
      if (is.null(mitigating_factors)) {
        mitigating_factors <- character(0)
      } else if (!is.character(mitigating_factors)) {
        mitigating_factors <- as.character(mitigating_factors)
      }

      result <- list(
        execution_risk_pct = execution,
        cyclicality_risk_pct = cyclicality,
        concentration_risk_pct = concentration,
        total_discount = total,
        narrative = narrative,
        mitigating_factors = mitigating_factors,
        parse_success = TRUE
      )

      return(result)
    },
    error = function(e) {
      error_result$error <- as.character(e$message)
      warning(glue::glue("Failed to parse risk discount: {e$message}"))
      return(error_result)
    }
  )
}


#' Validate Risk Discount Result
#'
#' Validates that risk discount components are within valid ranges:
#' - Execution risk: 0-20%
#' - Cyclicality risk: 0-15%
#' - Concentration risk: 0-15%
#' - Total discount: 0-50%
#' Also checks that total equals sum of components (±1% tolerance).
#'
#' @param risk_result List from parse_risk_discount()
#' @return Logical TRUE if valid, FALSE otherwise
#' @export
validate_risk_discount <- function(risk_result) {
  # Check parse success
  if (!isTRUE(risk_result$parse_success)) {
    return(FALSE)
  }

  # Extract components
  execution <- risk_result$execution_risk_pct
  cyclicality <- risk_result$cyclicality_risk_pct
  concentration <- risk_result$concentration_risk_pct
  total <- risk_result$total_discount

  # Check all components are present and numeric
  components <- c(execution, cyclicality, concentration, total)

  if (any(is.na(components)) || !all(sapply(components, is.numeric))) {
    warning("Missing or non-numeric risk components")
    return(FALSE)
  }

  # Check execution risk range [0, 20]
  if (execution < 0 || execution > 20) {
    warning(glue::glue("Execution risk {execution}% out of range [0, 20]"))
    return(FALSE)
  }

  # Check cyclicality risk range [0, 15]
  if (cyclicality < 0 || cyclicality > 15) {
    warning(glue::glue("Cyclicality risk {cyclicality}% out of range [0, 15]"))
    return(FALSE)
  }

  # Check concentration risk range [0, 15]
  if (concentration < 0 || concentration > 15) {
    warning(glue::glue("Concentration risk {concentration}% out of range [0, 15]"))
    return(FALSE)
  }

  # Check total discount range [0, 50]
  if (total < 0 || total > 50) {
    warning(glue::glue("Total discount {total}% out of range [0, 50]"))
    return(FALSE)
  }

  # Check total equals sum of components (±1% tolerance)
  expected_total <- execution + cyclicality + concentration

  # If components sum > 50, expected_total should be capped at 50
  expected_total <- min(expected_total, 50)

  if (abs(total - expected_total) > 1) {
    warning(glue::glue(
      "Total discount {total}% does not match sum of components {round(expected_total, 1)}%"
    ))
    return(FALSE)
  }

  return(TRUE)
}


#' Calculate Risk Discount from Components
#'
#' Calculates total risk discount as sum of 3 risk components, capped at 50%.
#' Helper function for validation and testing.
#'
#' @param execution_pct Numeric (0-20) execution risk percentage
#' @param cyclicality_pct Numeric (0-15) cyclicality risk percentage
#' @param concentration_pct Numeric (0-15) concentration risk percentage
#' @return Numeric total risk discount (0-50)
#' @export
#' @examples
#' calculate_risk_discount(15, 10, 8)  # Returns 33
#' calculate_risk_discount(20, 15, 15)  # Returns 50 (capped)
calculate_risk_discount <- function(execution_pct, cyclicality_pct, concentration_pct) {
  # Handle NA inputs
  components <- c(execution_pct, cyclicality_pct, concentration_pct)

  if (any(is.na(components))) {
    warning("NA values in risk components")
    return(NA_real_)
  }

  if (!all(sapply(components, is.numeric))) {
    warning("Non-numeric risk components")
    return(NA_real_)
  }

  # Calculate sum and cap at 50%
  total <- sum(components)
  min(total, 50)
}


#' Format Risk Context for Agent Prompt
#'
#' Formats company information to provide context for risk analysis.
#' Includes market cap tier and segment information.
#'
#' @param company_info List or tibble row with fields:
#'   company_name, primary_segment, ai_exposure_level
#' @param market_cap_tier Character market cap tier (Mega, Large, Mid, Small, Micro)
#' @return Character string formatted for agent consumption
#' @export
#' @examples
#' company_info <- list(
#'   company_name = "AMD",
#'   primary_segment = "Compute Hardware",
#'   ai_exposure_level = "High"
#' )
#' format_risk_context(company_info, "Large")
format_risk_context <- function(company_info, market_cap_tier = "Unknown") {
  # Extract fields with defaults
  company_name <- company_info$company_name %||% "Unknown"
  segment <- company_info$primary_segment %||% "Unknown"
  exposure <- company_info$ai_exposure_level %||% "Unknown"

  # Build formatted string
  glue::glue(
    "Company: {company_name}\n",
    "Market Cap Tier: {market_cap_tier}\n",
    "AI Factory Segment: {segment}\n",
    "AI Exposure Level: {exposure}\n\n",
    "Risk Assessment Focus:\n",
    "- Execution Risk (0-20%): Delivery capability, management quality\n",
    "- Cyclicality Risk (0-15%): Economic sensitivity, demand volatility\n",
    "- Concentration Risk (0-15%): Customer/supplier concentration, geographic exposure"
  )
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
