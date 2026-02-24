# Pipeline Reference

Detailed documentation for the 7-stage `targets` pipeline. For code, see [`_targets.R`](../_targets.R).

## Quick Reference

| \# | Target | Stage | Uses LLM? | Description |
|---|--------|-------|-----------|-------------|
| 1 | `gemini_llm` | 1 - Setup | -- | Initialize Google Gemini LLM instance via ellmer |
| 2a | `market_research_agent` | 1 - Setup | -- | Market Research Agent with web search for per-segment research briefs |
| 2b | `market_synthesis_agent` | 1 - Setup | -- | Market Synthesis Agent (own LLM) for structuring research into JSON |
| 2c | `company_ingestion_agent` | 1 - Setup | -- | Company Ingestion Agent for identifying public companies from market mapping |
| 2d | `moat_agent` | 1 - Setup | -- | Moat Analysis Agent scoring competitive advantages (0-5) |
| 2e | `margin_agent` | 1 - Setup | -- | Margin Analysis Agent scoring operating margin profiles (0-5) |
| 2f | `growth_agent` | 1 - Setup | -- | Growth Forecast Agent projecting 3Y revenue CAGR |
| 2g | `risk_agent` | 1 - Setup | -- | Risk Adjustment Agent determining risk discount (0-50%) |
| 2h | `ranking_agent` | 1 - Setup | -- | Ranking Agent computing TAFGS and Top 20 list |
| 2i | `report_agent` | 1 - Setup | -- | Report Generation Agent for investor-ready research reports |
| 2j | `critic_agent` | 1 - Setup | -- | Critic Agent for cross-validation consistency and fact-checking |
| 3 | `lead_agent` | 1 - Setup | -- | Create LeadAgent orchestrator for cross-validation and agent coordination |
| 4 | `scoring_llm` | 1 - Setup | -- | Clean LLM (no web search, 32K tokens) for structured output extraction |
| 5 | `ai_factory_segments` | 2 - Market Mapping | No | Define 5 AI Factory value chain segments from Stargate reference data with TAM allocations |
| 6 | `market_mapping` | 2 - Market Mapping | Yes (6 calls) | Per-segment web research (5 calls) then structured synthesis (1 call) into market analysis |
| 7 | `company_universe_raw` | 3 - Company Universe | Yes (1 call) | Company Ingestion Agent identifies eligible public companies from market mapping |
| 8 | `company_universe_enriched` | 3 - Company Universe | No | Fetch 3 years of financial data from FMP API |
| 9 | `company_universe_backfilled` | 3 - Company Universe | No | Backfill incomplete FMP tickers with Alpha Vantage data |
| 10 | `company_universe_final` | 3 - Company Universe | No | Filter to companies with complete data and min \$500M market cap |
| 11a | `moat_scores` | 4 - Scoring | Yes (1/company) | Moat scoring (0-5) for all companies via MoatAgent |
| 11b | `margin_scores` | 4 - Scoring | Yes (1/company) | Margin scoring (0-5) for all companies via MarginAgent |
| 11c | `growth_scores` | 4 - Scoring | Yes (1/company) | Growth CAGR forecasting for all companies via GrowthAgent |
| 11d | `risk_scores` | 4 - Scoring | Yes (1/company) | Risk discount (0-50%) for all companies via RiskAgent |
| 11e | `all_company_scores` | 4 - Scoring | No | Merge 4 scoring dimensions into unified company scores |
| 12 | `validated_scores` | 5 - Cross-Validation | Yes (1-4/company) | CriticAgent validates logical consistency; LeadAgent orchestrates rescoring |
| 13 | `all_tafgs_scores` | 6 - Ranking | No | Extract numeric scores and compute TAFGS |
| 14 | `ranked_companies` | 6 - Ranking | No | Sort by TAFGS descending, assign rank and tier |
| 15 | `tafgs_summary` | 6 - Ranking | No | Top 20 summary table with key metrics |
| 16 | `anomaly_report` | 6 - Ranking | No | Flag outliers (e.g., high growth but low moat) |
| 17 | `final_report` | 7 - Reporting | No | Package all outputs into structured list (HITL checkpoint) |
| 18 | `report_narratives` | 7 - Reporting | Yes (6 calls) | Executive summary + 5 Tier 1 company profiles via ReportAgent |
| 19 | `ai_factory_report` | 7 - Reporting | No | Render hybrid Quarto HTML report with charts, tables, and LLM narratives |

