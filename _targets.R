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
    "magrittr",
    # Financial data
    "tidyquant",
    "httr2",
    "lubridate",
    # Multi-agent & LLM
    "mini007",
    "ellmer",
    # Utilities
    "glue",
    "jsonlite",
    # Reporting
    "quarto"
  )
)

# Run the R scripts in the R/ folder with your custom functions:
tar_source("R/data/data_sources.R")
tar_source("R/data/financial_cache.R")
tar_source("R/data/fmp_client.R")
tar_source("R/data/alpha_vantage.R")
tar_source("R/data/company_universe.R")
tar_source("R/data/financial_metrics.R")
tar_source("R/agents/")
tar_source("R/scoring/")
tar_source("R/reporting/")
tar_source("R/pipeline_helpers.R")

# AI Factory Growth Equity Pipeline
# 7-Stage pipeline for company identification, scoring, and ranking
# See docs/pipeline_reference.md for detailed documentation per target
list(
  # === STAGE 1: SETUP ===
  # Initialize LLM, 10 specialized agents, and LeadAgent orchestrator

  tar_target(
    name = gemini_llm,
    command = create_llm(),
    description = "Initialize Google Gemini LLM instance via ellmer"
  ),

  tar_target(
    name = market_research_agent,
    command = create_market_research_agent(gemini_llm),
    description = "Market Research Agent with web search for per-segment research briefs"
  ),

  tar_target(
    name = market_synthesis_agent,
    command = create_market_synthesis_agent(),
    description = "Market Synthesis Agent (own LLM) for structuring research into JSON"
  ),

  tar_target(
    name = company_ingestion_agent,
    command = create_company_ingestion_agent(gemini_llm),
    description = "Company Ingestion Agent for identifying public companies from market mapping"
  ),

  tar_target(
    name = moat_agent,
    command = create_moat_agent(gemini_llm),
    description = "Moat Analysis Agent scoring competitive advantages (1-5)"
  ),

  tar_target(
    name = margin_agent,
    command = create_margin_agent(gemini_llm),
    description = "Margin Analysis Agent scoring operating margin profiles (1-5)"
  ),

  tar_target(
    name = growth_agent,
    command = create_growth_agent(gemini_llm),
    description = "Growth Forecast Agent projecting 3Y revenue CAGR"
  ),

  tar_target(
    name = risk_agent,
    command = create_risk_agent(gemini_llm),
    description = "Risk Adjustment Agent determining risk discount (0-50%)"
  ),

  tar_target(
    name = ranking_agent,
    command = create_ranking_agent(gemini_llm),
    description = "Ranking Agent computing TAFGS and Top 20 list"
  ),

  tar_target(
    name = report_agent,
    command = create_report_agent(gemini_llm),
    description = "Report Generation Agent for investor-ready research reports"
  ),

  tar_target(
    name = critic_agent,
    command = create_critic_agent(gemini_llm),
    description = "Critic Agent for cross-validation consistency and fact-checking"
  ),

  tar_target(
    name = lead_agent,
    command = create_lead_agent(
      gemini_llm,
      list(
        market_research = market_research_agent,
        market_synthesis = market_synthesis_agent,
        company_ingestion = company_ingestion_agent,
        moat = moat_agent,
        margin = margin_agent,
        growth = growth_agent,
        risk = risk_agent,
        ranking = ranking_agent,
        report = report_agent,
        critic = critic_agent
      )
    ),
    description = "Create LeadAgent orchestrator for cross-validation and agent coordination"
  ),

  tar_target(
    name = scoring_llm,
    command = create_scoring_llm(),
    description = "Clean LLM (no web search, 32K tokens) for structured output extraction"
  ),

  # === STAGE 2: MARKET MAPPING (Two-Pass: Research + Synthesis) ===
  # Decompose AI Factory ecosystem into 5 segments, research each via web
  # search, then synthesize into structured JSON. 6 LLM calls total (5 research + 1 synthesis).
  # Scopes company universe, grounds growth forecasts, ensures current data.

  tar_target(
    name = ai_factory_segments,
    command = get_ai_factory_segments(),
    description = "Define 5 AI Factory value chain segments from Stargate reference data with TAM allocations"
  ),

  # We cue this to not run temporarily since it's slightly expensive
  tar_target(
    name = market_mapping,
    command = run_market_mapping_agent(
      research_agent = market_research_agent,
      synthesis_agent = market_synthesis_agent,
      segments = ai_factory_segments
    ),
    description = "Per-segment web research (5 calls) then structured synthesis (1 call) into market analysis",
    # cue = tar_cue(mode = "never")
  ),

  # === STAGE 3: COMPANY UNIVERSE ===
  # Company Ingestion Agent identifies eligible public companies from market mapping.
  # FMP API enriches with financials and derives market cap tier from actual data.

  tar_target(
    name = company_universe_raw,
    command = run_company_ingestion_agent_cached(
      agent = company_ingestion_agent,
      market_mapping = market_mapping$result,
      cache_path = "data/processed/company_universe_raw.rds",
      use_cache = TRUE
    ),
    description = "Company Ingestion Agent identifies eligible public companies from market mapping"
  ),

  tarchetypes::tar_age(
    name = company_universe_enriched,
    command = enrich_universe_with_financials(
      universe = company_universe_raw,
      years = 3,
      parallel = FALSE
    ),
    age = as.difftime(1, units = "days"),
    description = "Fetch financial documents from FMP"
  ),

  tarchetypes::tar_age(
    name = company_universe_backfilled,
    command = backfill_with_alpha_vantage(
      enriched_universe = company_universe_enriched,
      years = 3
    ),
    age = as.difftime(1, units = "days"),
    description = "Backfill financial documents from AV"
  ),

  tar_target(
    name = company_universe_final,
    command = filter_universe_by_quality(
      enriched_universe = company_universe_backfilled,
      require_complete_data = TRUE,
      min_market_cap_billions = 0.5
    ),
    description = "Filter to companies with financial documents"
  ),

  # === STAGE 4: SCORING ===
  # 4 independent targets — one per scoring agent. Each can be re-run
  # independently if it fails, without re-running the others.
  # Uses two-pass architecture: agent$invoke() (web search) then chat_structured()

  tar_target(
    name = moat_scores,
    command = score_all_moat(
      company_universe_final = company_universe_final,
      moat_agent = moat_agent,
      market_mapping = market_mapping$result,
      scoring_llm = scoring_llm
    ),
    description = "Moat scoring (1-5) for all companies via MoatAgent"
  ),

  tar_target(
    name = margin_scores,
    command = score_all_margin(
      company_universe_final = company_universe_final,
      margin_agent = margin_agent,
      market_mapping = market_mapping$result,
      scoring_llm = scoring_llm
    ),
    description = "Margin scoring (1-5) for all companies via MarginAgent"
  ),

  tar_target(
    name = growth_scores,
    command = score_all_growth(
      company_universe_final = company_universe_final,
      growth_agent = growth_agent,
      market_mapping = market_mapping$result,
      scoring_llm = scoring_llm
    ),
    description = "Growth CAGR forecasting for all companies via GrowthAgent"
  ),

  tar_target(
    name = risk_scores,
    command = score_all_risk(
      company_universe_final = company_universe_final,
      risk_agent = risk_agent,
      market_mapping = market_mapping$result,
      scoring_llm = scoring_llm
    ),
    description = "Risk discount (0-50%) for all companies via RiskAgent"
  ),

  tar_target(
    name = all_company_scores,
    command = merge_all_scores(
      moat_scores = moat_scores,
      margin_scores = margin_scores,
      growth_scores = growth_scores,
      risk_scores = risk_scores
    ),
    description = "Merge 4 scoring dimensions into unified company scores"
  ),

  # === STAGE 5: CROSS-VALIDATION ===
  # CriticAgent reviews scoring consistency; LeadAgent orchestrates rescoring.
  # Config-driven checkpoints and rescore behavior (see config.yml).

  tar_target(
    name = validated_scores,
    command = validate_all_company_scores(
      all_company_scores = all_company_scores,
      lead_agent = lead_agent,
      critic_agent = critic_agent,
      all_agents = list(
        moat = moat_agent,
        margin = margin_agent,
        growth = growth_agent,
        risk = risk_agent
      ),
      scoring_llm = scoring_llm,
      company_universe_final = company_universe_final
      # checkpoints, max_iterations, rescore_on_flag read from config.yml
    ),
    description = "Scores cross-validation and potentially re-scoring"
  ),

  # === STAGE 6: RANKING (No LLM) ===
  # TAFGS = (Moat x Margin) x Growth x (1 - Risk). Rank, tier, summarize Top 20.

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
          segment = segment,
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
    },
    description = "Calculate TAFGS"
  ),

  tar_target(
    name = ranked_companies,
    command = rank_companies_by_tafgs(all_tafgs_scores),
    description = "Rank companies by TAFGS"
  ),

  tar_target(
    name = tafgs_summary,
    command = create_tafgs_summary_table(ranked_companies),
    description = "TAFGS Summary"
  ),

  tar_target(
    name = anomaly_report,
    command = identify_tafgs_anomalies(ranked_companies),
    description = "Identify anomalies"
  ),

  # === STAGE 7: REPORTING (Hybrid: Quarto + LLM narratives) ===
  # final_report packages all pipeline data (HITL checkpoint before LLM calls).
  # report_narratives calls ReportAgent for exec summary + 5 Tier 1 profiles (6 LLM calls).
  # ai_factory_report renders the Quarto template combining both.

  tar_target(
    name = final_report,
    command = {
      list(
        top_20 = tafgs_summary,
        anomalies = anomaly_report,
        market_mapping = market_mapping$result,
        research_conversation = market_mapping$research_conversation,
        synthesis_conversation = market_mapping$synthesis_conversation,
        universe_summary = create_universe_summary(company_universe_final),
        report_date = Sys.Date(),
        generated_at = Sys.time()
      )
    },
    description = "Package pipeline outputs into structured list (HITL checkpoint)"
  ),

  tar_target(
    name = report_narratives,
    command = {
      # Fresh isolated LLM — no web search registered, for reproducible narrative output.
      # The shared gemini_llm has web search registered by 8+ agents; using it here
      # would make narrative text non-deterministic across runs.
      fresh_llm <- create_report_llm()
      fresh_report_agent <- create_report_agent(fresh_llm)

      narratives <- invoke_report_agent(
        report_agent = fresh_report_agent,
        final_report = final_report,
        ranked_companies = ranked_companies,
        validated_scores = validated_scores
      )

      report_data_path <- prepare_report_data(
        final_report = final_report,
        ranked_companies = ranked_companies,
        validated_scores = validated_scores,
        report_narratives = narratives
      )

      list(
        narratives = narratives,
        report_data_path = report_data_path
      )
    },
    description = "Generate LLM narratives (exec summary + 5 Tier 1 profiles) via ReportAgent"
  ),

  tarchetypes::tar_quarto(
    name = ai_factory_report,
    path = "reports/ai_factory_report.qmd",
    extra_files = tar_read(report_narratives)$report_data_path,
    execute_params = list(
      report_data_path = tar_read(report_narratives)$report_data_path
    ),
    description = "Render hybrid Quarto report (HTML) combining LLM narratives and R charts/tables"
  )
)
