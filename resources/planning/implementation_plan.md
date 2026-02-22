# AI Factory Growth Equity Identification - Implementation Plan

## Overview

Build a 9-agent multi-agent system using R to identify, score, and rank public companies positioned for growth from AI Factory buildout.

**Tech Stack:** `targets` + `ellmer` + `mini007` + `tidyverse` + `tidyquant`

**Project Status:** 85% Complete (Phases 1-4 ✅ Production Ready, Phase 5 ❌ Reporting Not Started, Phase 6 ❌ Full Pipeline Test Pending)

---

## 📚 Key Documentation

| Document | Purpose | Status |
|----------|---------|--------|
| [**project_goal.md**](project_goal.md) | Original requirements and objectives | ✅ Reference |
| [**alignment_assessment.md**](alignment_assessment.md) | Alignment analysis (pre-Phase 4 fixes) | ✅ Historical |
| [**phase4_completion_plan.md**](phase4_completion_plan.md) | Phase 4 action items (mostly resolved) | ✅ Historical |
| [**phase2_completion_report.md**](phase2_completion_report.md) | Data layer implementation details | ✅ Complete |
| [**lead_agent_usage.md**](lead_agent_usage.md) | LeadAgent orchestration patterns | ✅ Reference |

---

## Current Status (February 19, 2026)

All 3 critical issues from the previous assessment have been resolved:

- ~~Issue #1: Stage 5 (Cross-Validation) Not Integrated~~ → ✅ **FIXED** - `validated_scores` target wired into pipeline
- ~~Issue #2: Stage 6 (Ranking) Uses Mock Data~~ → ✅ **FIXED** - `all_tafgs_scores` extracts real scores from `validated_scores`
- ~~Issue #3: V1 vs V2 Scoring Decision Pending~~ → ✅ **DECIDED** - V1 chosen, V2 dropped (see Architecture Decisions below)

**Recent Changes (February 19, 2026):**
- ✅ Stage 2 refactored: Market Mapping Agent split into Market Research Agent (per-segment web search, plain text) + Market Synthesis Agent (structured JSON, no web search) — fixes ellmer streaming bug
- ✅ Agent count: 8 → 9 (Market Research + Market Synthesis replace Market Mapping)
- ✅ Market context enriched with referenced demand drivers and market sizing anchors
- ✅ CAGR forecast horizon explicit: 2026-2029 (3-year)
- ✅ JSON output schema enriched with per-step sources and derivation chain

**Remaining Work:**
- 🟡 End-to-end pipeline test on real companies (requires LLM API calls)
- ❌ Phase 5: Reporting (Quarto template, visualization)
- ❌ Phase 6: Full pipeline validation and prompt tuning

---

------------------------------------------------------------------------

## Project Structure

```
agentic_network_ai_factory_growth_identification/
├── _targets.R                      # Main pipeline definition (15 targets, 7 stages)
├── config.yml                      # Project config (validation, API, test settings)
├── R/
│   ├── agents/
│   │   ├── agent_definitions.R     # All 9 agent definitions (incl. Market Research + Synthesis)
│   │   ├── lead_agent_setup.R      # LeadAgent config, cross-validation, rescore logic
│   │   └── agent_tools.R           # Agent execution wrappers + JSON parsing
│   ├── data/
│   │   ├── data_sources.R          # LLM config, segment definitions, validation checkpoints
│   │   ├── fmp_client.R            # FMP API client
│   │   ├── company_universe.R      # Company identification + enrichment + summary
│   │   └── financial_metrics.R     # FMP + tidyquant wrappers for financials
│   ├── scoring/
│   │   ├── moat_scoring.R          # Moat score helpers
│   │   ├── margin_scoring.R        # Operating margin normalization
│   │   ├── growth_forecasting.R    # Growth forecast helpers
│   │   ├── risk_adjustment.R       # Risk discount functions
│   │   └── tafgs_calculation.R     # TAFGS formula & ranking
│   ├── pipeline_helpers.R          # Scoring + validation orchestration (V1)
│   ├── pipeline_helpers_v2.R       # [ARCHIVED] V2 LeadAgent scoring (not sourced)
│   └── reporting/
│       ├── report_generation.R     # Report helpers (TODO)
│       └── visualization.R         # Charts and tables (TODO)
├── reports/
│   └── top_20_ranking.qmd          # Quarto template for final output (TODO)
├── tests/testthat/                 # 612 passing tests
├── data-raw/
│   └── ai_factory_segments.csv     # AI Factory value chain definitions
└── resources/
    └── project_goal.md             # Requirements document
```