------------------------------------------------------------------------

## Stage 1: Setup

**Purpose:** Initialize the LLM provider and multi-agent system.

**Targets:** `gemini_llm`, 10 individual agent targets, `lead_agent`, `scoring_llm`

### Why LLM?

-   LLMs provide reasoning capabilities for complex financial analysis
-   Enable natural language understanding of market dynamics and company data
-   Multi-agent architecture allows specialized expertise in different domains (e.g., moat analysis requires different reasoning than growth forecasting)

### Targets Detail

**`gemini_llm`** -- Creates a Google Gemini LLM instance via `ellmer::chat_google_gemini()`. Requires `GOOGLE_API_KEY` environment variable. Configuration (model, temperature, max_tokens) centralized in `create_llm_config()` (called by `create_llm()`) in `R/data/data_sources.R`.

**10 Agent Targets** -- Each agent is its own `tar_target` (not bundled into a single target): `market_research_agent`, `market_synthesis_agent`, `company_ingestion_agent`, `moat_agent`, `margin_agent`, `growth_agent`, `risk_agent`, `ranking_agent`, `report_agent`, `critic_agent`. All agents except Market Synthesis share the same `gemini_llm` R6 object and therefore all have `google_tool_web_search()` registered (R6 reference semantics: `llm$register_tool()` mutates in place). Market Synthesis agent creates its own fresh LLM instance because it requires complex structured JSON output, which conflicts with web search grounding metadata in the streaming layer. The CriticAgent performs cross-validation review in Stage 5, evaluating scoring consistency and fact-checking agent outputs.

**`lead_agent`** -- Creates the LeadAgent orchestrator via `create_lead_agent()`. Receives all 10 agents (including `critic_agent`) as a named list. Coordinates cross-validation in Stage 5 and orchestrates rescoring when enabled.

**`scoring_llm`** -- A separate clean LLM instance (no web search, 32K tokens) created via `create_scoring_llm()`. Used for structured output extraction in the two-pass scoring architecture (Stage 4).

------------------------------------------------------------------------

## Stage 2: Market Mapping

**Purpose:** Decompose the AI Factory ecosystem into investable segments and produce a structured, web-grounded market map that drives the rest of the pipeline.

**Targets:** `ai_factory_segments`, `market_mapping`

### Why This Stage Matters for the Project Goal

The project aims to systematically identify, score, and rank public companies best positioned for superior equity growth over the next 3 years (2026-2029), driven by the global build-out of AI Factories and hyperscale data centers. Market mapping is the foundational analytical step that converts this thesis into actionable inputs:

1.  **Grounds growth forecasts** -- Segment-level CAGR estimates (2026-2029) become inputs to the Growth Forecast Agent in Stage 4. A company's growth score is partly derived from how fast its primary segment is growing, preventing hallucinated growth rates detached from market reality.

2.  **Enables segment-relative ranking** -- The final TAFGS ranking is more meaningful when companies are contextualized within their segment. A 20% CAGR in a 35% CAGR segment signals a laggard; the same 20% in a 10% CAGR segment signals outperformance.

3.  **Ensures current data** -- The research agent uses Google web search to find current analyst reports and earnings data, so TAM and CAGR estimates are anchored in real market data rather than LLM training cutoff knowledge.

4.  **Feeds Company Ingestion** -- Market-level context (TAM, growth drivers, CAGR per segment) is passed to the Company Ingestion Agent in Stage 3, which uses it to identify eligible public companies. Company identification is NOT performed in this stage.

### Two-Pass Architecture

Market mapping uses a two-pass architecture (Research + Synthesis) to work around an ellmer streaming bug where `google_tool_web_search()` grounding metadata conflicts with complex structured JSON output, causing `AssistantTurn @json must be <list>, not <NULL>` errors.

