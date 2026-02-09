# Agent Execution Wrappers
# Convenience functions to run agents and parse outputs

#' Run Market Mapping Agent
#'
#' @description
#' Executes the Market Mapping Agent to analyze AI Factory infrastructure spending
#' across value chain segments. Produces market analysis with growth outlooks and
#' representative companies per segment.
#'
#' @param agent Market mapping agent instance from create_market_mapping_agent()
#' @param segments AI Factory segment definitions from get_ai_factory_segments()
#'
#' @return Tibble with one row per segment containing:
#'   - segment_name: Segment name
#'   - growth_outlook: High/Medium/Low growth assessment
#'   - key_drivers: List of 2-3 growth drivers
#'   - representative_companies: List of 5-10 public companies
#'   - estimated_cagr: Estimated 2024-2027 CAGR percentage
#'
#' @details
#' **Purpose:**
#' Stage 2 of pipeline. Provides market-level context and initial company universe
#' that feeds into Company Ingestion Agent.
#'
#' **Process:**
#' 1. Formats segment definitions into prompt
#' 2. Adds market context from get_market_context()
#' 3. Submits to agent for analysis
#' 4. Parses JSON response into structured tibble
#'
#' **Error Handling:**
#' If JSON parsing fails, returns tibble with raw_response column for debugging.
#' Logs warning but doesn't stop pipeline execution.
#'
#' **Assumptions:**
#' - Agent returns well-formed JSON matching expected schema
#' - Market knowledge is current as of LLM training cutoff
#' - CAGR estimates are directional guidance, not precise forecasts
#'
#' @export
run_market_mapping_agent <- function(agent, segments) {
  market_context <- get_market_context()

  prompt <- glue::glue(
    "
Analyze the AI Factory infrastructure market across these segments:

{format_segments_for_prompt(segments)}

Market Context:
{market_context}

Provide your market mapping analysis as structured JSON with the fields specified in your instructions.
  "
  )

  response <- agent$invoke(prompt)

  # Parse JSON response using helper function
  parsed <- parse_agent_json_response(response, "market_mapping")

  # Check if parsing failed
  if (!is.null(parsed$parse_error)) {
    return(tibble::tibble(raw_response = parsed$raw_response))
  }

  # parsed is already a tibble from parse_agent_json_response (simplifyVector = TRUE)
  # Just rename the column to match expected schema
  tryCatch(
    {
      parsed %>%
        dplyr::rename(estimated_cagr = estimated_cagr_2024_2027) %>%
        tibble::as_tibble()
    },
    error = function(e) {
      warning(glue::glue(
        "Failed to process market mapping tibble: {e$message}"
      ))
      tibble::tibble(raw_response = as.character(response))
    }
  )
}

#' Run Company Ingestion Agent
#'
#' @param agent Company ingestion agent instance
#' @param market_mapping Output from market mapping agent
#' @return Tibble with company universe
#' @export
run_company_ingestion_agent <- function(agent, market_mapping) {
  prompt <- glue::glue(
    "
Based on this market mapping analysis:

{format_market_mapping_for_prompt(market_mapping)}

Build the company universe following your instructions.
Focus on publicly traded companies with Medium or High AI Factory exposure.
Target 30-50 companies total.

Provide output as structured JSON array with fields: company_name, ticker, exchange,
market_cap_tier, primary_segment, ai_exposure_level, exposure_rationale.
  "
  )

  response <- agent$invoke(prompt)

  # Parse JSON response using helper function
  parsed <- parse_agent_json_response(response, "company_ingestion")

  # Check if parsing failed
  if (!is.null(parsed$parse_error)) {
    return(tibble::tibble(raw_response = parsed$raw_response))
  }

  # parsed is already a tibble from parse_agent_json_response (simplifyVector = TRUE)
  # Add default value for exchange if missing
  tryCatch(
    {
      parsed %>%
        dplyr::mutate(
          exchange = dplyr::if_else(
            is.na(exchange) | exchange == "",
            "NASDAQ",
            exchange
          )
        ) %>%
        tibble::as_tibble()
    },
    error = function(e) {
      warning(glue::glue(
        "Failed to process company ingestion tibble: {e$message}"
      ))
      tibble::tibble(raw_response = as.character(response))
    }
  )
}

