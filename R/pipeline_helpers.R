# Pipeline Helper Functions
# Convenience functions for targets pipeline orchestration

#' Normalize Segment Names
#'
#' Handles variations in segment naming (e.g., "Compute" vs "Compute Hardware").
#' Maps all variations to canonical segment names.
#'
#' @param segment_name Character string with segment name (any variation)
#'
#' @return Character string with normalized segment name
#'
#' @details
#' **Purpose:**
#' The pipeline uses segment names in multiple places:
#' - MarketMappingAgent output (full names like "Compute Hardware")
#' - CompanyIngestionAgent output (short names like "Compute")
#' - Manual data entry (various formats)
#'
#' This function normalizes all variations to match market_mapping segment_name field.
#'
#' **Segment Mappings:**
#' - Infrastructure → Infrastructure
#' - Compute/Compute Hardware/GPU/Processors → Compute Hardware
#' - Networking/Network → Networking
#' - Power/Cooling/Power & Cooling → Power & Cooling
#' - Software/AI Software/ML Software → Software
#'
#' @examples
#' normalize_segment_name("Compute")  # Returns "Compute Hardware"
#' normalize_segment_name("Power")    # Returns "Power & Cooling"
#'
#' @keywords internal
normalize_segment_name <- function(segment_name) {
  # Handle NULL input
  if (is.null(segment_name)) {
    return(NA_character_)
  }

  # Vectorized: handle NA values element-wise
  if (length(segment_name) == 0) {
    return(character(0))
  }

  # Convert to lowercase for matching (preserves NA)
  segment_lower <- tolower(trimws(segment_name))

  # Map variations to canonical names (vectorized with dplyr::case_when)
  # Canonical names match get_ai_factory_segments()$segment_name
  normalized <- dplyr::case_when(
    # Handle NA first
    is.na(segment_name) ~ NA_character_,

    # Accelerated Computing (formerly "Compute Hardware")
    grepl("compute|gpu|processor|chip|semiconductor|accelerat|asic|tpu|server", segment_lower, ignore.case = TRUE) ~ "Accelerated Computing",

    # Networking & Interconnects
    grepl("network|ethernet|nvlink|infiniband|interconnect", segment_lower, ignore.case = TRUE) ~ "Networking & Interconnects",

    # AI-Optimized Storage
    grepl("storage|file.?system|data.?lake|nvme", segment_lower, ignore.case = TRUE) ~ "AI-Optimized Storage",

    # Power & Cooling Systems
    grepl("power|cooling|thermal|hvac|electrical|liquid.?cool", segment_lower, ignore.case = TRUE) ~ "Power & Cooling Systems",

    # Infrastructure & Facilities
    grepl("infrastructure|facilit|construction|data.?center|real.?estate", segment_lower, ignore.case = TRUE) ~ "Infrastructure & Facilities",

    # AI Software & Platforms
    grepl("software|platform|mlops|orchestrat|cuda|tensorrt", segment_lower, ignore.case = TRUE) ~ "AI Software & Platforms",

    # Default: return original (with trimmed whitespace)
    TRUE ~ trimws(segment_name)
  )

  return(normalized)
}


#' Create All Agents
#'
#' Creates all 8 specialized agents for the AI Factory scoring pipeline.
#' Convenience wrapper for pipeline orchestration that instantiates all agents
#' with a single function call.
#'
#' @param llm LLM instance from create_llm()
#'
#' @return Named list with all 8 agents:
#'   - market_mapping: MarketMappingAgent
#'   - company_ingestion: CompanyIngestionAgent
#'   - moat: MoatAgent
#'   - margin: MarginAgent
#'   - growth: GrowthAgent
#'   - risk: RiskAgent
#'   - ranking: RankingAgent
#'   - report: ReportAgent
#'
#' @details
#' **Purpose:**
#' Simplifies pipeline setup by creating all agents in a single target.
#' Each agent is configured with the same LLM instance for consistency.
#'
#' **Usage in _targets.R:**
#' ```r
#' tar_target(
#'   name = all_agents,
#'   command = create_all_agents(gemini_llm)
#' )
#' ```
#'
#' **Agent Access:**
#' ```r
#' all_agents$moat  # Access MoatAgent
#' all_agents$growth  # Access GrowthAgent
#' ```
#'
#' @examples
#' \dontrun{
#' llm <- create_llm()
#' agents <- create_all_agents(llm)
#' market_results <- run_market_mapping_agent(
#'   agents$market_research, agents$market_synthesis, segments
#' )
#' }
#'
#' @export
create_all_agents <- function(llm) {
  list(
    market_research = create_market_research_agent(llm),
    market_synthesis = create_market_synthesis_agent(),
    company_ingestion = create_company_ingestion_agent(llm),
    moat = create_moat_agent(llm),
    margin = create_margin_agent(llm),
    growth = create_growth_agent(llm),
    risk = create_risk_agent(llm),
    ranking = create_ranking_agent(llm),
    report = create_report_agent(llm)
  )
}