**Pass 1 -- Research (5 LLM calls):**

-   Market Research Agent called once per AI Factory segment

-   Uses Google web search to gather current analyst reports, earnings data, and industry forecasts - Outputs plain text research briefs (no JSON)

-   Each brief covers: TAM with sources, growth drivers with evidence, CAGR estimate with anchor sources (company identification is handled separately by the Company Ingestion Agent in Stage 3)

**Pass 2 -- Synthesis (1 LLM call):**

-   Market Synthesis Agent called once with all 5 research briefs

-   Structures findings into nested JSON matching the expected schema (TAM, growth drivers, CAGR — no company lists)

-   Uses its own fresh LLM instance (no web search registered) to avoid the streaming bug - Validates consistency: CAGR \>= 20% implies "High" outlook, 10-20% implies "Medium", \< 10% implies "Low"

### Targets Detail

**`ai_factory_segments`** -- Static definitions of the 5 AI Factory value chain segments derived from Stargate reference data (total $68.4B). Each segment has: name, description, spend category, Stargate cost ($M), and TAM share. Segments: Compute / Servers (71.2%, \$48,750M), Networking (12.3%, \$8,385M), Power Infrastructure (9.7%, \$6,630M), Cooling Systems (3.1%, \$2,145M), Engineering & Construction (3.7%, \$2,535M).

**`market_mapping`** -- Returns `list(result, research_conversation, synthesis_conversation)`.

-   `result`: Tibble with one row per segment containing:

    -   `segment_name`, `growth_outlook` (High/Medium/Low)

    -   `market_research`: Nested list with `search_summary`, `tam_estimate`, `tam_methodology`, `sources`

    -   `key_drivers`: List of objects with `driver`, `evidence`, `source`

    -   `estimated_cagr`: Numeric CAGR % (2026-2029)

        -   `cagr_derivation`: How the CAGR was derived

        -   `cagr_sources`: Anchor sources for the estimate

-   `research_conversation`, `synthesis_conversation`: Agent conversation histories for logging/post-hoc review

    Downstream targets use `market_mapping$result`

------------------------------------------------------------------------

## Stage 3: Company Universe

**Purpose:** Identify eligible public companies and enrich with financial fundamentals.

**Targets:** `company_universe_raw`, `company_universe_enriched`, `company_universe_backfilled`, `company_universe_final`

### Company Ingestion Agent (LLM)

The Company Ingestion Agent receives market mapping context (segment TAM, growth drivers, CAGR estimates) and uses web search to identify 30-50 publicly traded companies with meaningful AI Factory revenue exposure. This separates company identification (LLM-driven, Stage 3) from market analysis (LLM-driven, Stage 2) per the project goal's modular agent design. Financial enrichment uses FMP API with Alpha Vantage as fallback.

### Data Sources

| Source | Purpose | Rate Limit |
|--------------------|-----------------------|-----------------------------|
| FMP (Financial Modeling Prep) | Primary: income statement, balance sheet, profile, shares outstanding (as-reported) | 250 calls/day (free) |
| Alpha Vantage | Fallback for tickers with incomplete FMP data | 25 calls/day (free) |
| tidyquant (Yahoo Finance) | Stock price data for market cap calculation | No strict limit |

### Persistent File Cache (`data/financial_cache/`)

Per-ticker RDS files accumulate across pipeline runs to avoid redundant API calls. Cache files are keyed as `{source}_{ticker}.rds` (e.g., `fmp_NVDA.rds`, `av_DELL.rds`).

**Cache eviction rules:** - **FMP:** Cached permanently. FMP errors indicate genuine lack of coverage (not transient), so re-fetching would waste API calls. Exception: cached FMP entries missing `shares_outstanding` are backfilled automatically on the next run. - **AV:** Transient failures (rate limits, auth errors) are evicted and re-fetched. Detection: entries with both `data_errors` and `api_errors` are treated as transient. Entries with `data_errors` only (no `api_errors`) are treated as permanent "no coverage" and kept cached. - **AV rate limit early stop:** If the first AV fetch in a run returns a rate limit error, remaining tickers are skipped to avoid wasting API calls. The daily limit is 12 tickers per run (24 API calls, under the 25/day free limit).

