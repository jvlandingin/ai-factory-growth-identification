# Agent Execution Wrappers
# Convenience functions to run agents and parse outputs
#
# Scoring agents use a two-pass architecture:
# Pass 1: agent$invoke() with web search for grounded research
# Pass 2: chat_structured() on a clean LLM to extract structured JSON
# This avoids the ellmer streaming bug with web search + structured output.

#' Invoke an agent with a single retry for known ellmer turn errors.
#'
#' @param agent mini007 Agent instance
#' @param prompt Character prompt string
#' @param max_retries Number of retries on known ellmer errors
#' @param retry_pattern Regex to match retryable errors
#' @return Character response from agent$invoke()
#' @noRd
invoke_with_retry <- function(
  agent,
  prompt,
  max_retries = 1,
  retry_pattern = "AssistantTurn|@json"
) {
  last_error <- NULL

  for (attempt in seq_len(max_retries + 1)) {
    response <- tryCatch(
      agent$invoke(prompt),
      error = function(e) {
        last_error <<- e
        NULL
      }
    )

    if (!is.null(response)) {
      return(response)
    }

    if (is.null(last_error) || !grepl(retry_pattern, last_error$message)) {
      break
    }

    message("  Retrying after ellmer turn error (resetting conversation)...")
    if (!is.null(agent$reset_conversation_history) &&
      is.function(agent$reset_conversation_history)) {
      agent$reset_conversation_history()
    }
  }

  if (is.null(last_error)) {
    stop("Agent invocation failed with unknown error.")
  }

  stop(last_error)
}

#' Get cached tickers from financial cache (FMP + AV)
#'
#' @return Character vector of cached tickers (uppercase)
#' @noRd
get_cached_tickers <- function() {
  # Ensure financial cache helpers are available
  if (!exists("cache_list")) {
    cache_path <- file.path(
      dirname(sys.frame(1)$ofile),
      "..",
      "data",
      "financial_cache.R"
    )
    if (file.exists(cache_path)) {
      source(cache_path)
    }
  }

  if (!exists("cache_list")) {
    return(character(0))
  }

  cached <- sort(unique(c(cache_list("fmp"), cache_list("av"))))
  cached <- cached[!is.na(cached) & cached != ""]
  toupper(cached)
}

#' Get cached metadata for a ticker from FMP cache (if available)
#'
#' @param ticker Stock ticker symbol
#' @return Named list with company_name and exchange
#' @noRd
get_cached_company_metadata <- function(ticker) {
  meta <- list(
    company_name = ticker,
    exchange = "NASDAQ"
  )

  # Ensure cache_path helper exists
  if (!exists("cache_path")) {
    cache_path_local <- file.path(
      dirname(sys.frame(1)$ofile),
      "..",
      "data",
      "financial_cache.R"
    )
    if (file.exists(cache_path_local)) {
      source(cache_path_local)
    }
  }

  fmp_path <- if (exists("cache_path")) {
    cache_path(ticker, "fmp")
  } else {
    file.path("data", "financial_cache", paste0("fmp_", ticker, ".rds"))
  }

  if (file.exists(fmp_path)) {
    cached <- tryCatch(readRDS(fmp_path), error = function(e) NULL)
    if (!is.null(cached) && !is.null(cached$profile) && nrow(cached$profile) > 0) {
      profile <- cached$profile[1, , drop = FALSE]
      if (!is.null(profile$companyName) && !is.na(profile$companyName)) {
        meta$company_name <- as.character(profile$companyName)
      }
      if (!is.null(profile$exchange) && !is.na(profile$exchange) && profile$exchange != "") {
        meta$exchange <- as.character(profile$exchange)
      } else if (!is.null(profile$exchangeFullName) &&
        !is.na(profile$exchangeFullName) &&
        profile$exchangeFullName != "") {
        meta$exchange <- as.character(profile$exchangeFullName)
      }
    }
  }

  meta
}

# --- Structured Output Type Specs ---