#' Score Single Company
#'
#' Runs all 4 scoring agents (Moat, Margin, Growth, Risk) for a single company.
#' Returns structured scores ready for cross-validation.
#'
#' @param company_row Single row from company_universe_final (tibble)
#' @param all_agents Named list of agents from create_all_agents()
#' @param market_mapping Market mapping output for segment CAGR lookup
#'
#' @return Tibble with one row containing:
#'   - company_name, ticker, segment (from input)
#'   - moat_score: List column with moat scoring results
#'   - margin_score: List column with margin scoring results
#'   - growth_forecast: List column with growth forecast results
#'   - risk_discount: List column with risk assessment results
#'   - scoring_status: "success" or "partial" or "failed"
#'   - scoring_errors: List of any errors encountered
#'   - raw_responses: List containing raw agent outputs for debugging
#'
#' @details
#' **Purpose:**
#' Stage 4 workhorse function. Coordinates all 4 scoring agents for one company,
#' handling errors gracefully to prevent pipeline failure from single company issues.
#'
#' **Error Handling:**
#' - If an agent fails, stores error message in scoring_errors
#' - Sets scoring_status to "partial" if some agents succeed
#' - Sets scoring_status to "failed" if all agents fail
#' - Pipeline continues even with failures (HITL can review)
#'
#' **Agent Sequence:**
#' 1. Moat Agent: Assesses competitive moat (0-5 scale)
#' 2. Margin Agent: Scores operating margin profile (0-5 scale)
#' 3. Growth Agent: Forecasts 3Y CAGR (base/bull/bear cases)
#' 4. Risk Agent: Determines risk discount (0-50%)
#'
#' **Assumptions:**
#' - company_row has financials already attached (from enrich_universe_with_financials)
#' - market_mapping contains segment CAGR estimates
#' - Each agent returns structured output (parsed JSON)
#'
#' @examples
#' \dontrun{
#' company_row <- company_universe_final[1, ]
#' scores <- score_single_company(company_row, all_agents, market_mapping)
#' }
#'
#' @export
score_single_company <- function(company_row, all_agents, market_mapping) {
  company_name <- company_row$company_name
  ticker <- company_row$ticker
  segment <- company_row$segment

  message(glue::glue("Scoring {company_name} ({ticker})..."))

  scoring_errors <- list()
  raw_responses <- list()
  scoring_status <- "success"

  # Extract segment CAGR from market mapping
  # Normalize segment names (handle variations like "Compute" vs "Compute Hardware")
  normalized_segment <- normalize_segment_name(segment)

  segment_cagr <- market_mapping %>%
    dplyr::mutate(normalized_name = normalize_segment_name(segment_name)) %>%
    dplyr::filter(normalized_name == normalized_segment) %>%
    dplyr::pull(estimated_cagr) %>%
    dplyr::first()

  if (is.na(segment_cagr) || length(segment_cagr) == 0) {
    segment_cagr <- 20  # Default fallback
    warning(glue::glue("No segment CAGR found for '{segment}' (normalized: '{normalized_segment}'). Using default 20%. Available segments: {paste(unique(market_mapping$segment_name), collapse = ', ')}"))
  }

  # 1. Run Moat Agent
  moat_result <- tryCatch(
    {
      result <- run_moat_agent(
        agent = all_agents$moat,
        company_name = company_name,
        company_info = company_row
      )
      raw_responses$moat <- list(
        status = "success",
        result = result
      )
      result
    },
    error = function(e) {
      err_msg <- as.character(e$message)
      scoring_errors$moat <- err_msg
      raw_responses$moat <<- list(
        status = "error",
        error = err_msg,
        call = as.character(e$call)
      )
      scoring_status <<- "partial"
      list(overall_score = NA, narrative = "Scoring failed")
    }
  )

  # Rate limiting: wait 2 seconds between agent calls
  Sys.sleep(2)

  # 2. Run Margin Agent (use pre-computed margin data from company_row)
  margin_result <- tryCatch(
    {
      # Build margin data directly from company_row
      margin_data <- list(
        current_margin = company_row$operating_margin_pct,
        yoy_change_bps = company_row$margin_yoy_change_bps,
        trend = company_row$margin_trend
      )

      # Call agent with structured data + AI Factory context
      prompt <- glue::glue(
        "
Analyze operating margins for:

**Company:** {company_name}
**AI Factory Segment:** {company_row$segment}
**AI Factory Exposure:** {company_row$exposure_rationale}

**Financial Data:**
- Current Operating Margin: {margin_data$current_margin}%
- YoY Margin Change: {margin_data$yoy_change_bps} bps
- 3-Year Margin Trend: {margin_data$trend}

Apply the margin scoring scale (0-5) from your instructions.
Consider margin trend adjustments (+/- 0.5).
In your narrative, assess whether margin strength is driven by AI Factory demand (pricing power, supply scarcity, AI mix shift) or unrelated factors.

Provide your analysis as JSON with fields:
- current_margin_pct (number)
- yoy_change_bps (number)
- margin_score (0-5)
- trend_assessment (Expanding/Stable/Compressing)
- narrative (2-3 sentences on margin drivers and AI Factory attribution)
      "
      )

      response <- all_agents$margin$invoke(prompt)
      result <- parse_agent_json_response(response, "margin")

      raw_responses$margin <- list(
        status = "success",
        result = result
      )
      result
    },
    error = function(e) {
      err_msg <- as.character(e$message)
      scoring_errors$margin <- err_msg
      raw_responses$margin <<- list(
        status = "error",
        error = err_msg,
        call = as.character(e$call)
      )
      scoring_status <<- "partial"
      list(margin_score = NA, narrative = "Scoring failed")
    }
  )

  # Rate limiting: wait 2 seconds between agent calls
  Sys.sleep(2)

  # 3. Run Growth Agent
  growth_result <- tryCatch(
    {
      result <- run_growth_agent(
        agent = all_agents$growth,
        company_name = company_name,
        company_info = company_row,
        financials = company_row$financial_data[[1]],
        segment_growth = segment_cagr
      )
      raw_responses$growth <- list(
        status = "success",
        result = result
      )
      result
    },
    error = function(e) {
      err_msg <- as.character(e$message)
      scoring_errors$growth <- err_msg
      raw_responses$growth <<- list(
        status = "error",
        error = err_msg,
        call = as.character(e$call)
      )
      scoring_status <<- "partial"
      list(base_cagr = NA, narrative = "Scoring failed")
    }
  )

  # Rate limiting: wait 2 seconds between agent calls
  Sys.sleep(2)

  # 4. Run Risk Agent
  risk_result <- tryCatch(
    {
      result <- run_risk_agent(
        agent = all_agents$risk,
        company_name = company_name,
        company_info = company_row,
        financials = company_row$financial_data[[1]]
      )
      raw_responses$risk <- list(
        status = "success",
        result = result
      )
      result
    },
    error = function(e) {
      err_msg <- as.character(e$message)
      scoring_errors$risk <- err_msg
      raw_responses$risk <<- list(
        status = "error",
        error = err_msg,
        call = as.character(e$call)
      )
      scoring_status <<- "partial"
      list(total_discount = NA, narrative = "Scoring failed")
    }
  )

  # Check if all agents failed
  if (length(scoring_errors) == 4) {
    scoring_status <- "failed"
  }

  # Return structured results
  tibble::tibble(
    company_name = company_name,
    ticker = ticker,
    segment = segment,
    moat_score = list(moat_result),
    margin_score = list(margin_result),
    growth_forecast = list(growth_result),
    risk_discount = list(risk_result),
    scoring_status = scoring_status,
    scoring_errors = list(scoring_errors),
    raw_responses = list(raw_responses)
  )
}