### Market Cap Calculation

Both FMP and AV use `commonStockSharesOutstanding` for consistent market cap calculation: - **FMP:** Fetched from the `balance-sheet-statement-as-reported` endpoint (the standardized endpoint does not include this field). Stored as `shares_outstanding` tibble in `financial_data`. - **AV:** Available directly in the balance sheet data. - **Fallback chain:** `shares_outstanding$commonStockSharesOutstanding` → `balance_sheet$commonStockSharesOutstanding` → `income_statement$weightedAverageShsOut` → `profile$marketCap`. Steps 1-3 multiply shares by latest stock price to compute market cap; step 4 uses the profile's stored `marketCap` directly (divided by 1e9 for billions).

### AV Field Normalization

AV and FMP use different column names. The `av_normalize_income_statement()` function in `R/data/alpha_vantage.R` normalizes columns so both sources use a consistent schema. The rename map (FMP name → AV name):

-   `revenue` → `totalRevenue`
-   `costAndExpenses` → `costofGoodsAndServicesSold`
-   `sellingGeneralAndAdministrativeExpenses` → `sellingGeneralAndAdministrative`
-   `researchAndDevelopmentExpenses` → `researchAndDevelopment`
-   `operatingIncome`, `grossProfit` — same in both sources

Additionally, `fiscalYear` is **derived** as a new column from `fiscalDateEnding` (extracting the year portion); `fiscalDateEnding` is preserved, not renamed.

This normalization happens in `backfill_with_alpha_vantage()` before `create_financial_summary()` runs, and the normalized columns carry through into `financial_data` for downstream scoring agents.

### Targets Detail

**`company_universe_raw`** -- Company Ingestion Agent (`run_company_ingestion_agent()`) receives market mapping context and identifies eligible public companies via web search. Returns tibble with: `company_id`, `company_name`, `ticker`, `segment`, `exposure_rationale`, `exchange`, `market_cap_tier`, `ai_exposure_level`, `status`, `added_date`.

**`company_universe_enriched`** -- Fetches 3 years of financial data from FMP API for each unique ticker: income statement, balance sheet, shares outstanding (as-reported), company profile. Stock prices fetched via tidyquant. Backfills `shares_outstanding` for any cached FMP entries missing it. Creates financial summaries (operating margin, revenue CAGR, market cap) and flags `data_quality` as "Complete" or "Incomplete". Stores full financial data in nested `financial_data` list column. Error details stored in `$api_errors` (API-level messages) and `$data_errors` (missing data).

**`company_universe_backfilled`** -- For tickers where FMP returned incomplete data, fetches income statement and balance sheet from Alpha Vantage API, normalizes field names to match FMP schema (e.g., AV `totalRevenue` → FMP `revenue`, `fiscalDateEnding` → `fiscalYear`), and merges into the existing `financial_data` object (preserving stock_data and profile from FMP). Evicts transient AV cache failures (rate limits) for re-fetching; keeps permanent failures cached. Stops fetching early if AV rate limit is detected. Recalculates financial summaries. Adds `data_source` column ("FMP" or "Alpha Vantage").

**`company_universe_final`** -- Filters to companies with `data_quality == "Complete"` and minimum \$500M market cap. Ensures investability and data quality for the scoring pipeline.

------------------------------------------------------------------------

## Stage 4: Scoring

**Purpose:** Run 4 specialized agents to score each company on key dimensions.

**Targets:** `moat_scores`, `margin_scores`, `growth_scores`, `risk_scores`, `all_company_scores`

### Scoring Dimensions