#' @noRd
moat_type_spec <- function() {
  ellmer::type_object(
    "Moat scoring output",
    lock_in_score = ellmer::type_number(
      "AI Factory Architectural Lock-In score 0-5"
    ),
    ecosystem_score = ellmer::type_number(
      "AI Factory Ecosystem Dominance score 0-5"
    ),
    switching_costs_score = ellmer::type_number(
      "AI Factory IP & Standards Influence score 0-5"
    ),
    scarcity_score = ellmer::type_number(
      "AI Factory Supply Chain Bottleneck Position score 0-5"
    ),
    overall_score = ellmer::type_number(
      "Average of 4 dimensions, with optional -0.5 durability adjustment"
    ),
    narrative = ellmer::type_string(
      "3-4 sentences on moat in AI Factory context"
    ),
    key_risks = ellmer::type_array(
      ellmer::type_string(),
      "2-3 risks to AI Factory moat position"
    )
  )
}

#' @noRd
margin_type_spec <- function() {
  ellmer::type_object(
    "Margin scoring output",
    current_margin_pct = ellmer::type_number(
      "Current operating margin percentage"
    ),
    yoy_change_bps = ellmer::type_number(
      "Year-over-year margin change in basis points"
    ),
    margin_score = ellmer::type_number("Margin score 0-5"),
    trend_assessment = ellmer::type_string(
      "One of: Expanding, Stable, Compressing"
    ),
    narrative = ellmer::type_string(
      "2-3 sentences on margin drivers and AI Factory attribution"
    )
  )
}

#' @noRd
growth_type_spec <- function() {
  ellmer::type_object(
    "Growth forecast output",
    historical_cagr = ellmer::type_number("Historical 3Y revenue CAGR"),
    ai_exposure_pct = ellmer::type_number(
      "Estimated AI exposure percentage 0-100"
    ),
    base_cagr = ellmer::type_number("Base case 3Y CAGR forecast"),
    bull_cagr = ellmer::type_number("Bull case CAGR"),
    bear_cagr = ellmer::type_number("Bear case CAGR"),
    narrative = ellmer::type_string("3-4 sentences on growth outlook"),
    key_risks = ellmer::type_array(ellmer::type_string(), "2-3 growth risks")
  )
}

#' @noRd
risk_type_spec <- function() {
  ellmer::type_object(
    "Risk discount output",
    execution_risk_pct = ellmer::type_number("Execution risk percentage 0-20"),
    cyclicality_risk_pct = ellmer::type_number(
      "Cyclicality risk percentage 0-15"
    ),
    concentration_risk_pct = ellmer::type_number(
      "Concentration risk percentage 0-15"
    ),
    total_discount = ellmer::type_number("Total risk discount percentage 0-50"),
    narrative = ellmer::type_string("3-4 sentences on key risk concerns"),
    mitigating_factors = ellmer::type_array(
      ellmer::type_string(),
      "Risk mitigating factors"
    )
  )
}

#' Extract Structured Data from Agent Response
#'
#' Uses ellmer chat_structured() to reliably extract structured JSON from
#' a raw agent response. Falls back to parse_agent_json_response() on error.
#'
#' @param raw_response Character string from agent$invoke()
#' @param type_spec ellmer type specification
#' @param agent_type Character label for error messages
#' @param scoring_llm ellmer chat object for structured extraction
#' @return Parsed list matching the type spec
#' @noRd
extract_structured <- function(
  raw_response,
  type_spec,
  agent_type,
  scoring_llm
) {
  tryCatch(
    {
      scoring_llm$chat_structured(
        glue::glue(
          "Extract the structured data from the following agent analysis. ",
          "Return ONLY the fields specified in the schema. ",
          "If a value is ambiguous, use your best judgment from the text.\n\n",
          "---\n{raw_response}"
        ),
        type = type_spec
      )
    },
    error = function(e) {
      warning(glue::glue(
        "Structured extraction failed for {agent_type}, falling back to JSON parse: {e$message}"
      ))
      parse_agent_json_response(raw_response, agent_type)
    }
  )
}

