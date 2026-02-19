# Load packages required to define the pipeline:
library(targets)
library(tarchetypes) # Load other packages as needed.

# Set target options:
tar_option_set(
  packages = c(
    # Core tidyverse
    "tibble",
    "dplyr",
    "purrr",
    "tidyr",
    "stringr",
    "readr",
    # Financial data
    "tidyquant",
    "httr2",
    "lubridate",
    # Multi-agent & LLM
    "mini007",
    "ellmer",
    # Utilities
    "glue",
    "jsonlite"
  )
)

# Run the R scripts in the R/ folder with your custom functions:
tar_source("R/data/data_sources.R")
tar_source("R/data/fmp_client.R")
tar_source("R/data/company_universe.R")
tar_source("R/data/financial_metrics.R")
tar_source("R/agents/")
tar_source("R/scoring/")
tar_source("R/pipeline_helpers.R")

# Phase 4: AI Factory Growth Equity Pipeline
# 7-Stage pipeline for company identification, scoring, and ranking
list(
  # ===========================================================================
  # STAGE 1: SETUP
  # ===========================================================================
  # Purpose: Initialize the LLM provider and multi-agent system
  #
  # This stage creates:
  # 1. gemini_llm: Google Gemini LLM instance via ellmer::chat_google()
  # 2. all_agents: 8 specialized agents (Market Mapping, Company Ingestion,
  #    Moat Analysis, Margin Analysis, Growth Forecast, Risk Adjustment,
  #    Ranking, Report)
  # 3. lead_agent: Orchestrator that coordinates all specialized agents
  #
  # WHY LLM?
  # - LLMs provide reasoning capabilities for complex financial analysis
  # - Enable natural language understanding of market dynamics and company data
  # - Multi-agent architecture allows specialized expertise in different domains
  #   (e.g., moat analysis requires different reasoning than growth forecasting)
  # ===========================================================================

  tar_target(
    name = gemini_llm,
    command = create_llm()
  ),

  tar_target(
    name = all_agents,
    command = create_all_agents(gemini_llm)
  ),

  tar_target(
    name = lead_agent,
    command = create_lead_agent(gemini_llm, all_agents)
  ),

  # ===========================================================================
  # STAGE 2: MARKET MAPPING
  # ===========================================================================
  # Purpose: Decompose the AI Factory ecosystem into investable segments
  #
  # This stage:
  # 1. ai_factory_segments: Defines the 6 core AI Factory segments
  #    (Compute Hardware, AI Chips, Data Center Infrastructure, Networking,
  #    Energy/Cooling, Software/Platforms)
  # 2. market_mapping: Uses Market Mapping Agent to analyze each segment's
  #    market structure, key players, growth drivers, and competitive dynamics
  #
  # WHY LLM?
  # - Market structure analysis requires understanding complex relationships
  #   between technology trends, supply chains, and competitive moats
  # - LLM can synthesize information about emerging segments (e.g., liquid cooling,
  #   optical interconnects) that traditional rules-based systems cannot handle
  # - Enables qualitative assessment of which segments have strongest tailwinds
  #   from AI/hyperscale buildout
  #
  # Output: Structured market analysis that guides company identification
  # ===========================================================================

  tar_target(
    name = ai_factory_segments,
    command = get_ai_factory_segments()
  ),

  tar_target(
    name = market_mapping,
    command = run_market_mapping_agent(
      agent = all_agents$market_mapping,
      segments = ai_factory_segments
    )
  ),

  # ===========================================================================
  # STAGE 3: COMPANY UNIVERSE
  # ===========================================================================
  # Purpose: Identify public companies and enrich with financial fundamentals
  #
  # This stage:
  # 1. company_universe_raw: Uses Company Ingestion Agent to identify public
  #    companies in each AI Factory segment based on market mapping analysis
  # 2. company_universe_enriched: Fetches 3 years of financial data from FMP API
  #    (income statement, balance sheet, cash flow, key metrics)
  # 3. company_universe_final: Filters to companies with complete data and
  #    min $500M market cap (ensures investability and data quality)
  #
  # WHY LLM? (company_universe_raw only)
  # - Company Ingestion Agent uses LLM to interpret market mapping results and
  #   identify which public companies are genuinely positioned in AI Factory segments
  # - LLM can distinguish between companies with tangential AI exposure vs.
  #   those with core AI Factory revenue streams
  # - Handles edge cases (e.g., conglomerates with mixed businesses, recent pivots)
  #   that would be difficult to capture with keyword/SIC code matching
  #
  # Note: Financial enrichment is purely data-driven (no LLM) via FMP API
  #
  # Output: Filtered company universe ready for scoring (typically 50-150 companies)
  # ===========================================================================

  tar_target(
    name = company_universe_raw,
    command = {
      agent_output <- run_company_ingestion_agent(
        agent = all_agents$company_ingestion,
        market_mapping = market_mapping
      )
      build_company_universe(agent_output)
    }
  ),

  tar_target(
    name = company_universe_enriched,
    command = enrich_universe_with_financials(
      universe = company_universe_raw,
      years = 3,
      parallel = FALSE
    )
  ),

  tar_target(
    name = company_universe_final,
    command = filter_universe_by_quality(
      enriched_universe = company_universe_enriched,
      require_complete_data = TRUE,
      min_market_cap_billions = 0.5
    )
  ),

  # ===========================================================================
  # STAGE 4: SCORING
  # ===========================================================================
  # Purpose: Run 4 specialized agents to score each company on key dimensions
  #
  # This stage:
  # 1. all_company_scores: Runs 4 scoring agents for each company in universe
  #    - Moat Agent: Assesses competitive advantages (0-5 scale)
  #      * Customer lock-in, ecosystem strength, switching costs, resource scarcity
  #    - Margin Agent: Scores operating margin profile (0-5 scale)
  #      * Current margin level + trend analysis (expanding/stable/compressing)
  #    - Growth Agent: Forecasts 3-year revenue CAGR (%)
  #      * Blends historical growth with AI Factory segment growth
  #      * Produces base/bull/bear scenarios
  #    - Risk Agent: Determines risk discount (0-50%)
  #      * Execution risk, cyclicality risk, concentration risk
  #
  # WHY LLM? (All 4 agents)
  # - Moat Agent: Requires qualitative assessment of competitive dynamics,
  #   ecosystem effects, and switching costs that vary by business model
  # - Margin Agent: Interprets margin trends in context (e.g., temporary
  #   compression for growth investment vs. structural pressure)
  # - Growth Agent: Synthesizes multiple inputs (historical performance,
  #   segment dynamics, company positioning, product cycles) into coherent forecast
  # - Risk Agent: Evaluates nuanced risk factors (execution track record,
  #   customer concentration risk, technology disruption threats) that require
  #   judgment beyond simple rules
  #
  # Process:
  # - Sequential scoring (not parallel) to respect API rate limits
  # - Each company takes ~30-60 seconds (4 agents × 10-15s each)
  # - For 50 companies: ~25-50 minutes total
  # - Errors handled gracefully (scoring_status tracks success/partial/failed)
  #
  # Output: all_company_scores tibble with list columns containing full agent
  # outputs (scores + narratives) ready for Stage 5 cross-validation
  # ===========================================================================

  # V1: Sequential agent calls (current implementation)
  tar_target(
    name = all_company_scores,
    command = score_all_companies(
      company_universe_final = company_universe_final,
      all_agents = all_agents,
      market_mapping = market_mapping,
      parallel = FALSE # Sequential to respect API rate limits
    )
  ),

  # ===========================================================================
  # STAGE 5: CROSS-VALIDATION
  # ===========================================================================
  # Purpose: Validate logical consistency across scoring dimensions via LeadAgent
  #
  # This stage:
  # 1. validated_scores: Runs 4 validation checkpoints for each company
  #    - post_moat: Do moat advantages support growth assumptions?
  #    - post_margin: Does margin align with pricing power claims?
  #    - post_growth: Are growth risks captured in risk adjustments?
  #    - pre_ranking: Any logical inconsistencies across all 4 dimensions?
  #
  # WHY LLM?
  # - LeadAgent evaluates cross-dimensional consistency using reasoning
  # - Can identify subtle inconsistencies that rule-based validation would miss
  # - Provides actionable feedback for score refinement
  #
  # Output: Validated scores with flags for HITL review
  # ===========================================================================

  tar_target(
    name = validated_scores,
    command = validate_all_company_scores(
      all_company_scores = all_company_scores,
      lead_agent = lead_agent,
      all_agents = all_agents
      # checkpoints, max_iterations, rescore_on_flag read from config.yml
    )
  ),

  # ===========================================================================
  # STAGE 6: RANKING
  # ===========================================================================
  # Purpose: Calculate Total AI Factory Growth Score (TAFGS) and rank companies
  #
  # This stage:
  # 1. all_tafgs_scores: Extracts numeric scores from validated agent outputs
  #    and computes TAFGS = (Moat × Margin) × Growth × (1 - Risk)
  # 2. ranked_companies: Sorts by TAFGS (descending) and adds rank + tier
  # 3. tafgs_summary: Creates Top 20 summary table with key metrics
  # 4. anomaly_report: Flags outliers (e.g., very high growth but low moat)
  #
  # WHY LLM? (Not in this stage)
  # - Ranking is purely quantitative (no LLM)
  # - LLM was used upstream in Stages 4-5 to generate the component scores
  #
  # Output: Ranked list identifying Top 20 AI Factory growth opportunities
  # ===========================================================================

  tar_target(
    name = all_tafgs_scores,
    command = {
      # Extract numeric scores from validated agent outputs (list columns)
      # and build flat tibble for TAFGS calculation
      validated_scores %>%
        dplyr::filter(scoring_status %in% c("success", "partial")) %>%
        dplyr::rowwise() %>%
        dplyr::mutate(
          # Extract individual score components from list columns
          moat_val = {
            ms <- moat_score
            if (is.list(ms) && !is.null(ms$overall_score)) {
              as.numeric(ms$overall_score)
            } else {
              NA_real_
            }
          },
          margin_val = {
            ms <- margin_score
            if (is.list(ms) && !is.null(ms$margin_score)) {
              as.numeric(ms$margin_score)
            } else {
              NA_real_
            }
          },
          growth_val = {
            gf <- growth_forecast
            if (is.list(gf) && !is.null(gf$base_cagr)) {
              as.numeric(gf$base_cagr)
            } else {
              NA_real_
            }
          },
          risk_val = {
            rd <- risk_discount
            if (is.list(rd) && !is.null(rd$total_discount)) {
              val <- as.numeric(rd$total_discount)
              # Convert from percentage to decimal if needed
              if (!is.na(val) && val > 1) val / 100 else val
            } else {
              NA_real_
            }
          }
        ) %>%
        dplyr::ungroup() %>%
        # Build flat score tibble for ranking functions
        dplyr::transmute(
          company_name = company_name,
          ticker = ticker,
          primary_segment = primary_segment,
          moat_score = moat_val,
          margin_score = margin_val,
          growth_cagr = growth_val,
          risk_discount = risk_val,
          validation_status = validation_status
        ) %>%
        # Drop companies with missing scores
        dplyr::filter(
          !is.na(moat_score),
          !is.na(margin_score),
          !is.na(growth_cagr),
          !is.na(risk_discount)
        )
    }
  ),

  tar_target(
    name = ranked_companies,
    command = rank_companies_by_tafgs(all_tafgs_scores)
  ),

  tar_target(
    name = tafgs_summary,
    command = create_tafgs_summary_table(ranked_companies)
  ),

  tar_target(
    name = anomaly_report,
    command = identify_tafgs_anomalies(ranked_companies)
  ),

  # ===========================================================================
  # STAGE 7: REPORTING
  # ===========================================================================
  # Purpose: Consolidate all pipeline outputs into a final deliverable
  #
  # This stage:
  # - Packages Top 20 ranking, anomaly analysis, market mapping, and universe
  #   summary into a single R list object
  # - Adds metadata (report date, generation timestamp)
  # - Output can be rendered into Quarto reports, exported to Excel, or
  #   consumed by downstream applications
  #
  # WHY LLM? (Not in this stage)
  # - Report consolidation is purely structural (no LLM)
  # - Optional: Could add LLM-powered Report Agent (Stage 7b) to generate
  #   natural language investment thesis and risk commentary for Top 20
  #
  # Output: final_report object containing all pipeline results
  # ===========================================================================

  tar_target(
    name = final_report,
    command = {
      list(
        top_20 = tafgs_summary,
        anomalies = anomaly_report,
        market_mapping = market_mapping,
        universe_summary = create_universe_summary(company_universe_final),
        report_date = Sys.Date(),
        generated_at = Sys.time()
      )
    }
  )
)
