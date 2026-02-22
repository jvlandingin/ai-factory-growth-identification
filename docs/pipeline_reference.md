# Pipeline Reference

Detailed documentation for the 7-stage `targets` pipeline. For code, see [`_targets.R`](../_targets.R).

## Quick Reference

| \# | Target | Stage | Uses LLM? | Description |
|---------------|---------------|---------------|---------------|---------------|
| 1 | `gemini_llm` | 1 - Setup | -- | Initialize Google Gemini LLM instance via ellmer |
| 2 | `all_agents` | 1 - Setup | -- | Create 9 specialized agents (Market Research, Market Synthesis, Company Ingestion, Moat, Margin, Growth, Risk, Ranking, Report) |
| 3 | `lead_agent` | 1 - Setup | -- | Create LeadAgent orchestrator for cross-validation and agent coordination |
| 4 | `ai_factory_segments` | 2 - Market Mapping | No | Define 5 AI Factory value chain segments from Stargate reference data with TAM allocations |
| 5 | `market_mapping` | 2 - Market Mapping | Yes (6 calls) | Per-segment web research (5 calls) then structured synthesis (1 call) into market analysis |
| 6 | `company_universe_raw` | 3 - Company Universe | Yes (1 call) | Company Ingestion Agent identifies eligible public companies from market mapping |
| 7 | `company_universe_enriched` | 3 - Company Universe | No | Fetch 3 years of financial data from FMP API |
| 8 | `company_universe_backfilled` | 3 - Company Universe | No | Backfill incomplete FMP tickers with Alpha Vantage data |
| 9 | `company_universe_final` | 3 - Company Universe | No | Filter to companies with complete data and min \$500M market cap |
| 10a | `scoring_llm` | 1 - Setup | -- | Clean LLM (no web search, 32K tokens) for structured output extraction |
| 10b | `moat_scores` | 4 - Scoring | Yes (1/company) | Moat scoring (0-5) for all companies via MoatAgent |
| 10c | `margin_scores` | 4 - Scoring | Yes (1/company) | Margin scoring (0-5) for all companies via MarginAgent |
| 10d | `growth_scores` | 4 - Scoring | Yes (1/company) | Growth CAGR forecasting for all companies via GrowthAgent |
| 10e | `risk_scores` | 4 - Scoring | Yes (1/company) | Risk discount (0-50%) for all companies via RiskAgent |
| 10f | `all_company_scores` | 4 - Scoring | No | Merge 4 scoring dimensions into unified company scores |
| 11 | `validated_scores` | 5 - Cross-Validation | Yes (1-4/company) | LeadAgent validates logical consistency across scoring dimensions |
| 12 | `all_tafgs_scores` | 6 - Ranking | No | Extract numeric scores and compute TAFGS |
| 13 | `ranked_companies` | 6 - Ranking | No | Sort by TAFGS descending, assign rank and tier |
| 14 | `tafgs_summary` | 6 - Ranking | No | Top 20 summary table with key metrics |
| 15 | `anomaly_report` | 6 - Ranking | No | Flag outliers (e.g., high growth but low moat) |
| 16 | `final_report` | 7 - Reporting | No | Package all outputs into single deliverable |

------------------------------------------------------------------------

## Stage 1: Setup

**Purpose:** Initialize the LLM provider and multi-agent system.

**Targets:** `gemini_llm`, `all_agents`, `lead_agent`

### Why LLM?

-   LLMs provide reasoning capabilities for complex financial analysis
-   Enable natural language understanding of market dynamics and company data
-   Multi-agent architecture allows specialized expertise in different domains (e.g., moat analysis requires different reasoning than growth forecasting)

### Targets Detail

**`gemini_llm`** -- Creates a Google Gemini LLM instance via `ellmer::chat_google_gemini()`. Requires `GOOGLE_API_KEY` environment variable. Configuration (model, temperature, max_tokens) centralized in `create_llm_config()` in `R/data/data_sources.R`.

**`all_agents`** -- Instantiates all 9 specialized agents via `create_all_agents(llm)`. Returns a named list. All agents share the same `llm` R6 object and therefore all have `google_tool_web_search()` registered (R6 reference semantics: `llm$register_tool()` mutates in place). Market Synthesis agent creates its own fresh LLM instance because it requires complex structured JSON output, which conflicts with web search grounding metadata in the streaming layer.

**`lead_agent`** -- Creates the LeadAgent orchestrator via `create_lead_agent()`. Coordinates cross-validation in Stage 5. Not included in the `all_agents` list due to its special orchestration role.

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

**`ai_factory_segments`** -- Static definitions of the 5 AI Factory value chain segments derived from Stargate reference data (total $68.4B). Each segment has: name, description, spend category, Stargate cost ($M), and TAM share. Segments: Compute / Servers (71.2%, $48,750M), Networking (12.3%, $8,385M), Power Infrastructure (9.7%, $6,630M), Cooling Systems (3.1%, $2,145M), Engineering & Construction (3.7%, $2,535M).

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