#' Run Market Mapping Agent (Two-Pass: Research + Synthesis)
#'
#' @description
#' Executes market mapping via a two-pass architecture to work around an ellmer
#' streaming bug where google_tool_web_search() grounding metadata conflicts with
#' complex structured JSON output.
#'
#' **Pass 1 (Research):** Calls the research agent once per segment (5 calls).
#' Each call uses web search to gather current market data and outputs a plain
#' text research brief covering TAM, growth drivers, and CAGR estimates.
#'
#' **Pass 2 (Synthesis):** Feeds all 5 research briefs into the synthesis agent
#' (1 call). Outputs structured JSON matching the nested schema. Uses a separate
#' LLM instance without web search to avoid the streaming bug.
#'
#' Company identification is NOT performed here — that is handled by the
#' Company Ingestion Agent in Stage 3.
#'
#' @param research_agent Market research agent from create_market_research_agent()
#' @param synthesis_agent Market synthesis agent from create_market_synthesis_agent()
#' @param segments AI Factory segment definitions from get_ai_factory_segments()
#'
#' @return Named list with three elements:
#'   - `result`: Tibble with one row per segment containing:
#'     - segment_name: Segment name
#'     - growth_outlook: High/Medium/Low growth assessment
#'     - market_research: Nested list with search_summary, tam_estimate,
#'       tam_methodology, and sources
#'     - key_drivers: List of objects with driver, evidence, and source fields
#'     - estimated_cagr: Numeric CAGR percentage (2026-2029), extracted from
#'       the nested estimated_cagr_2026_2029.value field
#'     - cagr_derivation: How the CAGR was derived (from estimated_cagr_2026_2029.derivation)
#'     - cagr_sources: Anchor sources for the CAGR estimate
#'   - `research_conversation`: Research agent conversation history (all 5 segment calls)
#'   - `synthesis_conversation`: Synthesis agent conversation history
#'
#' @details
#' **Purpose:**
#' Stage 2 of pipeline. Provides market-level context (TAM, growth drivers, CAGR)
#' that feeds into the Company Ingestion Agent for company identification.
#'
#' **Process:**
#' 1. For each of the 5 segments, calls research agent with web search to produce
#'    a detailed prose brief (TAM, drivers, companies, CAGR)
#' 2. Combines all 5 briefs into a single synthesis prompt
#' 3. Synthesis agent structures findings into nested JSON
#' 4. Parses JSON into structured tibble
#'
#' **Error Handling:**
#' If JSON parsing fails, `result` contains a tibble with raw_response column
#' for debugging. Logs warning but doesn't stop pipeline execution.
#'
#' **Assumptions:**
#' - Research agent has google_tool_web_search() registered
#' - Synthesis agent has its own LLM without web search
#' - CAGR estimates (2026-2029) are directional guidance, not precise forecasts
#'
#' @export
run_market_mapping_agent <- function(
  research_agent,
  synthesis_agent,
  segments
) {
  market_context <- get_market_context()

  # =========================================================================
  # Pass 1: Per-segment research (web search, plain text output)
  # =========================================================================
  research_results <- purrr::map_chr(seq_len(nrow(segments)), function(i) {
    seg <- segments[i, ]
    prompt <- glue::glue(
      "
Research the following AI Factory infrastructure segment:

**{seg$segment_name}**: {seg$description}
Spend category: {seg$spend_category}
Estimated TAM share: {seg$estimated_tam_share * 100}%

Market Context:
{market_context}

Use web search to find current (2025-2026) data. Write a detailed research
brief covering:

1. **Market Size / TAM**: Find current market size estimates and forecasts.
   Cite the source, methodology (bottom-up vs top-down), and year of estimate.

2. **Key Growth Drivers** (2-3): For each driver, provide specific evidence
   (data points, quotes, trends) and the source where you found it.

3. **3-Year CAGR Estimate (2026-2029)**: Provide a percentage estimate anchored
   in analyst reports or market research. Cite the source(s) and explain how
   you derived the estimate.

Do NOT identify specific companies — company identification is handled by a separate agent.

Write in detailed prose. Be thorough and cite your sources. Do NOT output JSON.
      "
    )
    cli::cli_alert_info(
      "Researching segment {i}/{nrow(segments)}: {seg$segment_name}"
    )
    research_agent$invoke(prompt)
  })

  # Name the results by segment
  names(research_results) <- segments$segment_name
  research_conversation <- research_agent$llm_object

  # =========================================================================
  # Pass 2: Synthesis (no web search, structured JSON output)
  # =========================================================================
  combined_research <- paste(
    purrr::imap_chr(research_results, function(text, name) {
      glue::glue("=== {name} ===\n{text}")
    }),
    collapse = "\n\n"
  )

  segment_names_str <- paste(segments$segment_name, collapse = ", ")

  synthesis_prompt <- glue::glue(
    '
Structure the following research findings into a JSON array.

Segment names MUST match exactly: {segment_names_str}

--- BEGIN RESEARCH FINDINGS ---

{combined_research}

--- END RESEARCH FINDINGS ---

Output a JSON array where each element has the following nested structure:

```
[
  {{
    "segment_name": "Exact segment name",
    "growth_outlook": "High" | "Medium" | "Low",
    "market_research": {{
      "search_summary": "2-3 sentence summary of key findings",
      "tam_estimate": "$X billion by YYYY",
      "tam_methodology": "Bottom-up | Top-down | Blended, brief explanation",
      "sources": ["Source 1", "Source 2"]
    }},
    "key_drivers": [
      {{
        "driver": "Driver name",
        "evidence": "Specific data point or trend supporting this driver",
        "source": "Where this evidence comes from"
      }}
    ],
    "estimated_cagr_2026_2029": {{
      "value": 25.0,
      "derivation": "How this CAGR was estimated",
      "anchor_sources": ["Source 1", "Source 2"]
    }}
  }}
]
```

Do NOT include company lists — company identification is handled by a separate agent.

Validation rules:
- CAGR >= 20% implies growth_outlook = "High"
- CAGR 10-20% implies growth_outlook = "Medium"
- CAGR < 10% implies growth_outlook = "Low"
- Sources must be present for market_research, each key_driver, and CAGR
- Flag any segment where research data was insufficient

Output ONLY the JSON array. No commentary before or after.
    '
  )

  cli::cli_alert_info("Synthesizing research into structured JSON...")
  synthesis_response <- synthesis_agent$invoke(synthesis_prompt)
  synthesis_conversation <- synthesis_agent$llm_object

  # =========================================================================
  # Parse synthesis JSON into structured tibble
  # =========================================================================
  result <- tryCatch(
    {
      # Extract JSON from markdown code blocks if present
      json_text <- synthesis_response
      if (grepl("```json", synthesis_response)) {
        json_text <- gsub(".*```json\\s*", "", synthesis_response)
        json_text <- gsub("```.*", "", json_text)
      } else if (grepl("```", synthesis_response)) {
        json_text <- gsub(".*```\\s*", "", synthesis_response)
        json_text <- gsub("```.*", "", json_text)
      }

      segments_list <- jsonlite::fromJSON(json_text, simplifyVector = FALSE)

      tibble::tibble(
        segment_name = purrr::map_chr(segments_list, "segment_name"),
        growth_outlook = purrr::map_chr(segments_list, "growth_outlook"),
        market_research = purrr::map(segments_list, "market_research"),
        key_drivers = purrr::map(segments_list, "key_drivers"),
        estimated_cagr = purrr::map_dbl(
          segments_list,
          ~ as.numeric(.x$estimated_cagr_2026_2029$value)
        ),
        cagr_derivation = purrr::map_chr(
          segments_list,
          ~ .x$estimated_cagr_2026_2029$derivation
        ),
        cagr_sources = purrr::map(
          segments_list,
          ~ .x$estimated_cagr_2026_2029$anchor_sources
        )
      )
    },
    error = function(e) {
      warning(glue::glue(
        "Failed to process market mapping tibble: {e$message}"
      ))
      tibble::tibble(raw_response = as.character(synthesis_response))
    }
  )

  list(
    result = result,
    research_conversation = research_conversation,
    synthesis_conversation = synthesis_conversation
  )
}