#' Score All Companies
#'
#' Orchestrates scoring for all companies in the universe using all 4 scoring agents.
#' Parallelization-ready but runs sequentially by default to respect API rate limits.
#'
#' @param company_universe_final Tibble from Stage 3 (filtered universe with financials)
#' @param all_agents Named list of agents from create_all_agents()
#' @param market_mapping Market mapping output from Stage 2
#' @param parallel Logical - run in parallel? (Default FALSE due to API rate limits)
#'
#' @return Tibble with one row per company containing all scoring dimensions:
#'   - company_name, ticker, segment
#'   - moat_score (list column)
#'   - margin_score (list column)
#'   - growth_forecast (list column)
#'   - risk_discount (list column)
#'   - scoring_status, scoring_errors
#'   - raw_responses (list column with agent outputs for debugging)
#'
#' @details
#' **Purpose:**
#' Stage 4 main function. Coordinates scoring for entire company universe, producing
#' raw scores that will be validated in Stage 5 (Cross-Validation).
#'
#' **Process:**
#' 1. Iterates through each company in universe
#' 2. Calls score_single_company() for each
#' 3. Handles errors gracefully (doesn't stop pipeline on single company failure)
#' 4. Logs progress for monitoring long-running jobs
#'
#' **Rate Limiting:**
#' - Default is sequential (parallel = FALSE) to avoid API rate limits
#' - For parallel execution, ensure LLM provider can handle concurrent requests
#' - Consider adding Sys.sleep() between companies if hitting rate limits
#'
#' **Output Structure:**
#' - List columns (moat_score, margin_score, etc.) contain full agent outputs
#' - Allows downstream validation to access narratives and component scores
#' - scoring_status flags companies needing HITL review
#'
#' **Assumptions:**
#' - company_universe_final has financials already attached
#' - API rate limits allow sequential scoring of 30-50 companies
#' - Scoring 1 company takes ~30-60 seconds (4 agents × 10-15s each)
#'
#' @examples
#' \dontrun{
#' all_scores <- score_all_companies(
#'   company_universe_final = universe,
#'   all_agents = agents,
#'   market_mapping = market_map,
#'   parallel = FALSE
#' )
#' }
#'
#' @export
score_all_companies <- function(
  company_universe_final,
  all_agents,
  market_mapping,
  parallel = FALSE
) {
  n_companies <- nrow(company_universe_final)
  message(glue::glue("Starting scoring for {n_companies} companies..."))
  message("This may take 15-30 minutes depending on API response times.")

  if (parallel) {
    # Parallel execution (use with caution - respect API rate limits)
    warning("Parallel scoring enabled. Ensure your LLM provider supports concurrent requests.")

    all_scores <- company_universe_final %>%
      dplyr::group_by(dplyr::row_number()) %>%
      dplyr::group_split() %>%
      purrr::map_dfr(
        ~score_single_company(., all_agents, market_mapping),
        .progress = "Scoring companies"
      )
  } else {
    # Sequential execution (default - safer for API rate limits)
    all_scores <- purrr::map_dfr(
      seq_len(n_companies),
      function(i) {
        message(glue::glue("Progress: {i}/{n_companies}"))
        company_row <- company_universe_final[i, ]
        score_single_company(company_row, all_agents, market_mapping)
      }
    )
  }

  # Summary statistics
  n_success <- sum(all_scores$scoring_status == "success")
  n_partial <- sum(all_scores$scoring_status == "partial")
  n_failed <- sum(all_scores$scoring_status == "failed")

  message(glue::glue("
Scoring complete!
- Success: {n_success}/{n_companies}
- Partial: {n_partial}/{n_companies}
- Failed: {n_failed}/{n_companies}
  "))

  if (n_failed > 0) {
    warning(glue::glue("{n_failed} companies failed scoring. Review scoring_errors column."))
  }

  return(all_scores)
}


#' Validate All Company Scores
#'
#' Orchestrates cross-validation for company scores using LeadAgent.
#' All settings are read from config.yml unless overridden via arguments:
#' - validation_checkpoints: which checkpoints to run (default: pre_ranking)
#' - validation_max_iterations: retry attempts per checkpoint (default: 1)
#' - validation_rescore_on_flag: re-invoke agents with feedback (default: false)
#'
#' @param all_company_scores Tibble from Stage 4 (score_all_companies output)
#' @param lead_agent LeadAgent instance for validation orchestration
#' @param all_agents Named list of agents (needed only when rescore_on_flag = TRUE)
#' @param checkpoints Character vector of checkpoints. NULL = read from config.
#' @param max_iterations Max iterations per checkpoint. NULL = read from config.
#' @param rescore_on_flag Re-score flagged agents with feedback. NULL = read from config.
#'
#' @return Tibble with validated scores plus validation metadata
#'
#' @export
validate_all_company_scores <- function(
  all_company_scores,
  lead_agent,
  all_agents = NULL,
  checkpoints = NULL,
  max_iterations = NULL,
  rescore_on_flag = NULL
) {
  # Read validation settings from config, with safe defaults
  cfg <- tryCatch(config::get(), error = function(e) list())

  if (is.null(checkpoints)) {
    checkpoints <- cfg$validation_checkpoints %||% "pre_ranking"
  }
  if (is.null(max_iterations)) {
    max_iterations <- cfg$validation_max_iterations %||% 1
  }
  if (is.null(rescore_on_flag)) {
    rescore_on_flag <- cfg$validation_rescore_on_flag %||% FALSE
  }

  # rescore requires max_iterations > 1 to be useful
  if (rescore_on_flag && max_iterations < 2) {
    message("Note: rescore_on_flag=TRUE but max_iterations=1. Setting max_iterations=2.")
    max_iterations <- 2
  }

  n_checks <- length(checkpoints)
  message(glue::glue(
    "Validation config: {n_checks} checkpoint(s) [{paste(checkpoints, collapse = ', ')}], ",
    "max {max_iterations} iteration(s), rescore={rescore_on_flag}"
  ))
  # Filter to only successfully scored companies
  scorable <- all_company_scores %>%
    dplyr::filter(scoring_status %in% c("success", "partial"))

  n_companies <- nrow(scorable)
  n_skipped <- nrow(all_company_scores) - n_companies

  if (n_skipped > 0) {
    message(glue::glue("Skipping {n_skipped} companies with failed scoring."))
  }

  message(glue::glue("Starting cross-validation for {n_companies} companies..."))

  # Run validation for each company
  validated <- purrr::map_dfr(
    seq_len(n_companies),
    function(i) {
      company_name <- scorable$company_name[i]
      message(glue::glue("Validating company {i}/{n_companies}: {company_name}"))

      company_scores <- scorable[i, ]

      # Run validation with configured checkpoints
      validation_result <- tryCatch(
        run_full_validation(
          company_scores = company_scores,
          lead_agent = lead_agent,
          max_iterations = max_iterations,
          checkpoints = checkpoints,
          rescore_on_flag = rescore_on_flag,
          all_agents = all_agents
        ),
        error = function(e) {
          warning(glue::glue(
            "Validation failed for {company_name}: {e$message}"
          ))
          list(
            validated_scores = company_scores,
            validation_log = list(),
            fully_validated = FALSE
          )
        }
      )

      # Determine which checkpoints were flagged
      flagged <- character(0)
      if (length(validation_result$validation_log) > 0) {
        # Get unique checkpoint names (strip _iter suffix)
        log_entries <- validation_result$validation_log
        for (entry_name in names(log_entries)) {
          entry <- log_entries[[entry_name]]
          if (!isTRUE(entry$passed)) {
            # Extract checkpoint name without iteration suffix
            checkpoint_base <- sub("_iter\\d+$", "", entry_name)
            flagged <- unique(c(flagged, checkpoint_base))
          }
        }
      }

      # Attach validation metadata to company scores
      company_scores %>%
        dplyr::mutate(
          validation_status = ifelse(
            validation_result$fully_validated,
            "fully_validated",
            "flagged"
          ),
          validation_log = list(validation_result$validation_log),
          flagged_checkpoints = list(flagged)
        )
    }
  )

  # Re-attach failed companies (with NA validation status)
  if (n_skipped > 0) {
    failed_companies <- all_company_scores %>%
      dplyr::filter(!scoring_status %in% c("success", "partial")) %>%
      dplyr::mutate(
        validation_status = "skipped",
        validation_log = list(list()),
        flagged_checkpoints = list(character(0))
      )
    validated <- dplyr::bind_rows(validated, failed_companies)
  }

  # Summary
  n_validated <- sum(validated$validation_status == "fully_validated")
  n_flagged <- sum(validated$validation_status == "flagged")
  n_skip <- sum(validated$validation_status == "skipped")

  message(glue::glue("
Cross-validation complete!
- Fully Validated: {n_validated}/{nrow(validated)}
- Flagged for Review: {n_flagged}/{nrow(validated)}
- Skipped (failed scoring): {n_skip}/{nrow(validated)}
  "))

  if (n_flagged > 0) {
    flagged_names <- validated %>%
      dplyr::filter(validation_status == "flagged") %>%
      dplyr::pull(company_name) %>%
      paste(collapse = ", ")
    warning(glue::glue(
      "{n_flagged} companies have validation flags: {flagged_names}. ",
      "Review flagged_checkpoints column. Consider HITL review before ranking."
    ))
  }

  return(validated)
}