**Cache eviction rules:**
- **FMP:** Cached permanently. FMP errors indicate genuine lack of coverage (not transient), so re-fetching would waste API calls. Exception: cached FMP entries missing `shares_outstanding` are backfilled automatically on the next run.
- **AV:** Transient failures (rate limits, auth errors) are evicted and re-fetched. Detection: entries with both `data_errors` and `api_errors` are treated as transient. Entries with `data_errors` only (no `api_errors`) are treated as permanent "no coverage" and kept cached.
- **AV rate limit early stop:** If the first AV fetch in a run returns a rate limit error, remaining tickers are skipped to avoid wasting API calls. The daily limit is 12 tickers per run (24 API calls, under the 25/day free limit).

### Market Cap Calculation

Both FMP and AV use `commonStockSharesOutstanding` for consistent market cap calculation:
- **FMP:** Fetched from the `balance-sheet-statement-as-reported` endpoint (the standardized endpoint does not include this field). Stored as `shares_outstanding` tibble in `financial_data`.
- **AV:** Available directly in the balance sheet data.
- **Fallback chain:** `shares_outstanding$commonStockSharesOutstanding` → `balance_sheet$commonStockSharesOutstanding` → `income_statement$weightedAverageShsOut` → `profile$marketCap`.

### AV-to-FMP Field Normalization

AV data uses different column names than FMP. Before downstream processing, AV columns are renamed to match FMP schema:
- `totalRevenue` → `revenue`
- `fiscalDateEnding` → `fiscalYear`
- `operatingIncome`, `grossProfit` — same in both sources

This normalization happens in `backfill_with_alpha_vantage()` before `create_financial_summary()` runs, and the renamed columns carry through into `financial_data` for downstream scoring agents.

### Targets Detail

**`company_universe_raw`** -- Company Ingestion Agent (`run_company_ingestion_agent()`) receives market mapping context and identifies eligible public companies via web search. Returns tibble with: `company_id`, `company_name`, `ticker`, `segment`, `exposure_rationale`, `exchange`, `market_cap_tier`, `ai_exposure_level`, `status`, `added_date`.

**`company_universe_enriched`** -- Fetches 3 years of financial data from FMP API for each unique ticker: income statement, balance sheet, shares outstanding (as-reported), company profile. Stock prices fetched via tidyquant. Backfills `shares_outstanding` for any cached FMP entries missing it. Creates financial summaries (operating margin, revenue CAGR, market cap) and flags `data_quality` as "Complete" or "Incomplete". Stores full financial data in nested `financial_data` list column. Error details stored in `$api_errors` (API-level messages) and `$data_errors` (missing data).

**`company_universe_backfilled`** -- For tickers where FMP returned incomplete data, fetches income statement and balance sheet from Alpha Vantage API, normalizes field names to match FMP schema (e.g., AV `totalRevenue` → FMP `revenue`, `fiscalDateEnding` → `fiscalYear`), and merges into the existing `financial_data` object (preserving stock_data and profile from FMP). Evicts transient AV cache failures (rate limits) for re-fetching; keeps permanent failures cached. Stops fetching early if AV rate limit is detected. Recalculates financial summaries. Adds `data_source` column ("FMP" or "Alpha Vantage").

**`company_universe_final`** -- Filters to companies with `data_quality == "Complete"` and minimum \$500M market cap. Ensures investability and data quality for the scoring pipeline.

------------------------------------------------------------------------

## Stage 4: Scoring

**Purpose:** Run 4 specialized agents to score each company on key dimensions.

**Targets:** `all_company_scores`

### Scoring Dimensions

| Agent | Dimension | Scale | What It Measures |
|-----------------|-----------------|-----------------|--------------------|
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

**`all_company_scores`** -- Tibble with one row per company and list columns containing full agent outputs (scores + narratives). Columns include: `company_name`, `ticker`, `primary_segment`, `moat_score` (list), `margin_score` (list), `growth_forecast` (list), `risk_discount` (list), `scoring_status`. For the Moat Agent, `run_moat_agent()` calls `extract_moat_signals()` on the company's `financial_data` to extract gross margin %, gross margin trend (Expanding/Stable/Compressing, ±200bps), and R&D % of revenue — these are passed to the agent as quantitative context alongside qualitative moat assessment.

------------------------------------------------------------------------

## Stage 5: Cross-Validation

**Purpose:** Validate logical consistency across scoring dimensions via LeadAgent.

**Targets:** `validated_scores`

### Validation Checkpoints

| Checkpoint | Agents | Question |
|----------------------------|--------------------|------------------------|
| post_moat | Moat + Growth | Do moat advantages support growth assumptions? |
| post_margin | Margin + Moat | Does margin align with pricing power claims? |
| post_growth | Growth + Risk | Are growth risks captured in risk adjustments? |
| pre_ranking | All 4 | Any logical inconsistencies across all dimensions? |