#' Run Company Ingestion Agent
#'
#' @description
#' Executes the Company Ingestion Agent to identify eligible public companies
#' from the market mapping output. The agent uses web search to verify company
#' status, tickers, and exposure levels.
#'
#' @param agent Company ingestion agent instance
#' @param market_mapping Market mapping result tibble (from run_market_mapping_agent()$result)
#' @return Tibble with company universe matching downstream schema:
#'   company_id, company_name, ticker, segment, exposure_rationale,
#'   exchange, market_cap_tier, ai_exposure_level, status, added_date
#' @export
run_company_ingestion_agent <- function(agent, market_mapping) {
  cached_tickers <- get_cached_tickers()

  # Build detailed context from market mapping for each segment
  segment_details <- paste(
    purrr::pmap_chr(
      market_mapping,
      function(
        segment_name,
        growth_outlook,
        estimated_cagr,
        market_research,
        key_drivers,
        ...
      ) {
        # Format key drivers
        drivers_text <- if (is.list(key_drivers)) {
          paste(
            purrr::map_chr(key_drivers, function(d) {
              glue::glue("  - {d$driver}: {d$evidence} (Source: {d$source})")
            }),
            collapse = "\n"
          )
        } else {
          "  (No drivers available)"
        }

        # Format TAM
        tam_text <- if (
          is.list(market_research) && !is.null(market_research$tam_estimate)
        ) {
          market_research$tam_estimate
        } else {
          "N/A"
        }

        glue::glue(
          "**{segment_name}**
Growth Outlook: {growth_outlook} | Estimated CAGR (2026-2029): {estimated_cagr}%
TAM: {tam_text}
Key Drivers:
{drivers_text}"
        )
      }
    ),
    collapse = "\n\n"
  )

  cached_ticker_block <- ""
  if (length(cached_tickers) > 0) {
    cached_ticker_block <- glue::glue(
      "\nCached ticker universe (authoritative):\n",
      "Use ONLY these tickers. Do not introduce new tickers.\n",
      "{paste(cached_tickers, collapse = ', ')}\n"
    )
  }

  prompt <- glue::glue(
    "
Based on this AI Factory market mapping analysis, identify publicly traded companies
with meaningful revenue exposure to each segment:

{segment_details}
{cached_ticker_block}

Build the company universe following your instructions.
Focus on publicly traded companies with Medium or High AI Factory exposure.
Target 30-50 companies total across all segments, ensuring coverage of each segment.

For each company, use web search to verify:
- Current stock ticker and exchange
- That the company is still publicly traded
- Their AI Factory revenue exposure

Provide output as structured JSON array with fields: company_name, ticker, exchange,
market_cap_tier, segment, ai_exposure_level, exposure_rationale.
  "
  )

  cli::cli_alert_info(
    "Running Company Ingestion Agent to identify eligible companies..."
  )
  response <- invoke_with_retry(agent, prompt)

  # Parse JSON response using helper function
  parsed <- parse_agent_json_response(response, "company_ingestion")

  # Check if parsing failed
  if (!is.null(parsed$parse_error)) {
    warning("Company ingestion JSON parsing failed. Returning raw response.")
    return(tibble::tibble(raw_response = parsed$raw_response))
  }

  # Structure into downstream-compatible tibble
  tryCatch(
    {
      result <- parsed %>%
        tibble::as_tibble() %>%
        dplyr::mutate(
          company_id = dplyr::row_number(),
          ticker = toupper(ticker),
          exchange = dplyr::if_else(
            is.na(exchange) | exchange == "",
            "NASDAQ",
            exchange
          ),
          status = "active",
          added_date = Sys.Date()
        )

      cli::cli_alert_success(
        "Identified {nrow(result)} companies across {dplyr::n_distinct(result$segment)} segments"
      )

      result
    },
    error = function(e) {
      warning(glue::glue(
        "Failed to process company ingestion tibble: {e$message}"
      ))
      tibble::tibble(raw_response = as.character(response))
    }
  )
}

