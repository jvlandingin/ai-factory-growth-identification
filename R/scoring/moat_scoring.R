# Moat Scoring Module
# Formats moat analysis data for agents and parses moat scores from responses

# Source margin_scoring for helper functions
if (!exists("extract_json_from_response")) {
  moat_helper_path <- file.path(dirname(sys.frame(1)$ofile), "margin_scoring.R")
  if (file.exists(moat_helper_path)) {
    source(moat_helper_path)
  }
}

#' Format Moat Context for Agent Prompt
#'
#' Formats company information to provide context for moat analysis.
#' Includes AI Factory segment, exposure level, and rationale.
#'
#' @param company_info List or tibble row with fields:
#'   company_name, segment, ai_exposure_level, exposure_rationale
#' @return Character string formatted for agent consumption
#' @export
#' @examples
#' company_info <- list(
#'   company_name = "NVIDIA",
#'   segment = "Compute Hardware",
#'   ai_exposure_level = "High",
#'   exposure_rationale = "Dominant GPU provider for AI training"
#' )
#' format_moat_context(company_info)
format_moat_context <- function(company_info) {
  # Extract fields with defaults
  company_name <- company_info$company_name %||% "Unknown"
  segment <- company_info$segment %||% "Unknown"
  exposure <- company_info$ai_exposure_level %||% "Unknown"
  rationale <- company_info$exposure_rationale %||% "Not provided"

  # Build formatted string
  glue::glue(
    "Company: {company_name}\n",
    "AI Factory Segment: {segment}\n",
    "AI Exposure Level: {exposure}\n",
    "Exposure Rationale: {rationale}"
  )
}


#' Parse Moat Score from Agent Response
#'
#' Extracts moat score analysis from MoatAgent JSON response.
#' MoatAgent scores 4 dimensions grounded in Morningstar's 5-Source Moat
#' Taxonomy (Porter 1985, Buffett 1986-2007, Morningstar/Dorsey 2002-present).
#' See resources/economics_references/moat_frameworks_reference.md for full
#' framework documentation.
#' Handles JSON embedded in markdown code blocks.
#'
#' @param agent_response Character string containing agent's JSON response
#' @return List with fields:
#'   - lock_in_score: Numeric (0-5) Customer Lock-In
#'     [Morningstar: Switching Costs] — integration depth and switching friction
#'   - ecosystem_score: Numeric (0-5) Ecosystem Strength
#'     [Morningstar: Network Effects] — value growth with user/developer adoption
#'   - switching_costs_score: Numeric (0-5) Intangible Assets
#'     [Morningstar: Intangible Assets + Dorsey] — patents, brands, regulatory licenses
#'   - scarcity_score: Numeric (0-5) Cost & Scale Advantage
#'     [Morningstar: Cost Advantage + Efficient Scale + Porter] — structural cost
#'     leadership; market only supports 1-2 profitable competitors
#'   - overall_score: Numeric (0-5) average of 4 dimensions (with optional
#'     Buffett durability adjustment of -0.5)
#'   - narrative: Character analysis text (3-4 sentences, AI Factory context)
#'   - key_risks: Character vector of moat sustainability risks
#'   - parse_success: Logical indicating successful parsing
#' @export
parse_moat_score <- function(agent_response) {
  # Default error response
  error_result <- list(
    lock_in_score = NA_real_,
    ecosystem_score = NA_real_,
    switching_costs_score = NA_real_,
    scarcity_score = NA_real_,
    overall_score = NA_real_,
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

      # Extract dimension scores
      lock_in <- as.numeric(parsed$lock_in_score %||% NA)
      ecosystem <- as.numeric(parsed$ecosystem_score %||% NA)
      switching_costs <- as.numeric(parsed$switching_costs_score %||% NA)
      scarcity <- as.numeric(parsed$scarcity_score %||% NA)

      # Extract or calculate overall score
      overall <- as.numeric(parsed$overall_score %||% NA)

      # If overall not provided, calculate from dimensions
      if (is.na(overall) && !any(is.na(c(lock_in, ecosystem, switching_costs, scarcity)))) {
        overall <- mean(c(lock_in, ecosystem, switching_costs, scarcity), na.rm = TRUE)
      }

      # Extract narrative and risks
      narrative <- as.character(parsed$narrative %||% NA)
      key_risks <- parsed$key_risks

      # Ensure key_risks is a vector
      if (is.null(key_risks)) {
        key_risks <- character(0)
      } else if (!is.character(key_risks)) {
        key_risks <- as.character(key_risks)
      }

      result <- list(
        lock_in_score = lock_in,
        ecosystem_score = ecosystem,
        switching_costs_score = switching_costs,
        scarcity_score = scarcity,
        overall_score = overall,
        narrative = narrative,
        key_risks = key_risks,
        parse_success = TRUE
      )

      return(result)
    },
    error = function(e) {
      error_result$error <- as.character(e$message)
      warning(glue::glue("Failed to parse moat score: {e$message}"))
      return(error_result)
    }
  )
}