#' Run Moat Agent for Single Company
#'
#' @param agent Moat agent instance
#' @param company_name Company name
#' @param company_info Company information (segment, exposure rationale)
#' @return List with moat scores and narrative
#' @export
run_moat_agent <- function(agent, company_name, company_info) {
  prompt <- glue::glue(
    "
Analyze the competitive moat for:

**Company:** {company_name}
**Segment:** {company_info$primary_segment}
**AI Factory Exposure:** {company_info$exposure_rationale}

Score the 4 moat dimensions (0-5 each):
1. Customer Lock-In
2. Ecosystem Strength
3. Switching Costs
4. Resource Scarcity

Provide your analysis as JSON with fields:
- lock_in_score (0-5)
- ecosystem_score (0-5)
- switching_costs_score (0-5)
- scarcity_score (0-5)
- overall_score (average of 4)
- narrative (3-4 sentences)
- key_risks (list of 2-3 risks)
  "
  )

  response <- agent$invoke(prompt)

  parse_agent_json_response(response, "moat")
}

#' Run Margin Agent for Single Company
#'
#' @param agent Margin agent instance
#' @param company_name Company name
#' @param financials Financial data from tidyquant
#' @return List with margin score and analysis
#' @export
run_margin_agent <- function(agent, company_name, financials) {
  # Extract operating margin from financials
  margin_data <- extract_margin_data(financials)

  prompt <- glue::glue(
    "
Analyze operating margins for:

**Company:** {company_name}

**Financial Data:**
- Current Operating Margin: {margin_data$current_margin}%
- YoY Margin Change: {margin_data$yoy_change_bps} bps
- 3-Year Margin Trend: {margin_data$trend}

Apply the margin scoring scale (0-5) from your instructions.
Consider margin trend adjustments (+/- 0.5).

Provide your analysis as JSON with fields:
- current_margin_pct (number)
- yoy_change_bps (number)
- margin_score (0-5)
- trend_assessment (Expanding/Stable/Compressing)
- narrative (2-3 sentences)
  "
  )

  response <- agent$invoke(prompt)

  parse_agent_json_response(response, "margin")
}

#' Run Growth Agent for Single Company
#'
#' @param agent Growth agent instance
#' @param company_name Company name
#' @param company_info Company information
#' @param financials Financial data from tidyquant
#' @param segment_growth Segment CAGR from market mapping
#' @return List with growth forecast
#' @export
run_growth_agent <- function(
  agent,
  company_name,
  company_info,
  financials,
  segment_growth
) {
  # Extract historical revenue growth
  growth_data <- extract_growth_data(financials)

  prompt <- glue::glue(
    "
Forecast 3-year revenue growth (2024-2027) for:

**Company:** {company_name}
**Segment:** {company_info$primary_segment}
**AI Exposure:** {company_info$ai_exposure_level}

**Historical Performance:**
- 3Y Historical CAGR: {growth_data$historical_cagr}%
- Recent Revenue Trend: {growth_data$trend}

**Segment Context:**
- AI Factory Segment CAGR: {segment_growth}%

Develop base/bull/bear case forecasts following your instructions.

Provide your analysis as JSON with fields:
- historical_cagr (number)
- ai_exposure_pct (estimated, 0-100)
- base_cagr (number, 2024-2027 forecast)
- bull_cagr (number)
- bear_cagr (number)
- narrative (3-4 sentences)
- key_risks (list of 2-3)
  "
  )

  response <- agent$invoke(prompt)

  parse_agent_json_response(response, "growth")
}