#' Run Company Ingestion Agent with Cached Output
#'
#' Loads cached company universe if available; otherwise runs ingestion and caches result.
#'
#' @param agent Company ingestion agent instance
#' @param market_mapping Market mapping result tibble
#' @param cache_path Path to cached universe RDS
#' @param use_cache Logical: read from cache if present
#' @return Tibble with company universe
#' @export
run_company_ingestion_agent_cached <- function(
  agent,
  market_mapping,
  cache_path = "data/processed/company_universe_raw.rds",
  use_cache = TRUE
) {
  if (isTRUE(use_cache) && file.exists(cache_path)) {
    message(glue::glue("Loading cached company universe from {cache_path}"))
    return(readRDS(cache_path))
  }

  result <- run_company_ingestion_agent(agent, market_mapping)

  # Validate before caching
  if (!is.data.frame(result)) {
    warning("Company ingestion did not return a data frame; skipping cache write.")
    return(result)
  }
  if ("raw_response" %in% names(result)) {
    warning("Company ingestion returned raw_response; skipping cache write.")
    return(result)
  }

  # Merge in any cached tickers missing from the agent output
  cached_tickers <- get_cached_tickers()
  if (length(cached_tickers) > 0 && "ticker" %in% names(result)) {
    existing_tickers <- unique(toupper(result$ticker))
    missing_tickers <- setdiff(cached_tickers, existing_tickers)

    if (length(missing_tickers) > 0) {
      extras <- purrr::map_dfr(missing_tickers, function(tkr) {
        meta <- get_cached_company_metadata(tkr)
        company_name <- meta$company_name
        exchange <- meta$exchange
        if (is.null(company_name) || is.na(company_name) || company_name == "") {
          company_name <- tkr
        }
        if (is.null(exchange) || is.na(exchange) || exchange == "") {
          exchange <- "NASDAQ"
        }
        tibble::tibble(
          company_id = NA_integer_,
          company_name = company_name,
          ticker = tkr,
          exchange = exchange,
          market_cap_tier = "Unknown",
          segment = "Unknown",
          ai_exposure_level = "Unknown",
          exposure_rationale = "Added from cache; requires segment/exposure classification.",
          status = "active",
          added_date = Sys.Date()
        )
      })

      result <- dplyr::bind_rows(result, extras) %>%
        dplyr::mutate(company_id = dplyr::row_number())
    }
  }

  required_cols <- c("company_name", "ticker", "segment", "ai_exposure_level")
  missing_cols <- setdiff(required_cols, names(result))
  if (length(missing_cols) > 0) {
    warning(glue::glue(
      "Company ingestion missing required columns ({paste(missing_cols, collapse = ', ')}); skipping cache write."
    ))
    return(result)
  }

  dir.create(dirname(cache_path), recursive = TRUE, showWarnings = FALSE)
  saveRDS(result, cache_path)
  message(glue::glue("Cached company universe to {cache_path}"))

  result
}

