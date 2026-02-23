# Pipeline Helper Functions
# Convenience functions for targets pipeline orchestration

#' Normalize Segment Names
#'
#' Maps segment name variations to the 5 canonical segment names aligned with
#' the Stargate reference data and project goal.
#'
#' @param segment_name Character string or vector with segment name(s)
#' @return Character string/vector with normalized segment name(s)
#'
#' @details
#' **Canonical Segments (from Stargate reference):**
#' - "Compute / Servers" ← compute, gpu, processor, chip, server, accelerat, asic, tpu
#' - "Networking" ← network, ethernet, nvlink, infiniband, interconnect, optical
#' - "Power Infrastructure" ← power, ups, generator, turbine, switchgear, pdu, electrical
#' - "Cooling Systems" ← cooling, thermal, hvac, chiller, crah, liquid.cool, immersion
#' - "Engineering & Construction" ← construction, engineering, facilit, infrastructure, data.center
#'
#' @examples
#' normalize_segment_name("Compute")           # "Compute / Servers"
#' normalize_segment_name("Power & Cooling")   # "Power Infrastructure"
#' normalize_segment_name("Networking & Interconnects")  # "Networking"
#'
#' @keywords internal
normalize_segment_name <- function(segment_name) {
  # Handle NULL input
  if (is.null(segment_name)) {
    return(NA_character_)
  }

  # Vectorized: handle empty input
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

    # Compute / Servers
    grepl(
      "compute|gpu|processor|chip|semiconductor|accelerat|asic|tpu|server",
      segment_lower,
      ignore.case = TRUE
    ) ~ "Compute / Servers",

    # Networking (match before "infrastructure" to avoid false positives)
    grepl(
      "network|ethernet|nvlink|infiniband|interconnect|optical",
      segment_lower,
      ignore.case = TRUE
    ) ~ "Networking",

    # Cooling Systems (match before "power" to separate power & cooling)
    grepl(
      "cool|thermal|hvac|chiller|crah|immersion",
      segment_lower,
      ignore.case = TRUE
    ) ~ "Cooling Systems",

    # Power Infrastructure
    grepl(
      "power|ups|generator|turbine|switchgear|pdu|busway|electrical|transformer",
      segment_lower,
      ignore.case = TRUE
    ) ~ "Power Infrastructure",

    # Engineering & Construction
    grepl(
      "construction|engineering|facilit|infrastructure|data.?center|real.?estate|commissioning",
      segment_lower,
      ignore.case = TRUE
    ) ~ "Engineering & Construction",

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
    segment_cagr <- 20 # Default fallback
    warning(glue::glue(
      "No segment CAGR found for '{segment}' (normalized: '{normalized_segment}'). Using default 20%. Available segments: {paste(unique(market_mapping$segment_name), collapse = ', ')}"
    ))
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
    warning(
      "Parallel scoring enabled. Ensure your LLM provider supports concurrent requests."
    )

    all_scores <- company_universe_final %>%
      dplyr::group_by(dplyr::row_number()) %>%
      dplyr::group_split() %>%
      purrr::map_dfr(
        ~ score_single_company(., all_agents, market_mapping),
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

  message(glue::glue(
    "
Scoring complete!
- Success: {n_success}/{n_companies}
- Partial: {n_partial}/{n_companies}
- Failed: {n_failed}/{n_companies}
  "
  ))

  if (n_failed > 0) {
    warning(glue::glue(
      "{n_failed} companies failed scoring. Review scoring_errors column."
    ))
  }

  return(all_scores)
}


# === Per-Agent Scoring Functions ===
# These allow splitting scoring into separate targets so that a failure in one
# agent (e.g., risk) doesn't force re-running all 4 agents for all companies.

#' Extract Segment CAGR from Market Mapping
#' @noRd
get_segment_cagr <- function(segment, market_mapping) {
  normalized_segment <- normalize_segment_name(segment)
  cagr <- market_mapping %>%
    dplyr::mutate(normalized_name = normalize_segment_name(segment_name)) %>%
    dplyr::filter(normalized_name == normalized_segment) %>%
    dplyr::pull(estimated_cagr) %>%
    dplyr::first()

  if (is.na(cagr) || length(cagr) == 0) {
    warning(glue::glue(
      "No segment CAGR found for '{segment}'. Using default 20%."
    ))
    cagr <- 20
  }
  cagr
}

#' Score All Companies — Moat Dimension Only
#'
#' @param company_universe_final Tibble from Stage 3
#' @param moat_agent Moat agent instance
#' @param market_mapping Market mapping output (unused but kept for consistent interface)
#' @param scoring_llm LLM for structured extraction (from create_scoring_llm())
#' @return Tibble with company_name, ticker, segment, moat_score (list column), moat_status
#' @export
score_all_moat <- function(
  company_universe_final,
  moat_agent,
  market_mapping,
  scoring_llm
) {
  n <- nrow(company_universe_final)
  message(glue::glue("Scoring moat for {n} companies..."))

  # n <- 3 # TEST
  purrr::map_dfr(seq_len(n), function(i) {
    # i <- 1 # TEST
    company_row <- company_universe_final[i, ]
    company_name <- company_row$company_name
    message(glue::glue("  Moat [{i}/{n}]: {company_name}"))

    result <- tryCatch(
      {
        run_moat_agent(
          agent = moat_agent,
          company_name = company_name,
          company_info = company_row,
          scoring_llm = scoring_llm
        )
      },
      error = function(e) {
        warning(glue::glue(
          "Moat scoring failed for {company_name}: {e$message}"
        ))
        list(
          overall_score = NA,
          narrative = "Scoring failed",
          error = e$message
        )
      }
    )

    Sys.sleep(2)

    tibble::tibble(
      company_name = company_name,
      ticker = company_row$ticker,
      segment = company_row$segment,
      moat_score = list(result),
      moat_status = if (is.na(result$overall_score %||% NA)) {
        "failed"
      } else {
        "success"
      }
    )
  })
}

#' Score All Companies — Margin Dimension Only
#'
#' @param company_universe_final Tibble from Stage 3
#' @param margin_agent Margin agent instance
#' @param market_mapping Market mapping output (unused)
#' @param scoring_llm LLM for structured extraction
#' @return Tibble with company_name, ticker, segment, margin_score (list column), margin_status
#' @export
score_all_margin <- function(
  company_universe_final,
  margin_agent,
  market_mapping,
  scoring_llm
) {
  n <- nrow(company_universe_final)
  message(glue::glue("Scoring margin for {n} companies..."))

  purrr::map_dfr(seq_len(n), function(i) {
    company_row <- company_universe_final[i, ]
    company_name <- company_row$company_name
    message(glue::glue("  Margin [{i}/{n}]: {company_name}"))

    result <- tryCatch(
      {
        # Build margin prompt inline (richer than run_margin_agent)
        margin_data <- list(
          current_margin = company_row$operating_margin_pct,
          yoy_change_bps = company_row$margin_yoy_change_bps,
          trend = company_row$margin_trend
        )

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

        response <- margin_agent$invoke(prompt)
        extract_structured(response, margin_type_spec(), "margin", scoring_llm)
      },
      error = function(e) {
        warning(glue::glue(
          "Margin scoring failed for {company_name}: {e$message}"
        ))
        list(margin_score = NA, narrative = "Scoring failed", error = e$message)
      }
    )

    Sys.sleep(2)

    tibble::tibble(
      company_name = company_name,
      ticker = company_row$ticker,
      segment = company_row$segment,
      margin_score = list(result),
      margin_status = if (is.na(result$margin_score %||% NA)) {
        "failed"
      } else {
        "success"
      }
    )
  })
}

#' Score All Companies — Growth Dimension Only
#'
#' @param company_universe_final Tibble from Stage 3
#' @param growth_agent Growth agent instance
#' @param market_mapping Market mapping output (for segment CAGR lookup)
#' @param scoring_llm LLM for structured extraction
#' @return Tibble with company_name, ticker, segment, growth_forecast (list column), growth_status
#' @export
score_all_growth <- function(
  company_universe_final,
  growth_agent,
  market_mapping,
  scoring_llm
) {
  n <- nrow(company_universe_final)
  message(glue::glue("Scoring growth for {n} companies..."))

  purrr::map_dfr(seq_len(n), function(i) {
    company_row <- company_universe_final[i, ]
    company_name <- company_row$company_name
    message(glue::glue("  Growth [{i}/{n}]: {company_name}"))

    segment_cagr <- get_segment_cagr(company_row$segment, market_mapping)

    result <- tryCatch(
      {
        run_growth_agent(
          agent = growth_agent,
          company_name = company_name,
          company_info = company_row,
          financials = company_row$financial_data[[1]],
          segment_growth = segment_cagr,
          scoring_llm = scoring_llm
        )
      },
      error = function(e) {
        warning(glue::glue(
          "Growth scoring failed for {company_name}: {e$message}"
        ))
        list(base_cagr = NA, narrative = "Scoring failed", error = e$message)
      }
    )

    Sys.sleep(2)

    tibble::tibble(
      company_name = company_name,
      ticker = company_row$ticker,
      segment = company_row$segment,
      growth_forecast = list(result),
      growth_status = if (is.na(result$base_cagr %||% NA)) {
        "failed"
      } else {
        "success"
      }
    )
  })
}

#' Score All Companies — Risk Dimension Only
#'
#' @param company_universe_final Tibble from Stage 3
#' @param risk_agent Risk agent instance
#' @param market_mapping Market mapping output (unused)
#' @param scoring_llm LLM for structured extraction
#' @return Tibble with company_name, ticker, segment, risk_discount (list column), risk_status
#' @export
score_all_risk <- function(
  company_universe_final,
  risk_agent,
  market_mapping,
  scoring_llm
) {
  n <- nrow(company_universe_final)
  message(glue::glue("Scoring risk for {n} companies..."))

  purrr::map_dfr(seq_len(n), function(i) {
    company_row <- company_universe_final[i, ]
    company_name <- company_row$company_name
    message(glue::glue("  Risk [{i}/{n}]: {company_name}"))

    result <- tryCatch(
      {
        run_risk_agent(
          agent = risk_agent,
          company_name = company_name,
          company_info = company_row,
          financials = company_row$financial_data[[1]],
          scoring_llm = scoring_llm
        )
      },
      error = function(e) {
        warning(glue::glue(
          "Risk scoring failed for {company_name}: {e$message}"
        ))
        list(
          total_discount = NA,
          narrative = "Scoring failed",
          error = e$message
        )
      }
    )

    Sys.sleep(2)

    tibble::tibble(
      company_name = company_name,
      ticker = company_row$ticker,
      segment = company_row$segment,
      risk_discount = list(result),
      risk_status = if (is.na(result$total_discount %||% NA)) {
        "failed"
      } else {
        "success"
      }
    )
  })
}

#' Merge All Scoring Dimensions
#'
#' Joins the 4 per-agent scoring tibbles into the combined format matching
#' the original all_company_scores output.
#'
#' @param moat_scores Tibble from score_all_moat()
#' @param margin_scores Tibble from score_all_margin()
#' @param growth_scores Tibble from score_all_growth()
#' @param risk_scores Tibble from score_all_risk()
#' @return Tibble matching original all_company_scores format
#' @export
merge_all_scores <- function(
  moat_scores,
  margin_scores,
  growth_scores,
  risk_scores
) {
  join_keys <- c("company_name", "ticker", "segment")

  merged <- moat_scores %>%
    dplyr::select(company_name, ticker, segment, moat_score, moat_status) %>%
    dplyr::left_join(
      margin_scores,
      by = join_keys
    ) %>%
    dplyr::left_join(
      growth_scores,
      by = join_keys
    ) %>%
    dplyr::left_join(
      risk_scores,
      by = join_keys
    )

  # Compute scoring_status from per-dimension statuses
  merged <- merged %>%
    dplyr::rowwise() %>%
    dplyr::mutate(
      scoring_status = {
        statuses <- c(moat_status, margin_status, growth_status, risk_status)
        n_failed <- sum(statuses == "failed")
        if (n_failed == 0) {
          "success"
        } else if (n_failed == 4) {
          "failed"
        } else {
          "partial"
        }
      },
      scoring_errors = list({
        errs <- list()
        if (moat_status == "failed") {
          errs$moat <- "Moat scoring failed"
        }
        if (margin_status == "failed") {
          errs$margin <- "Margin scoring failed"
        }
        if (growth_status == "failed") {
          errs$growth <- "Growth scoring failed"
        }
        if (risk_status == "failed") {
          errs$risk <- "Risk scoring failed"
        }
        errs
      })
    ) %>%
    dplyr::ungroup() %>%
    dplyr::select(
      company_name,
      ticker,
      segment,
      moat_score,
      margin_score,
      growth_forecast,
      risk_discount,
      scoring_status,
      scoring_errors
    )

  # Summary
  n <- nrow(merged)
  n_success <- sum(merged$scoring_status == "success")
  n_partial <- sum(merged$scoring_status == "partial")
  n_failed <- sum(merged$scoring_status == "failed")

  message(glue::glue(
    "
Scoring complete!
- Success: {n_success}/{n}
- Partial: {n_partial}/{n}
- Failed: {n_failed}/{n}
  "
  ))

  merged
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
  critic_agent,
  all_agents = NULL,
  checkpoints = NULL,
  max_iterations = NULL,
  rescore_on_flag = NULL,
  scoring_llm = NULL,
  company_universe_final = NULL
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
    message(
      "Note: rescore_on_flag=TRUE but max_iterations=1. Setting max_iterations=2."
    )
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

  message(glue::glue(
    "Starting cross-validation for {n_companies} companies..."
  ))

  # Run validation for each company
  validated <- purrr::map_dfr(
    seq_len(n_companies),
    function(i) {
      company_name <- scorable$company_name[i]
      message(glue::glue(
        "Validating company {i}/{n_companies}: {company_name}"
      ))

      company_scores <- scorable[i, ]

      # Look up FMP financial data for this company (used to anchor rescore prompts)
      company_financials <- NULL
      if (!is.null(company_universe_final)) {
        idx <- which(company_universe_final$company_name == company_name)
        if (length(idx) > 0) company_financials <- company_universe_final[idx[1], ]
      }

      # Reset critic conversation to avoid ellmer turn validation errors
      # from accumulated web search grounding metadata across companies
      critic_agent$reset_conversation_history()

      # Run validation with configured checkpoints
      validation_result <- tryCatch(
        run_full_validation(
          company_scores = company_scores,
          lead_agent = lead_agent,
          critic_agent = critic_agent,
          max_iterations = max_iterations,
          checkpoints = checkpoints,
          rescore_on_flag = rescore_on_flag,
          all_agents = all_agents,
          scoring_llm = scoring_llm,
          company_financials = company_financials
        ),
        error = function(e) {
          warning(glue::glue(
            "Validation failed for {company_name}: {e$message}"
          ))
          list(
            validated_scores = company_scores,
            validation_log = list(),
            fully_validated = FALSE,
            validation_status = "flagged"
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

      # Use validated (possibly rescored) scores, not the original
      validated <- validation_result$validated_scores

      # Attach validation metadata to company scores
      validated %>%
        dplyr::mutate(
          validation_status = validation_result$validation_status,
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
  n_rescored <- sum(validated$validation_status == "validated_after_rescore")
  n_flagged <- sum(validated$validation_status == "flagged")
  n_skip <- sum(validated$validation_status == "skipped")

  message(glue::glue(
    "
Cross-validation complete!
- Fully Validated: {n_validated}/{nrow(validated)}
- Validated After Rescore: {n_rescored}/{nrow(validated)}
- Still Flagged: {n_flagged}/{nrow(validated)}
- Skipped (failed scoring): {n_skip}/{nrow(validated)}
  "
  ))

  if (n_flagged > 0) {
    flagged_names <- validated %>%
      dplyr::filter(validation_status == "flagged") %>%
      dplyr::pull(company_name) %>%
      paste(collapse = ", ")
    warning(glue::glue(
      "{n_flagged} companies still flagged after max iterations: {flagged_names}. ",
      "Review flagged_checkpoints column. Consider HITL review before ranking."
    ))
  }

  return(validated)
}