### Why LLM?

-   LeadAgent evaluates cross-dimensional consistency using reasoning
-   Can identify subtle inconsistencies that rule-based validation would miss (e.g., "high growth forecast but weak moat" or "strong moat but low margins")
-   Provides actionable feedback for score refinement

### Configuration (config.yml)

Validation behavior is config-driven to control LLM costs:

| Config Profile | Checkpoints | Max Iterations | Rescore on Flag | LLM calls/company |
|---------------|---------------|---------------|---------------|---------------|
| default        | pre_ranking | 1              | no              | 1                 |
| development    | pre_ranking | 1              | no              | 1                 |
| integration    | all 4       | 2              | yes             | 4-12              |
| production     | all 4       | 2              | yes             | 4-12              |

When `rescore_on_flag` is enabled: checkpoint flags inconsistency --\> `rescore_flagged_agents()` re-invokes relevant agents with validation feedback --\> updated scores re-validated --\> capped by `max_iterations`.

### Targets Detail

**`validated_scores`** -- Same structure as `all_company_scores` with added `validation_status` column. Companies flagged by validation are marked for HITL review.

------------------------------------------------------------------------

## Stage 6: Ranking

**Purpose:** Calculate Total AI Factory Growth Score (TAFGS) and rank companies.

**Targets:** `all_tafgs_scores`, `ranked_companies`, `tafgs_summary`, `anomaly_report`

### TAFGS Formula

```         
TAFGS = (Moat Score x Margin Score) x Growth CAGR x (1 - Risk Discount)
```

-   **Moat Score (0-5):** Average of AI Factory Architectural Lock-In, Ecosystem Dominance, IP & Standards Influence, Supply Chain Bottleneck Position. Optional Buffett durability adjustment: −0.5 if AI Factory moat likely erodes within 5 years
-   **Margin Score (0-5):** 40%+ --\> 5, 30-40% --\> 4, 20-30% --\> 3, 10-20% --\> 2, \<10% --\> 1
-   **Growth CAGR:** 3-year forecast % (base case from Growth Agent)
-   **Risk Discount (0-50%):** Sum of execution + cyclicality + concentration risk

### Why No LLM?

Ranking is purely quantitative. LLM was used upstream in Stages 4-5 to generate the component scores; this stage just applies the formula and sorts.

### Targets Detail

**`all_tafgs_scores`** -- Extracts numeric scores from validated agent outputs (list columns) into a flat tibble. Handles `total_discount` as percentage (0-50) vs decimal (0-0.50) conversion. Drops companies with any missing score component.

**`ranked_companies`** -- Sorts by TAFGS descending. Adds `rank` (integer) and `tier` (Tier 1: ranks 1-5, Tier 2: 6-10, Tier 3: 11-15, Tier 4: 16-20).

**`tafgs_summary`** -- Formatted Top 20 summary table with company name, ticker, segment, all score components, and TAFGS.

**`anomaly_report`** -- Flags companies with extreme or inconsistent scores for manual review. Examples: very high growth but low moat, strong moat but compressing margins.

------------------------------------------------------------------------

## Stage 7: Reporting

**Purpose:** Consolidate all pipeline outputs into a final deliverable.

**Targets:** `final_report`

### Why No LLM?

Report consolidation is purely structural. Optional future enhancement: LLM-powered Report Agent (Stage 7b) to generate natural language investment thesis and risk commentary for Top 20.

### Targets Detail

**`final_report`** -- R list containing: - `top_20`: TAFGS summary table - `anomalies`: Anomaly report - `market_mapping`: Market mapping result tibble - `research_conversation`: Market Research Agent conversation history - `synthesis_conversation`: Market Synthesis Agent conversation history - `universe_summary`: Company universe statistics - `report_date`: Date of report generation - `generated_at`: Timestamp

Output can be rendered into Quarto reports, exported to Excel, or consumed by downstream applications.

------------------------------------------------------------------------

## Reference Documents

Economic and financial frameworks used in agent design. Full bibliographic references in [`resources/economics_references/moat_frameworks_reference.md`](../resources/economics_references/moat_frameworks_reference.md).

| Framework | Author | Year | Used In |
|----------------------|-----------------|-----------------|------------------|
| Competitive Advantage | Porter | 1985 | Moat Agent: barriers to entry, switching costs, cost leadership |
| The Five Competitive Forces | Porter | 2008 | Moat Agent: structural industry analysis |
| Berkshire Hathaway Annual Letters | Buffett | 1986-2007 | Moat Agent: durability test, widening/narrowing moat |
| Morningstar Equity Research Methodology | Morningstar | 2022 | Moat Agent: 5-Source Taxonomy (primary framework) |
| The Little Book That Builds Wealth | Dorsey | 2008 | Moat Agent: operationalized moat identification; pseudo-moat warning |