#' Run Moat Agent for Single Company
#'
#' Invokes MoatAgent with enriched context: company identity, segment exposure,
#' and moat-relevant financial signals extracted from FMP data.
#'
#' Financial signals provided:
#' - Gross margin % + trend: pricing power proxy for intangible assets /
#'   cost advantage dimensions (>50% signals structural pricing power)
#' - R&D % of revenue: intangible asset investment intensity (>15% = active IP moat)
#' - Revenue CAGR (3Y): evidence the moat is generating returns (durability)
#' - Market cap tier: contextualizes scale for Cost & Scale Advantage dimension
#'
#' Patent counts and customer concentration are not available in FMP.
#' LLM training knowledge covers IP portfolios for major public companies.
#'
#' @param agent Moat agent instance (MoatAgent)
#' @param company_name Company name string
#' @param company_info Single company_row from company_universe_final. Must
#'   contain: ticker, segment, exposure_rationale, market_cap_tier,
#'   market_cap_billions, revenue_cagr_3y, revenue_trend, financial_data.
#' @return List with parsed moat scores (from parse_agent_json_response)
#' @export
run_moat_agent <- function(
  agent,
  company_name,
  company_info,
  scoring_llm = NULL
) {
  # Extract moat-relevant financial signals from raw FMP data
  financials <- company_info$financial_data[[1]]
  moat_signals <- if (!is.null(financials)) {
    extract_moat_signals(financials)
  } else {
    list(
      gross_margin_pct = NA_real_,
      gross_margin_trend = "Unknown",
      rd_pct_revenue = NA_real_
    )
  }

  # Format values for prompt — show "N/A" for missing
  fmt_pct <- function(x) {
    if (is.null(x) || is.na(x)) "N/A" else paste0(round(x, 1), "%")
  }
  fmt_val <- function(x) {
    if (is.null(x) || is.na(x)) "Unknown" else as.character(x)
  }

  prompt <- glue::glue(
    "
Analyze the competitive moat for:

**Company:** {company_name} ({fmt_val(company_info$ticker)})
**AI Factory Segment:** {fmt_val(company_info$segment)}
**Market Cap Tier:** {fmt_val(company_info$market_cap_tier)} (~${round(company_info$market_cap_billions, 0)}B)
**AI Factory Exposure:** {fmt_val(company_info$exposure_rationale)}

## Financial Moat Signals (FMP financial statements)

Use these as quantitative evidence to ground your dimension scores:

| Signal | Value | Moat Relevance |
|---|---|---|
| Gross Margin % | {fmt_pct(moat_signals$gross_margin_pct)} | Pricing power — >50% signals intangible asset or cost advantage moat |
| Gross Margin Trend | {fmt_val(moat_signals$gross_margin_trend)} | Expanding = moat strengthening; Compressing = moat erosion |
| R&D % of Revenue | {fmt_pct(moat_signals$rd_pct_revenue)} | Intangible asset investment — >15% indicates active IP moat building |
| Revenue CAGR (3Y) | {fmt_pct(company_info$revenue_cagr_3y)} | Moat evidence — consistent above-market growth supports durability |
| Revenue Trend | {fmt_val(company_info$revenue_trend)} | Accelerating = moat strengthening; Decelerating = potential erosion |

Patent data and customer concentration are not available in structured form.
Use your knowledge of {company_name}'s business and the financial signals above.
  "
  )

  response <- invoke_with_retry(agent, prompt)

  if (!is.null(scoring_llm)) {
    extract_structured(response, moat_type_spec(), "moat", scoring_llm)
  } else {
    parse_agent_json_response(response, "moat")
  }
}

