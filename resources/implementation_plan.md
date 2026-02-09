# AI Factory Growth Equity Identification - Implementation Plan

## Overview

Build an 8-agent multi-agent system using R to identify, score, and rank public companies positioned for growth from AI Factory buildout.

**Tech Stack:** `targets` + `ellmer` + `mini007` + `tidyverse` + `tidyquant`

------------------------------------------------------------------------

## Project Structure

```         
agentic_network_ai_factory_growth_identification/
├── _targets.R                      # Main pipeline definition
├── R/
│   ├── agents/
│   │   ├── agent_definitions.R     # All 8 agent definitions
│   │   ├── lead_agent_setup.R      # LeadAgent configuration & cross-validation
│   │   └── agent_tools.R           # Agent execution wrappers
│   ├── data/
│   │   ├── data_sources.R          # LLM config, segment definitions
│   │   ├── company_universe.R      # Company identification logic
│   │   └── financial_metrics.R     # tidyquant wrappers for financials
│   ├── scoring/
│   │   ├── moat_scoring.R          # Moat score helpers
│   │   ├── margin_scoring.R        # Operating margin normalization
│   │   ├── growth_forecasting.R    # Growth forecast helpers
│   │   ├── risk_adjustment.R       # Risk discount functions
│   │   └── tafgs_calculation.R     # TAFGS formula & ranking
│   └── reporting/
│       ├── report_generation.R     # Report helpers
│       └── visualization.R         # Charts and tables
├── reports/
│   └── top_20_ranking.qmd          # Quarto template for final output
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

Stage 2: Market Mapping
  └── ai_factory_segments → Market Mapping Agent → market_mapping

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
| Market Mapping | Maps AI Factory spend across 5 segments | Market analysis JSON |
| Company Ingestion | Identifies public companies with AI Factory exposure | Company universe tibble |
| Moat Analysis | Scores moat 0-5 (lock-in, ecosystem, switching costs, scarcity) | Score + narrative |
| Margin Analysis | Normalizes operating margin to 0-5 score | Score + trend analysis |
| Growth Forecast | Projects 3-year AI-driven CAGR | CAGR + scenarios |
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
2.  **R/agents/agent_definitions.R** - Define 8 agents with instructions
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
-   Create `R/agents/agent_definitions.R` (all 8 agents)
-   Create `R/agents/lead_agent_setup.R`

### Phase 2: Data Layer ✅ **COMPLETE**

**Status:** Completed February 7, 2026

**Changes from Original Plan:** - ~~Yahoo Finance via tidyquant~~ → **Financial Modeling Prep API** (Yahoo deprecated financial statements) - Created new `R/data/fmp_client.R` for FMP API integration - Updated `R/data/financial_metrics.R` to use FMP + tidyquant hybrid approach - `R/data/company_universe.R` implemented and tested

**Deliverables:** - ✅ `R/data/fmp_client.R` - Custom FMP API client (stable endpoints) - ✅ `R/data/financial_metrics.R` - Updated for FMP annual data structure - ✅ `R/data/company_universe.R` - Company identification and enrichment - ✅ Comprehensive test suite in `tests/` - ✅ Data source: FMP API (250 calls/day free tier, sufficient for 30-50 companies)

**Test Results:** - Operating Margin extraction: ✅ Working - Revenue CAGR calculation: ✅ Working - Market Cap calculation: ✅ Working - Multi-company batch fetching: ✅ Working

**Documentation:** See `resources/phase2_completion_report.md` for full details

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

### Phase 4: Pipeline Integration

-   Complete `_targets.R` with all stages
-   Implement cross-validation in lead_agent_setup.R
-   Test pipeline with small company subset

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
-   **Financial Data:** Financial Modeling Prep API + tidyquant
    -   FMP: Income statements, balance sheets (free tier: 250 calls/day)
    -   tidyquant: Stock prices (Yahoo Finance - still works)
    -   ~~Note: Yahoo Finance financial statements deprecated as of 2026~~
-   **HITL Mode:** Yes - pipeline pauses at validation steps for manual review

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