#' Run Risk Agent for Single Company
#'
#' @param agent Risk agent instance
#' @param company_name Company name
#' @param company_info Company information
#' @param financials Financial data
#' @return List with risk discount
#' @export
run_risk_agent <- function(agent, company_name, company_info, financials) {
  prompt <- glue::glue(
    "
Assess risk factors for:

**Company:** {company_name}
**Segment:** {company_info$primary_segment}
**Market Cap Tier:** {company_info$market_cap_tier}

Evaluate:
1. Execution Risk (0-20%)
2. Cyclicality Risk (0-15%)
3. Concentration Risk (0-15%)

Consider:
- AI Factory spending is CapEx-driven (cyclical)
- Hyperscaler customer concentration
- Technology execution risks

Provide your analysis as JSON with fields:
- execution_risk_pct (0-20)
- cyclicality_risk_pct (0-15)
- concentration_risk_pct (0-15)
- total_discount (sum, 0-50)
- narrative (3-4 sentences)
- mitigating_factors (list if any)
  "
  )

  response <- agent$invoke(prompt)

  parse_agent_json_response(response, "risk")
}

#' Parse Agent JSON Response
#'
#' @param response Raw agent response
#' @param agent_type Agent type for error messaging
#' @return Parsed list or NULL
parse_agent_json_response <- function(response, agent_type) {
  tryCatch(
    {
      # Try to extract JSON from markdown code blocks if present
      json_text <- response
      if (grepl("```json", response)) {
        json_text <- gsub(".*```json\\s*", "", response)
        json_text <- gsub("```.*", "", json_text)
      }

      jsonlite::fromJSON(json_text, simplifyVector = TRUE)
    },
    error = function(e) {
      warning(glue::glue(
        "Failed to parse {agent_type} agent JSON: {e$message}"
      ))
      list(raw_response = response, parse_error = e$message)
    }
  )
}

#' Format Segments for Prompt
#'
#' @param segments Segment tibble
#' @return Formatted string
format_segments_for_prompt <- function(segments) {
  paste(
    purrr::pmap_chr(segments, function(segment_name, description, ...) {
      glue::glue("**{segment_name}:** {description}")
    }),
    collapse = "\n\n"
  )
}

#' Format Market Mapping for Prompt
#'
#' @param market_mapping Market mapping tibble
#' @return Formatted string
format_market_mapping_for_prompt <- function(market_mapping) {
  paste(
    purrr::pmap_chr(
      market_mapping,
      function(segment_name, growth_outlook, estimated_cagr, ...) {
        glue::glue(
          "**{segment_name}:** {growth_outlook} growth outlook, ~{estimated_cagr}% CAGR"
        )
      }
    ),
    collapse = "\n"
  )
}

#' Extract Margin Data from Financials
#'
#' @param financials Financial data from fetch_company_financials()
#' @return Formatted string with margin metrics for agent consumption
extract_margin_data <- function(financials) {
  # Source margin_scoring module if not already loaded
  if (!exists("format_margin_data_for_agent")) {
    margin_scoring_path <- file.path(
      dirname(sys.frame(1)$ofile),
      "..",
      "scoring",
      "margin_scoring.R"
    )
    if (file.exists(margin_scoring_path)) {
      source(margin_scoring_path)
    }
  }

  # Use existing extract_operating_margin from financial_metrics.R
  if (!exists("extract_operating_margin")) {
    fin_metrics_path <- file.path(
      dirname(sys.frame(1)$ofile),
      "..",
      "data",
      "financial_metrics.R"
    )
    if (file.exists(fin_metrics_path)) {
      source(fin_metrics_path)
    }
  }

  # Extract operating margin
  margin_result <- extract_operating_margin(financials)

  # Format for agent prompt
  format_margin_data_for_agent(margin_result)
}

#' Extract Growth Data from Financials
#'
#' @param financials Financial data from fetch_company_financials()
#' @return List with growth metrics
extract_growth_data <- function(financials) {
  # Source financial_metrics if not already loaded
  if (!exists("extract_revenue_growth")) {
    fin_metrics_path <- file.path(
      dirname(sys.frame(1)$ofile),
      "..",
      "data",
      "financial_metrics.R"
    )
    if (file.exists(fin_metrics_path)) {
      source(fin_metrics_path)
    }
  }

  # Use existing extract_revenue_growth from financial_metrics.R
  extract_revenue_growth(financials)
}