------------------------------------------------------------------------

## Pipeline Stages (targets)

```         
Stage 1: Setup
  └── llm_config → agents → lead_agent

Stage 2: Market Mapping (Two-Pass)
  └── ai_factory_segments → Market Research Agent (×6 segments) → Market Synthesis Agent → market_mapping

Stage 3: Company Universe
  └── Company Ingestion Agent → company_universe
  └── tidyquant → financial_data

Stage 4: Scoring (Dynamic Branching - parallel per company)
  ├── Moat Agent → moat_scores
  ├── Margin Agent → margin_scores
  ├── Growth Agent → growth_forecasts
  └── Risk Agent → risk_adjustments

Stage 5: Cross-Validation
  └── LeadAgent mediates validation → validated_scores

Stage 6: Ranking
  └── Ranking Agent → tafgs_scores → top_20_ranking

Stage 7: Reporting
  └── Report Agent → final_report (Quarto HTML/PDF)
```

------------------------------------------------------------------------

## Agent Architecture

| Agent | Role | Output |
|------------------------|---------------------|---------------------------|
| **LeadAgent** (Orchestrator) | Decomposes tasks, routes cross-validation, synthesizes results | Coordination |
| Market Research | Researches each AI Factory segment via web search (called 6×) | Plain text research briefs |
| Market Synthesis | Structures all research briefs into nested JSON (called 1×) | Market analysis JSON |
| Company Ingestion | Identifies public companies with AI Factory exposure | Company universe tibble |
| Moat Analysis | Scores moat 0-5 (lock-in, ecosystem, switching costs, scarcity) | Score + narrative |
| Margin Analysis | Normalizes operating margin to 0-5 score | Score + trend analysis |
| Growth Forecast | Projects 3-year AI-driven CAGR (2026-2029) | CAGR + scenarios |
| Risk Adjustment | Applies 0-50% discount (execution, cyclicality, concentration) | Discount + justification |
| Ranking | Computes TAFGS, ranks companies | Ranked tibble |
| Report | Generates investor-ready Top 20 output | Quarto report |

------------------------------------------------------------------------

## Scoring Formula

```         
TAFGS = (Moat Score × Margin Score) × Growth CAGR × (1 - Risk Discount)
```

-   **Moat Score (0-5):** Avg of lock-in, ecosystem, switching costs, scarcity
-   **Margin Score (0-5):** 40%+ → 5, 30-40% → 4, 20-30% → 3, 10-20% → 2, \<10% → 1
-   **Growth CAGR:** 3-year forecast %
-   **Risk Discount:** 0-50%

------------------------------------------------------------------------

## Cross-Validation Points (via LeadAgent)

| Point       | Agents        | Check                                          |
|-----------------------|--------------------------|-----------------------|
| Post-Moat   | Moat + Growth | Do moat advantages support growth assumptions? |
| Post-Margin | Margin + Moat | Does margin align with pricing power claims?   |
| Post-Growth | Growth + Risk | Are growth risks captured in risk adjustments? |
| Pre-Ranking | All Scoring   | Any logical inconsistencies?                   |

------------------------------------------------------------------------

## Key Files to Create/Modify

1.  **\_targets.R** - Replace placeholder with full pipeline
2.  **R/agents/agent_definitions.R** - Define 9 agents with instructions
3.  **R/agents/lead_agent_setup.R** - LeadAgent + cross-validation
4.  **R/agents/agent_tools.R** - `run_*_agent()` wrappers
5.  **R/data/data_sources.R** - LLM config, segment definitions
6.  **R/data/financial_metrics.R** - tidyquant data fetching
7.  **R/scoring/tafgs_calculation.R** - TAFGS formula
8.  **reports/top_20_ranking.qmd** - Quarto report template

------------------------------------------------------------------------

## Package Dependencies

``` r
packages <- c(
  "targets", "tarchetypes",           # Pipeline
  "mini007", "ellmer",                # Multi-agent
  "tidyverse", "tidyquant",           # Data
  "httr2",                            # FMP API client
  "quarto", "gt", "ggplot2",          # Reporting
  "jsonlite", "R6", "glue"            # Utilities
)
```