| Agent | Dimension | Scale | What It Measures |
|------------------|------------------|------------------|-------------------|
| Moat Agent | AI Factory competitive moat | 0-5 | AI Factory Architectural Lock-In, AI Factory Ecosystem Dominance, AI Factory IP & Standards Influence, AI Factory Supply Chain Bottleneck Position (Morningstar 5-Source Taxonomy applied to AI Factory context) |
| Margin Agent | Operating margin (AI Factory attribution) | 0-5 | Current margin level + trend, with assessment of whether margin strength is driven by AI Factory demand (pricing power, supply scarcity, AI mix shift) vs. unrelated factors |
| Growth Agent | AI-driven revenue growth | CAGR % | 3-year forecast (2026-2029) with base/bull/bear scenarios, driven by AI Factory capex exposure, order backlog growth, hyperscaler/sovereign AI commitments, product cycle timing |
| Risk Agent | AI Factory risk discount | 0-50% | Execution risk (AI Factory product roadmap), cyclicality risk (AI Factory CapEx cycles), concentration risk (hyperscaler customer/product concentration) |

### Why LLM? (All 4 agents)

-   **Moat Agent:** Applies Morningstar/Dorsey 5-Source Taxonomy, Porter (1985), and Buffett durability test **in the AI Factory supply chain context**. Scores 4 dimensions: AI Factory Architectural Lock-In (e.g., CUDA), Ecosystem Dominance (design wins, reference architectures), IP & Standards Influence (patents, standard-setting), Supply Chain Bottleneck Position (sole-source, scarcity). Uses gross margin and R&D% as quantitative signals. Buffett −0.5 durability adjustment if AI Factory moat likely erodes within 5 years. See `resources/economics_references/moat_frameworks_reference.md`
-   **Margin Agent:** Scores operating margin as evidence of **pricing power in AI Factory capex supercycles**. Assesses whether margin expansion is driven by AI Factory demand (supply scarcity, AI mix shift, hyperscaler volume) vs. unrelated factors
-   **Growth Agent:** Projects AI-driven 3-year CAGR using 4 growth drivers from project goal: AI Factory capex exposure, order backlog growth, hyperscaler/sovereign AI commitments, product cycle timing (800G networking, liquid cooling, next-gen AI servers)
-   **Risk Agent:** Evaluates risks **to AI Factory revenue stream specifically**: execution risk on AI product roadmap, cyclicality from hyperscaler CapEx cycles, customer/product concentration in AI Factory business

### Process

-   Sequential scoring (not parallel) to respect API rate limits
-   Each company takes \~30-60 seconds (4 agents x 10-15s each)
-   For 50 companies: \~25-50 minutes total
-   Errors handled gracefully (`scoring_status` tracks success/partial/failed)

### Targets Detail

**`all_company_scores`** -- Tibble with one row per company and list columns containing full agent outputs (scores + narratives). Columns include: `company_name`, `ticker`, `segment`, `moat_score` (list), `margin_score` (list), `growth_forecast` (list), `risk_discount` (list), `scoring_status`. For the Moat Agent, `run_moat_agent()` calls `extract_moat_signals()` on the company's `financial_data` to extract gross margin %, gross margin trend (Expanding/Stable/Compressing, ±200bps), and R&D % of revenue — these are passed to the agent as quantitative context alongside qualitative moat assessment.

------------------------------------------------------------------------

## Stage 5: Cross-Validation

**Purpose:** Validate logical consistency across scoring dimensions. CriticAgent performs the validation; LeadAgent orchestrates rescoring if enabled.

**Targets:** `validated_scores`

### Architecture

Cross-validation uses a two-role design:

-   **CriticAgent** (`critic_agent`) — Performs the actual validation. Receives score summaries and evaluates consistency across dimensions, checking for red flags and logical contradictions. Called via `run_cross_validation()` in `R/agents/lead_agent_setup.R`.
-   **LeadAgent** (`lead_agent`) — Orchestrates the overall flow. When `rescore_on_flag` is enabled and CriticAgent flags an inconsistency, LeadAgent coordinates re-invocation of the relevant scoring agents with validation feedback.

### Validation Checkpoints

| Checkpoint | Agents | Question |
|----------------------------|--------------------|------------------------|
| post_moat | Moat + Growth | Do moat advantages support growth assumptions? |
| post_margin | Margin + Moat | Does margin align with pricing power claims? |
| post_growth | Growth + Risk | Are growth risks captured in risk adjustments? |
| pre_ranking | All 4 | Any logical inconsistencies across all dimensions? |