#' Run Margin Agent for Single Company
#'
#' @param agent Margin agent instance
#' @param company_name Company name
#' @param financials Financial data from tidyquant
#' @return List with margin score and analysis
#' @export
run_margin_agent <- function(
  agent,
  company_name,
  financials,
  scoring_llm = NULL
) {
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
  "
  )

  response <- invoke_with_retry(agent, prompt)

  if (!is.null(scoring_llm)) {
    extract_structured(response, margin_type_spec(), "margin", scoring_llm)
  } else {
    parse_agent_json_response(response, "margin")
  }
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
  segment_growth,
  scoring_llm = NULL
) {
  # Extract historical revenue growth
  growth_data <- extract_growth_data(financials)

  prompt <- glue::glue(
    "
Forecast 3-year revenue growth (2026-2029) for:

**Company:** {company_name}
**Segment:** {company_info$segment}

**Historical Performance:**
- 3Y Historical CAGR: {growth_data$historical_cagr}%
- Recent Revenue Trend: {growth_data$trend}

**Segment Context:**
- AI Factory Segment CAGR: {segment_growth}%
  "
  )

  response <- invoke_with_retry(agent, prompt)

  if (!is.null(scoring_llm)) {
    extract_structured(response, growth_type_spec(), "growth", scoring_llm)
  } else {
    parse_agent_json_response(response, "growth")
  }
}

#' Run Risk Agent for Single Company
#'
#' @param agent Risk agent instance
#' @param company_name Company name
#' @param company_info Company information
#' @param financials Financial data
#' @return List with risk discount
#' @export
run_risk_agent <- function(
  agent,
  company_name,
  company_info,
  financials,
  scoring_llm = NULL
) {
  prompt <- glue::glue(
    "
Assess risk factors for:

**Company:** {company_name}
**AI Factory Segment:** {company_info$segment}
**Market Cap Tier:** {company_info$market_cap_tier}
**AI Factory Exposure:** {company_info$exposure_rationale}
  "
  )

  response <- agent$invoke(prompt)

  if (!is.null(scoring_llm)) {
    extract_structured(response, risk_type_spec(), "risk", scoring_llm)
  } else {
    parse_agent_json_response(response, "risk")
  }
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