**Environment Variables Required:** - `GOOGLE_API_KEY` - For Google Gemini LLM - `FMP_API_KEY` - For Financial Modeling Prep API (free at https://financialmodelingprep.com)

------------------------------------------------------------------------

## Implementation Phases

### Phase 1: Foundation

-   Update renv with packages
-   Create `R/data/data_sources.R` (LLM config, segments)
-   Create `R/agents/agent_definitions.R` (all 9 agents)
-   Create `R/agents/lead_agent_setup.R`

### Phase 2: Data Layer ✅ **COMPLETE**

**Status:** Completed February 7, 2026. Updated February 23, 2026 (caching, AV backfill, shares outstanding).

**Changes from Original Plan:** - ~~Yahoo Finance via tidyquant~~ → **Financial Modeling Prep API** (Yahoo deprecated financial statements) - Created new `R/data/fmp_client.R` for FMP API integration - Updated `R/data/financial_metrics.R` to use FMP + tidyquant hybrid approach - `R/data/company_universe.R` implemented and tested

**Deliverables:** - ✅ `R/data/fmp_client.R` - Custom FMP API client (stable endpoints + as-reported for shares outstanding) - ✅ `R/data/financial_metrics.R` - Updated for FMP annual data structure - ✅ `R/data/company_universe.R` - Company identification, enrichment, AV backfill with field normalization - ✅ `R/data/financial_cache.R` - Persistent per-ticker RDS caching - ✅ `R/data/alpha_vantage.R` - AV API client with rate limit detection - ✅ Comprehensive test suite in `tests/` - ✅ Data source: FMP API (250 calls/day free tier) + Alpha Vantage fallback (25 calls/day free tier)

**February 23, 2026 Updates:**
- ✅ **Shares outstanding consistency:** Added `fmp_get_shares_outstanding()` fetching `commonStockSharesOutstanding` from FMP `balance-sheet-statement-as-reported` endpoint. Both FMP and AV tickers now use the same field for market cap calculation.
- ✅ **AV field normalization:** AV columns renamed to FMP schema (`totalRevenue` → `revenue`, `fiscalDateEnding` → `fiscalYear`) before downstream processing.
- ✅ **Smart cache eviction:** AV transient failures (rate limits with `api_errors`) are evicted and re-fetched; permanent failures (no coverage, `data_errors` only) are kept cached. FMP errors are always cached (limited coverage, not transient).
- ✅ **AV rate limit early stop:** Pipeline detects AV rate limit on first failed fetch and skips remaining tickers instead of wasting API calls.
- ✅ **AV api_errors preservation:** Fixed `alpha_vantage.R` to preserve `api_errors` in error handler so rate limit detection works downstream.

**Test Results:** - Operating Margin extraction: ✅ Working - Revenue CAGR calculation: ✅ Working - Market Cap calculation: ✅ Working (consistent `commonStockSharesOutstanding` across FMP/AV) - Multi-company batch fetching: ✅ Working - AV backfill with field normalization: ✅ Working (23 companies retained, up from 6)

**Documentation:** See `resources/phase2_completion_report.md` for full details. See `docs/pipeline_reference.md` Stage 3 for caching and normalization details.

### Phase 3: Scoring Engine ✅ **COMPLETE**

**Status:** Completed February 8, 2026

**Progress:** - ✅ `R/scoring/margin_scoring.R` - Complete (4 functions, 271 lines) - `calculate_margin_score()` - Converts margin % to 0-5 score with YoY adjustments - `format_margin_data_for_agent()` - Formats data for agent prompts - `parse_margin_score()` - Extracts JSON from agent responses - `validate_margin_score()` - Validates score range and alignment - ✅ `tests/testthat/test-margin_scoring.R` - Complete (44 tests, comprehensive coverage) - ✅ `R/scoring/moat_scoring.R` - Complete (4 functions, 217 lines) - `format_moat_context()` - Formats company context for agent prompts - `parse_moat_score()` - Extracts 4-dimension moat scores from JSON - `validate_moat_score()` - Validates scores and dimension averaging - `calculate_moat_score()` - Helper for averaging 4 moat dimensions - ✅ `tests/testthat/test-moat_scoring.R` - Complete (42 tests, full coverage) - ✅ `R/scoring/risk_adjustment.R` - Complete (4 functions, 218 lines) - `parse_risk_discount()` - Extracts 3-component risk analysis from JSON - `validate_risk_discount()` - Validates ranges (execution ≤20%, cyclicality/concentration ≤15%, total ≤50%) - `calculate_risk_discount()` - Helper for summing risk components (capped at 50%) - `format_risk_context()` - Formats company context with risk guidance - ✅ `tests/testthat/test-risk_adjustment.R` - Complete (41 tests, comprehensive coverage) - ✅ `R/scoring/growth_forecasting.R` - Complete (4 functions, 240 lines) - `format_growth_data_for_agent()` - Formats historical + AI context for agent prompts - `parse_growth_forecast()` - Extracts base/bull/bear CAGR scenarios from JSON - `validate_growth_forecast()` - Validates scenario ordering (bull\>base\>bear) and ranges - `calculate_blended_cagr()` - AI-weighted CAGR blending formula - ✅ `tests/testthat/test-growth_forecasting.R` - Complete (46 tests, comprehensive coverage) - ✅ `R/scoring/tafgs_calculation.R` - Complete (5 functions, 282 lines) - `calculate_tafgs()` - Core TAFGS formula: (Moat×Margin) × Growth × (1-Risk) - `calculate_company_tafgs()` - Single company with component breakdown - `rank_companies_by_tafgs()` - Rank and assign tiers (Tier 1: ranks 1-5, etc.) - `identify_tafgs_anomalies()` - Flag extreme/inconsistent scores for review - `create_tafgs_summary_table()` - Formatted Top 20 table for reporting - ✅ `tests/testthat/test-tafgs_calculation.R` - Complete (52 tests, comprehensive coverage) - ✅ Update `R/agents/agent_tools.R` wrappers - Complete - Replaced `extract_margin_data()` placeholder with real implementation - Replaced `extract_growth_data()` placeholder with real implementation - Both now integrate with Phase 2 financial_metrics.R functions

**Test Summary:** - Total new tests: 225 (44 margin + 42 moat + 41 risk + 46 growth + 52 TAFGS) - All 5 scoring modules complete with comprehensive test coverage - Integration with existing data layer (Phase 2) verified

**Test Infrastructure Enhancements (February 8, 2026):** - ✅ Created `config.yml` - Project-wide configuration for test behavior - Controls API/LLM test execution to prevent wasting API credits - Default: `run_api_tests: false` (all 29 FMP API tests skipped) - Modes: default, development, ci, integration - ✅ Updated `tests/testthat/setup.R` - Added config loading and helper functions - `should_run_api_tests()` - Replaces manual skip_if checks - `should_run_llm_tests()` - Future-proofing for agent tests - Auto-sources all Phase 3 scoring modules - ✅ Updated test files to use config system - `test-fmp_client.R` - Uses `should_run_api_tests()` - `test-financial_metrics.R` - Uses `should_run_api_tests()` - ✅ Installed `config` package via renv

**Final Test Results:**

```         
✅ FAIL 0 | WARN 5 | SKIP 29 | PASS 579
```

-   Zero failures across all Phase 2 + Phase 3 modules
-   29 API tests properly skipped (no API usage during normal test runs)
-   579 passing tests (120 from Phase 2 + 225 from Phase 3 + 234 from Phase 1/baseline)
-   5 minor warnings (dplyr deprecation `cur_data()` → `pick()`, non-blocking)

**Bug Fixes:** - Fixed growth_forecasting.R sourcing issue (robust multi-path detection) - Fixed moat_scoring.R validation tolerance (floating-point precision with epsilon) - Fixed tafgs_calculation.R deprecation (`cur_data()` → `pick()`) - Fixed test data to use realistic TAFGS values (\<100 for non-anomaly tests)

### Phase 4: Pipeline Integration ✅ **COMPLETE**

**Status:** Completed February 16, 2026

**All 7 pipeline stages wired and functional.** Pipeline flow:

```
Stage 1 (Setup) → Stage 2 (Market Mapping) → Stage 3 (Company Universe)
  → Stage 4 (Scoring) → Stage 5 (Cross-Validation) → Stage 6 (Ranking)
  → Stage 7 (Reporting)
```

**Pipeline targets (15 total):**

```
targets::tar_manifest()
# gemini_llm → all_agents → lead_agent → ai_factory_segments →
# market_mapping → company_universe_raw → company_universe_enriched →
# company_universe_final → all_company_scores → validated_scores →
# all_tafgs_scores → ranked_companies → tafgs_summary →
# anomaly_report → final_report
```

#### What Was Built

**Stage 5 - Cross-Validation (NEW):**
- ✅ `validate_all_company_scores()` in `R/pipeline_helpers.R` - Orchestrates validation for all companies
- ✅ `validated_scores` target added to `_targets.R` between Stage 4 and Stage 6
- ✅ Config-driven: reads `validation_checkpoints`, `validation_max_iterations`, `validation_rescore_on_flag` from `config.yml`
- ✅ `rescore_flagged_agents()` in `R/agents/lead_agent_setup.R` - Re-invokes agents with validation feedback when flagged
- ✅ `run_full_validation()` updated to accept configurable checkpoints and rescore behavior

**Stage 6 - Ranking (FIXED):**
- ✅ Replaced mock data with real score extraction from `validated_scores`
- ✅ Extracts numeric values from list columns (`moat_score$overall_score`, `margin_score$margin_score`, `growth_forecast$base_cagr`, `risk_discount$total_discount`)
- ✅ Handles `total_discount` as percentage (0-50) vs decimal (0-0.50)
- ✅ Filters out companies with missing scores

**Bug Fixes:**
- ✅ Fixed `extract_checkpoint_scores()` - list column unwrapping when `company_scores` is a 1-row tibble (was returning `list(list(...))` instead of `list(...)`)
- ✅ Fixed `calculate_tafgs_preview()` - same list column unwrapping + risk percentage/decimal handling

#### Architecture Decisions

**Market Mapping: Two-Pass (Research + Synthesis)**

The original single Market Mapping Agent (1 LLM call with web search + structured JSON output) triggered an ellmer streaming bug (`AssistantTurn @json must be <list>, not <NULL>`) where `google_tool_web_search()` grounding metadata conflicts with complex nested JSON output in ellmer's stream merger.

**Solution:** Split into two agents with 7 LLM calls total:
- **Market Research Agent** (6 calls): Called once per AI Factory segment. Has `google_tool_web_search()` registered. Outputs plain text research briefs covering TAM, growth drivers, representative companies, and CAGR estimates with cited sources.
- **Market Synthesis Agent** (1 call): Creates its own fresh LLM instance (no web search). Receives all 6 research briefs and structures them into the nested JSON schema. Validates consistency (CAGR ↔ growth outlook, public companies only, sources present).

| Criterion | Single Agent (old) | Two-Pass (new) |
|-----------|-------------------|----------------|
| LLM calls | 1 | 7 (6 research + 1 synthesis) |
| Web search | Yes (causes bug) | Research only (no bug) |
| Output quality | Shallow (all 6 segments in 1 call) | Deeper (focused per-segment research) |
| Structured output | Fragile (web search + JSON) | Robust (separated concerns) |

**Changes made (February 19, 2026):**
- `create_market_mapping_agent()` replaced with `create_market_research_agent()` + `create_market_synthesis_agent()`
- `run_market_mapping_agent()` rewritten for two-pass orchestration (new signature: `research_agent, synthesis_agent, segments`)
- `create_all_agents()` updated: 8 → 9 agents (`market_research` + `market_synthesis` replace `market_mapping`)
- `_targets.R` updated: passes both agents, Stage 2 comments rewritten
- `final_report` target: `$conversation` → `$research_conversation` + `$synthesis_conversation`

**V1 vs V2 Scoring: V1 Chosen (Sequential)**

V2 (LeadAgent orchestration via `pipeline_helpers_v2.R`) was evaluated and dropped. Rationale:

| Criterion | V1 (Sequential) | V2 (LeadAgent) |
|-----------|-----------------|----------------|
| LLM calls/company | 4 | 5-6 (plan + agents + synthesis) |
| Token cost | ~4K in + 2K out | ~8-10K in + 3K out |
| Error isolation | Agent-level (partial success) | All-or-nothing |
| Parsing fragility | 4 small JSONs | 1 large nested JSON |
| Context propagation | None (agents independent) | Theoretically yes, but marginal |

**Key insight:** V2's claimed "context propagation" was illusory — each agent still processes its sub-task independently. The consistency problem V2 was supposed to solve is better addressed by Stage 5 cross-validation, which explicitly checks cross-dimensional consistency with dedicated validation prompts.

**Changes made:**
- Removed `tar_source("R/pipeline_helpers_v2.R")` from `_targets.R`
- Removed `test_company_scores_v2` target from pipeline
- `R/pipeline_helpers_v2.R` retained on disk for reference (not sourced)

#### Cross-Validation Configuration (`config.yml`)

Validation behavior is fully config-driven to control LLM costs:

| Config Profile | Checkpoints | Iterations | Rescore | LLM calls/company |
|----------------|-------------|------------|---------|-------------------|
| `default` | pre_ranking | 1 | no | **1** |
| `development` | pre_ranking | 1 | no | **1** |
| `ci` | pre_ranking | 1 | no | **1** |
| `integration` | all 4 | 2 | yes | **4-12** |
| `production` | all 4 | 2 | yes | **4-12** |

**Config keys:**
- `validation_checkpoints`: list of checkpoints to run (options: `post_moat`, `post_margin`, `post_growth`, `pre_ranking`)
- `validation_max_iterations`: retry attempts per checkpoint (1 = no retry)
- `validation_rescore_on_flag`: when true, re-invokes flagged agents with validation feedback before re-validating

**Rescore flow (when enabled):**
1. Checkpoint flags inconsistency (e.g., "high growth but weak moat")
2. `rescore_flagged_agents()` determines which agents are relevant for that checkpoint
3. For each flagged agent: builds targeted prompt with previous score + validator feedback
4. Agent reconsiders and returns updated JSON
5. Updated scores are re-validated
6. Capped by `max_iterations` to prevent infinite loops

**Test Results:**

```
✅ FAIL 0 | WARN 3 | SKIP 15 | PASS 612
```

#### Remaining Phase 4 Work

- 🟡 **End-to-end pipeline test** on real companies (requires running `tar_make()` with LLM API)
- This is deferred to Phase 6 (Testing) as it requires API credits

### Phase 5: Reporting

-   Create `reports/top_20_ranking.qmd`
-   Implement `R/reporting/*.R`
-   Generate sample output

### Phase 6: Testing

-   Full pipeline run
-   Validate output quality
-   Tune agent prompts

------------------------------------------------------------------------

## Verification

1.  **Unit test agents:** Run each agent with sample company data
2.  **Pipeline test:** `tar_make()` with 3-5 test companies
3.  **Cross-validation test:** Verify LeadAgent routes validation correctly
4.  **Full run:** Complete pipeline with full company universe
5.  **Output validation:** Review Top 20 report for coherence and accuracy

------------------------------------------------------------------------

## Configuration Choices

-   **LLM Provider:** Google Gemini (`chat_google()` from ellmer)
-   **Financial Data:** Financial Modeling Prep API + Alpha Vantage (fallback) + tidyquant
    -   FMP: Income statements, balance sheets, shares outstanding (as-reported), profiles (free tier: 250 calls/day)
    -   Alpha Vantage: Fallback for tickers with incomplete FMP data (free tier: 25 calls/day)
    -   tidyquant: Stock prices (Yahoo Finance - still works)
    -   Persistent file cache in `data/financial_cache/` (per-ticker RDS files)
-   **Scoring Approach:** V1 (Sequential) - each agent called independently
-   **Cross-Validation:** Config-driven via `config.yml` (see Phase 4 section)
-   **HITL Mode:** Yes - pipeline pauses at validation steps for manual review
-   **Config Profiles:** `default`, `development`, `ci`, `integration`, `production` (set via `R_CONFIG_ACTIVE`)

------------------------------------------------------------------------

## LLM Setup (Gemini)

``` r
# R/data/data_sources.R
create_llm_config <- function() {
  list(
    provider = "google",
    model = "gemini-2.5-flash",
    api_key_env = "GOOGLE_API_KEY"
  )
}

# Create LLM for agents
llm <- ellmer::chat_google(
  system_prompt = "...",
  model = "gemini-2.5-flash"
)
```

Requires `GOOGLE_API_KEY` environment variable set.

------------------------------------------------------------------------

## HITL Checkpoints

Pipeline will pause at these stages for manual review:

1.  **After Stage 4 (Scoring)** - Review moat, margin, growth, risk scores
2.  **After Stage 5 (Cross-Validation)** - Review LeadAgent's validated scores

Use `tar_make()` to run incrementally; pipeline resumes from last checkpoint.