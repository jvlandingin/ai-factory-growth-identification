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
tar_source("R/pipeline_helpers_v2.R") # LeadAgent orchestration pattern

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
  # STAGE 4 V2: SCORING (LEADAGENT ORCHESTRATION - EXPERIMENTAL)
  # ===========================================================================
  # Purpose: Test LeadAgent orchestration pattern on subset before full rollout
  #
  # Uncomment to activate V2 testing. Recommended workflow:
  # 1. Test on 1-3 companies first (test_company_scores_v2)
  # 2. Compare V1 vs V2 results manually
  # 3. If V2 works well, activate full universe (all_company_scores_v2)
  # 4. Eventually replace V1 target with V2
  #
  # Benefits of V2:
  # - Context propagation: Later agents see earlier agent outputs
  # - Automatic planning: LeadAgent determines execution sequence
  # - Full audit trail: agents_interaction logs complete reasoning
  # - Adaptive orchestration: Execution can vary by company
  # ===========================================================================

  # Test V2 on first 3 companies (uncomment to activate)
  tar_target(
    name = test_company_scores_v2,
    command = {
      test_subset <- company_universe_final %>% dplyr::slice(1:3)
      score_all_companies_v2(
        company_universe_final = test_subset,
        lead_agent = lead_agent,
        market_mapping = market_mapping,
        parallel = FALSE
      )
    }
  ),

  # Full V2 scoring (uncomment after testing above)
  # tar_target(
  #   name = all_company_scores_v2,
  #   command = score_all_companies_v2(
  #     company_universe_final = company_universe_final,
  #     lead_agent = lead_agent,
  #     market_mapping = market_mapping,
  #     parallel = FALSE
  #   )
  # ),

  # ===========================================================================
  # STAGE 6: RANKING
  # ===========================================================================
  # Purpose: Calculate Total AI Factory Growth Score (TAFGS) and rank companies
  #
  # This stage:
  # 1. all_tafgs_scores: Computes TAFGS for each company using formula:
  #    TAFGS = (Moat Score × Margin Score) × Growth CAGR × (1 - Risk Discount)
  #    - Moat Score (0-5): Lock-in, ecosystem, switching costs, scarcity
  #    - Margin Score (0-5): Normalized from operating margin %
  #    - Growth CAGR: Revenue growth rate (%)
  #    - Risk Discount (0-50%): Business model, execution, competitive risks
  # 2. ranked_companies: Sorts by TAFGS (descending) and adds rank
  # 3. tafgs_summary: Creates Top 20 summary table with key metrics
  # 4. anomaly_report: Flags outliers (e.g., very high growth but low moat)
  #
  # NOTE: Currently using mock data; will be replaced with validated_scores_final
  # from Stages 4-5 (Scoring and Cross-Validation) once implemented
  #
  # WHY LLM? (Not in this stage)
  # - Ranking is purely quantitative (no LLM)
  # - LLM was used upstream in Stages 4-5 to generate moat, margin, growth,
  #   and risk scores that feed into TAFGS calculation
  #
  # Output: Ranked list identifying Top 20 AI Factory growth opportunities
  # ===========================================================================

  tar_target(
    name = all_tafgs_scores,
    command = {
      # TODO Phase 4b: Replace with real validated_scores_final
      # Mock data for Phase 4a testing
      tibble::tibble(
        company_name = "Mock Company",
        ticker = "MOCK",
        primary_segment = "Compute Hardware (GPUs/TPUs/ASICs)",
        moat_score = 3.0,
        margin_score = 3.0,
        growth_cagr = 15.0,
        risk_discount = 0.20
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