#' Validate Moat Score Result
#'
#' Validates that moat scores are in valid range (0-5) and that overall score
#' is the average of the 4 dimension scores (within tolerance).
#'
#' @param moat_result List from parse_moat_score()
#' @return Logical TRUE if valid, FALSE otherwise
#' @export
validate_moat_score <- function(moat_result) {
  # Check parse success
  if (!isTRUE(moat_result$parse_success)) {
    return(FALSE)
  }

  # Extract scores
  lock_in <- moat_result$lock_in_score
  ecosystem <- moat_result$ecosystem_score
  switching_costs <- moat_result$switching_costs_score
  scarcity <- moat_result$scarcity_score
  overall <- moat_result$overall_score

  # Check all dimension scores are present and numeric
  dimension_scores <- c(lock_in, ecosystem, switching_costs, scarcity)

  if (any(is.na(dimension_scores)) || !all(sapply(dimension_scores, is.numeric))) {
    warning("Missing or non-numeric dimension scores")
    return(FALSE)
  }

  # Check all scores are in [0, 5] range
  if (any(dimension_scores < 0) || any(dimension_scores > 5)) {
    warning("Dimension scores out of range [0, 5]")
    return(FALSE)
  }

  # Check overall score
  if (is.na(overall) || !is.numeric(overall)) {
    warning("Missing or non-numeric overall score")
    return(FALSE)
  }

  if (overall < 0 || overall > 5) {
    warning(glue::glue("Overall score {overall} out of range [0, 5]"))
    return(FALSE)
  }

  # Check overall is average of dimensions (±0.1 tolerance)
  expected_overall <- mean(dimension_scores)

  # Use small epsilon for floating point comparison tolerance
  tolerance <- 0.1 + 1e-10
  if (abs(overall - expected_overall) > tolerance) {
    warning(glue::glue(
      "Overall score {overall} does not match average of dimensions {round(expected_overall, 2)}"
    ))
    return(FALSE)
  }

  return(TRUE)
}


#' Calculate Moat Score from Dimensions
#'
#' Calculates overall moat score as average of 4 dimension scores.
#' Dimensions are grounded in Morningstar's 5-Source Moat Taxonomy.
#' Helper function for validation and testing.
#'
#' @param lock_in Numeric (0-5) Customer Lock-In [Morningstar: Switching Costs]
#' @param ecosystem Numeric (0-5) Ecosystem Strength [Morningstar: Network Effects]
#' @param switching_costs Numeric (0-5) Intangible Assets [Morningstar: Intangible Assets]
#' @param scarcity Numeric (0-5) Cost & Scale Advantage [Morningstar: Cost Advantage + Efficient Scale]
#' @return Numeric overall moat score (0-5)
#' @export
#' @examples
#' calculate_moat_score(4, 3, 5, 3)  # Returns 3.75
calculate_moat_score <- function(lock_in, ecosystem, switching_costs, scarcity) {
  # Handle NA inputs
  scores <- c(lock_in, ecosystem, switching_costs, scarcity)

  if (any(is.na(scores))) {
    warning("NA values in dimension scores")
    return(NA_real_)
  }

  if (!all(sapply(scores, is.numeric))) {
    warning("Non-numeric dimension scores")
    return(NA_real_)
  }

  # Calculate average
  mean(scores)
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