### Why LLM?

-   CriticAgent evaluates cross-dimensional consistency using reasoning
-   Can identify subtle inconsistencies that rule-based validation would miss (e.g., "high growth forecast but weak moat" or "strong moat but low margins")
-   Provides actionable feedback for score refinement

### Configuration (config.yml)

Validation behavior is config-driven to control LLM costs:

| Config Profile | Checkpoints | Max Iterations | Rescore on Flag | LLM calls/company |
|---------------|---------------|---------------|---------------|---------------|
| default        | pre_ranking | 1              | no              | 1                 |
| development    | pre_ranking, post_margin, post_growth, pre_ranking | 1 | no | 4 |
| ci             | pre_ranking | 1              | no              | 1                 |
| integration    | all 4       | 2              | yes             | 4-12              |
| production     | all 4       | 2              | yes             | 4-12              |

**Note:** The `development` profile has a duplicate `pre_ranking` entry in `config.yml` (appears both first and last). This is likely a config bug — the duplicate is harmless but should be cleaned up.

When `rescore_on_flag` is enabled: checkpoint flags inconsistency --\> `rescore_flagged_agents()` re-invokes relevant agents with validation feedback --\> updated scores re-validated --\> capped by `max_iterations`.

### Targets Detail

**`validated_scores`** -- Same structure as `all_company_scores` with added `validation_status` column. The `validate_all_company_scores()` function receives both `critic_agent` and `lead_agent` as arguments, along with the 4 scoring agents for potential rescoring. Companies flagged by validation are marked for HITL review.

------------------------------------------------------------------------

## Stage 6: Ranking

**Purpose:** Calculate Total AI Factory Growth Score (TAFGS) and rank companies.

**Targets:** `all_tafgs_scores`, `ranked_companies`, `tafgs_summary`, `anomaly_report`

### TAFGS Formula

```
TAFGS = (Moat Score x Margin Score) x Growth CAGR x (1 - Risk Discount)
```

**Design decision:** The original project goal (`docs/project_goal.md` Section 2) defines the formula as `(Moat × Margin) × Growth` without a risk term. The implementation extends this by incorporating risk as a multiplicative discount `(1 - Risk Discount)`. The rationale: the project goal describes risk adjustments as a scoring dimension (Section 3.2: "cyclicality, customer concentration, execution") and dedicates a Risk Adjustment Agent to it (Section 4), but does not integrate risk into the formula expression. Applying risk as a multiplicative penalty ensures that two companies with identical moat, margin, and growth are differentiated by their risk profile — without this, the Risk Agent's output would be informational only and would not affect the ranking. This is a deliberate design choice, not an omission from the goal.

-   **Moat Score (0-5):** Average of AI Factory Architectural Lock-In, Ecosystem Dominance, IP & Standards Influence, Supply Chain Bottleneck Position. Optional Buffett durability adjustment: −0.5 if AI Factory moat likely erodes within 5 years
-   **Margin Score (0-5):** 40%+ --\> 5, 30-40% --\> 4, 20-30% --\> 3, 10-20% --\> 2, \<10% --\> 1
-   **Growth CAGR:** 3-year forecast % (base case from Growth Agent)
-   **Risk Discount (0-50%):** Sum of execution (0-20%) + cyclicality (0-15%) + concentration (0-15%) risk

### Why No LLM?

Ranking is purely quantitative. LLM was used upstream in Stages 4-5 to generate the component scores; this stage just applies the formula and sorts.

### Targets Detail

**`all_tafgs_scores`** -- Extracts numeric scores from validated agent outputs (list columns) into a flat tibble. Handles `total_discount` as percentage (0-50) vs decimal (0-0.50) conversion. Drops companies with any missing score component.

**`ranked_companies`** -- Sorts by TAFGS descending. Adds `rank` (integer) and `tier` (Tier 1: ranks 1-5, Tier 2: 6-10, Tier 3: 11-20, Outside Top 20: 21+).

**`tafgs_summary`** -- Formatted Top 20 summary table with company name, ticker, segment, all score components, and TAFGS.

**`anomaly_report`** -- Flags companies with extreme or inconsistent scores for manual review. Examples: very high growth but low moat, strong moat but compressing margins.

------------------------------------------------------------------------

## Stage 7: Reporting

**Purpose:** Generate LLM narrative sections and render a hybrid Quarto report combining structured data with investor-ready prose.

**Targets:** `final_report`, `report_narratives`, `ai_factory_report`

### Architecture

Stage 7 uses a three-target design:

1. **`final_report`** — Packages all pipeline outputs into a named R list. Acts as a HITL checkpoint before the LLM reporting calls.
2. **`report_narratives`** — Invokes ReportAgent for 6 targeted LLM calls: one executive summary and one profile per Tier 1 company (ranks 1–5). Saves a combined data RDS for the Quarto template.
3. **`ai_factory_report`** — Renders `reports/ai_factory_report.qmd` via `tarchetypes::tar_quarto()` into a self-contained HTML file.

### Why LLM? (report_narratives only)

-   Tables and charts are generated deterministically from pipeline data — no LLM needed
-   Narrative sections (executive summary, company investment theses, risk commentary) require synthesis of multi-dimensional agent outputs into coherent prose — LLM adds genuine value here
-   6 targeted calls keeps cost controlled vs. a single monolithic prompt that would exceed context limits and produce generic output

### Isolated LLM for Reporting

The Stage 1 `report_agent` target (which uses the shared `gemini_llm`) is **not used** in Stage 7. Instead, `report_narratives` creates a fresh LLM via `create_report_llm()` with no web search registered. This ensures narrative output is reproducible — all current market data was already gathered in Stages 2–4.

### Targets Detail

**`final_report`** -- R list containing: `top_20` (TAFGS summary table), `anomalies` (anomaly report), `market_mapping` (market mapping result tibble), `research_conversation` + `synthesis_conversation` (agent conversation histories), `universe_summary` (company counts by segment/tier/exposure), `report_date`, `generated_at`.

**`report_narratives`** -- Calls `invoke_report_agent()` in `R/reporting/report_agent_runner.R` for 6 LLM calls. Then calls `prepare_report_data()` which serializes all pipeline data + narratives to `reports/report_data/report_data_{date}.rds` (gitignored). Returns a list with `narratives` and `report_data_path`. The `inconsistent_components` anomaly structure (which lacks a `tafgs` field) is normalized to `NA_real_` here before serialization.

**`ai_factory_report`** -- Renders `reports/ai_factory_report.qmd` using `tarchetypes::tar_quarto()`. The `.qmd` receives `report_data_path` via Quarto params and reads the RDS internally. Sections: Executive Summary (LLM), Methodology, Top 20 Ranking Table, Tier 1 Profiles (LLM), Tier 2/3 Table, Portfolio Analysis (ggplot2 charts), Appendix (full scoring table, anomalies, segment definitions, glossary). Output: `reports/ai_factory_report_{date}.html` (gitignored, self-contained).

------------------------------------------------------------------------

## Reference Documents

Economic and financial frameworks used in agent design. Full bibliographic references in [`resources/economics_references/moat_frameworks_reference.md`](../resources/economics_references/moat_frameworks_reference.md).

| Framework | Author | Year | Used In |
|--------------------|------------------|------------------|------------------|
| Competitive Advantage | Porter | 1985 | Moat Agent: barriers to entry, switching costs, cost leadership |
| The Five Competitive Forces | Porter | 2008 | Moat Agent: structural industry analysis |
| Berkshire Hathaway Annual Letters | Buffett | 1986-2007 | Moat Agent: durability test, widening/narrowing moat |
| Morningstar Equity Research Methodology | Morningstar | 2022 | Moat Agent: 5-Source Taxonomy (primary framework) |
| The Little Book That Builds Wealth | Dorsey | 2008 | Moat Agent: operationalized moat identification; pseudo-moat warning |