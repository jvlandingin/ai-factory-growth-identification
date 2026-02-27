# AI Factory Growth Equity Identification — Project Documentation

> A multi-agent system for systematically identifying, scoring, and ranking public companies positioned for superior equity growth driven by the global build-out of AI Factories and hyperscale data centers.

------------------------------------------------------------------------

## Table of Contents

1.  [Introduction](#1-introduction)
2.  [Project Objective](#2-project-objective)
3.  [System Architecture](#3-system-architecture)
4.  [Technology Stack](#4-technology-stack)
5.  [Pipeline Overview (7 Stages)](#5-pipeline-overview-7-stages)
6.  [Agent Architecture](#6-agent-architecture)
7.  [Scoring Methodology (TAFGS)](#7-scoring-methodology-tafgs)
8.  [Data Sources and Financial Infrastructure](#8-data-sources-and-financial-infrastructure)
9.  [Cross-Validation Framework](#9-cross-validation-framework)
10. [Reporting and Output](#10-reporting-and-output)
11. [Configuration and Environment](#11-configuration-and-environment)
12. [File Organization](#12-file-organization)
13. [Running the Pipeline](#13-running-the-pipeline)
14. [Design Decisions and Trade-offs](#14-design-decisions-and-trade-offs)
15. [Academic and Industry Frameworks](#15-academic-and-industry-frameworks)
16. [Limitations and Scope](#16-limitations-and-scope)

------------------------------------------------------------------------

## 1. Introduction

This project implements the research objective defined in [`docs/project_goal.md`](project_goal.md): to design and deploy a Deep Research Agentic Network capable of identifying public companies best positioned to achieve superior equity growth over the next 3 years (2026–2029), driven by the global build-out of AI Factories and hyperscale data centers.

The system is implemented as a reproducible R pipeline using the `targets` framework, with 10 specialized LLM agents orchestrated through a multi-agent architecture. It produces an ordered **Top 20 Growth Ranking** based on a composite **Total AI Factory Growth Score (TAFGS)**.

For the complete pipeline target-by-target reference, see [`docs/pipeline_reference.md`](pipeline_reference.md).

------------------------------------------------------------------------

## 2. Project Objective

The project goal (Section 1 of [`project_goal.md`](project_goal.md)) defines six core capabilities:

| \# | Capability | Implementation |
|------------------|-----------------------|--------------------------------|
| 1 | Map the AI Factory capital stack | Stage 2: Market Mapping — 5 segments with TAM, CAGR, growth drivers |
| 2 | Identify public companies with direct revenue exposure | Stage 3: Company Universe — Company Ingestion Agent + FMP/AV enrichment |
| 3 | Quantify economic moat / differentiation | Stage 4: Moat Agent — Morningstar 5-Source Taxonomy applied to AI Factory context |
| 4 | Evaluate operating leverage and margin quality | Stage 4: Margin Agent — Operating margin normalized to 0–5 scale with trend analysis |
| 5 | Forecast 3-year growth driven by AI Factory demand | Stage 4: Growth Agent — Base/bull/bear CAGR scenarios with AI exposure weighting |
| 6 | Produce Top 20 Growth Ranking | Stage 6: Ranking — TAFGS formula applied, tiers assigned, anomalies flagged |

Each capability maps directly to one or more pipeline stages and their associated agents, fulfilling the project goal's modular agent design (Section 4).

------------------------------------------------------------------------

## 3. System Architecture

### High-Level Flow

```         
┌─────────────────────────────────────────────────────────────────────┐
│                         targets Pipeline                            │
│                                                                     │
│  ┌──────────┐   ┌──────────┐   ┌──────────┐   ┌──────────┐          │
│  │  Stage 1 │──▶│  Stage 2 │──▶│  Stage 3 │──▶│  Stage 4 │          │
│  │  Setup   │   │  Market  │   │  Company │   │ Scoring  │          │
│  │          │   │  Mapping │   │ Universe │   │ (4 dims) │          │
│  └──────────┘   └──────────┘   └──────────┘   └──────────┘          │
│                                                       │             │
│                                                       ▼             │
│  ┌──────────┐   ┌──────────┐   ┌──────────────────────┐             │
│  │  Stage 7 │◀──│  Stage 6 │◀──│      Stage 5         │             │
│  │ Reporting│   │ Ranking  │   │  Cross-Validation    │             │
│  │          │   │          │   │  (Critic + Lead)     │             │
│  └──────────┘   └──────────┘   └──────────────────────┘             │
│                                                                     │
│  Output: Self-contained HTML report with Top 20 ranking,            │
│          LLM narratives, charts, and scoring tables                 │
└─────────────────────────────────────────────────────────────────────┘
```

### Multi-Agent Layer

The pipeline delegates analytical reasoning to 10 specialized agents built on the `mini007` R6 framework, coordinated by a LeadAgent orchestrator:

```         
                        ┌───────────────┐
                        │  LeadAgent    │
                        │ (Orchestrator)│
                        └──────┬────────┘
                               │
        ┌──────────────────────┼──────────────────────┐
        │                      │                      │
   ┌────▼────┐           ┌────▼────┐           ┌────▼────┐
   │ Market  │           │ Scoring │           │ Quality │
   │ Agents  │           │ Agents  │           │ Agents  │
   ├─────────┤           ├─────────┤           ├─────────┤
   │Research │           │  Moat   │           │ Critic  │
   │Synthesis│           │ Margin  │           │ Report  │
   │Ingestion│           │ Growth  │           │ Ranking │
   └─────────┘           │  Risk   │           └─────────┘
                         └─────────┘
```

------------------------------------------------------------------------

## 4. Technology Stack

| Layer | Technology | Role |
|---------------------|---------------------------------|------------------|
| Pipeline Orchestration | `targets` + `tarchetypes` | DAG-based pipeline with dependency tracking, caching, and incremental execution |
| LLM Interface | `ellmer` | R interface to Google Gemini (chat, structured output, tool registration) |
| Multi-Agent Framework | `mini007` | R6-based Agent/LeadAgent classes with tool delegation and budget tracking |
| LLM Provider | Google Gemini (`gemini-2.5-flash`) | Reasoning, web search grounding, structured JSON extraction |
| Data Manipulation | `tidyverse` (dplyr, purrr, tidyr, stringr) | Tibble-based data wrangling throughout the pipeline |
| Financial Data | `tidyquant` (Yahoo Finance), `httr2` (FMP, AV APIs) | Stock prices, income statements, balance sheets, company profiles |
| Reporting | Quarto (`.qmd` → HTML) | Self-contained HTML report with ggplot2 charts, kable tables, LLM narratives |
| Configuration | `config` (YAML) | Environment-specific settings (default, development, CI, integration, production) |
| Dependency Management | `renv` | Lockfile-based reproducible R package environment |

### Required Environment Variables

| Variable | Service | Purpose |
|--------------------------|-----------------------|-----------------------|
| `GOOGLE_API_KEY` | Google AI Studio | Gemini LLM access for all 10 agents |
| `FMP_API_KEY` | Financial Modeling Prep | Primary source for financial statements (250 calls/day free) |
| `AV_API_KEY` | Alpha Vantage | Fallback source for incomplete FMP tickers (25 calls/day free) |

------------------------------------------------------------------------

## 5. Pipeline Overview (7 Stages)

The pipeline is defined in [`_targets.R`](../_targets.R) and consists of 19 primary targets across 7 sequential stages. Each stage is documented in detail in [`docs/pipeline_reference.md`](pipeline_reference.md).

### Stage 1: Setup

**Purpose:** Initialize the LLM provider and multi-agent system.

**Targets (13):** `gemini_llm`, 10 individual agent targets, `lead_agent`, `scoring_llm`

-   Creates a Google Gemini LLM instance via `ellmer::chat_google_gemini()` with temperature 0.2 and 16,384 max tokens
-   Instantiates 10 specialized agents, each with domain-specific system prompts
-   Creates a LeadAgent orchestrator that coordinates cross-validation
-   Creates a separate clean `scoring_llm` (no web search, 32K tokens) for structured output extraction

**Key design note:** All agents except Market Synthesis share the same `gemini_llm` R6 object. Due to R6 reference semantics, `llm$register_tool()` mutates in place — `google_tool_web_search()` registered on the shared LLM is available to all agents. Market Synthesis creates its own fresh LLM instance because complex structured JSON output conflicts with web search grounding metadata.

### Stage 2: Market Mapping

**Purpose:** Decompose the AI Factory ecosystem into investable segments with web-grounded market data.

**Targets (2):** `ai_factory_segments`, `market_mapping`

The AI Factory value chain is decomposed into 5 segments derived from Stargate reference data (\$68.4B total):

| Segment                    | TAM Share | Stargate Cost |
|----------------------------|-----------|---------------|
| Compute / Servers          | 71.2%     | \$48,750M     |
| Networking                 | 12.3%     | \$8,385M      |
| Power Infrastructure       | 9.7%      | \$6,630M      |
| Cooling Systems            | 3.1%      | \$2,145M      |
| Engineering & Construction | 3.7%      | \$2,535M      |

**Two-pass architecture** works around an ellmer streaming bug where `google_tool_web_search()` grounding metadata conflicts with complex structured JSON output:

1.  **Pass 1 — Research (5 LLM calls):** Market Research Agent called once per segment with web search to gather current analyst reports, TAM estimates, growth drivers, and CAGR forecasts. Outputs plain text briefs.
2.  **Pass 2 — Synthesis (1 LLM call):** Market Synthesis Agent (own fresh LLM, no web search) structures all 5 research briefs into nested JSON with TAM, growth drivers, and CAGR per segment.

### Stage 3: Company Universe

**Purpose:** Identify eligible public companies and enrich with financial fundamentals.

**Targets (4):** `company_universe_raw`, `company_universe_enriched`, `company_universe_backfilled`, `company_universe_final`

1.  **Company Ingestion Agent** (1 LLM call) receives market mapping context and uses web search to identify 30–50 publicly traded companies with meaningful AI Factory revenue exposure
2.  **FMP Enrichment** fetches 3 years of financial data (income statement, balance sheet, shares outstanding, company profile) with persistent file-based caching
3.  **Alpha Vantage Backfill** fills gaps for tickers with incomplete FMP data, with field normalization to match FMP schema
4.  **Quality Filter** retains only companies with complete financial data and minimum \$500M market cap

### Stage 4: Scoring

**Purpose:** Run 4 specialized agents to score each company on key dimensions.

**Targets (5):** `moat_scores`, `margin_scores`, `growth_scores`, `risk_scores`, `all_company_scores`

Each company is scored sequentially by 4 independent agents using a **two-pass scoring architecture** (agent reasoning with web search → structured JSON extraction on clean LLM):

| Agent | Dimension | Scale | Measures |
|-----------------|--------------------|-----------------|------------------|
| Moat Agent | Competitive moat | 0–5 | Lock-in, ecosystem dominance, IP & standards, supply chain scarcity |
| Margin Agent | Operating margin | 0–5 | Margin level + trend, AI Factory attribution assessment |
| Growth Agent | Revenue growth | CAGR % | 3Y forecast (base/bull/bear) with AI exposure weighting |
| Risk Agent | Risk discount | 0–50% | Execution (0–20%) + cyclicality (0–15%) + concentration (0–15%) |

For a universe of \~50 companies, scoring takes approximately 25–50 minutes (4 agents × 10–15 seconds each per company). Errors are handled gracefully with `scoring_status` tracking.

### Stage 5: Cross-Validation

**Purpose:** Validate logical consistency across scoring dimensions.

**Targets (1):** `validated_scores`

The CriticAgent reviews score combinations across 4 checkpoints, and the LeadAgent orchestrates re-scoring when flagged:

| Checkpoint | Agents Reviewed | Validation Question |
|------------------|-------------------------|-----------------------------|
| `post_moat` | Moat + Growth | Do moat advantages support growth assumptions? |
| `post_margin` | Margin + Moat | Does margin align with pricing power claims? |
| `post_growth` | Growth + Risk | Are growth risks captured in risk adjustments? |
| `pre_ranking` | All 4 | Any logical inconsistencies across all dimensions? |

When `rescore_on_flag` is enabled (integration/production configs), flagged companies are re-scored with targeted validation feedback, providing financial anchor blocks from FMP data to prevent web re-derivation.

### Stage 6: Ranking

**Purpose:** Calculate TAFGS and rank all companies.

**Targets (4):** `all_tafgs_scores`, `ranked_companies`, `tafgs_summary`, `anomaly_report`

Applies the TAFGS formula (see [Section 7](#7-scoring-methodology-tafgs)), sorts by score descending, assigns tiers:

| Tier | Ranks | Description |
|------------------|-------------------|-----------------------------------|
| Tier 1 | 1–5 | Top investment candidates — receive full narrative profiles |
| Tier 2 | 6–10 | Strong candidates — included in summary table |
| Tier 3 | 11–20 | Watchlist candidates — included in summary table |
| Outside Top 20 | 21+ | Tracked but not highlighted in the report |

An anomaly detection pass flags extreme or inconsistent scores (e.g., TAFGS \> 100, high growth + low moat, strong moat + compressing margins) for human review.

### Stage 7: Reporting

**Purpose:** Generate LLM narrative sections and render a hybrid Quarto report.

**Targets (3):** `final_report`, `report_narratives`, `ai_factory_report`

1.  **`final_report`** packages all pipeline outputs into a structured R list — acts as a Human-In-The-Loop (HITL) checkpoint before LLM reporting calls
2.  **`report_narratives`** invokes a fresh isolated ReportAgent (no web search) for 6 targeted LLM calls: 1 executive summary + 5 Tier 1 company profiles. Data serialized to RDS for the Quarto template
3.  **`ai_factory_report`** renders `reports/ai_factory_report.qmd` into a self-contained HTML report combining: executive summary (LLM), methodology, Top 20 ranking table, Tier 1 profiles (LLM), portfolio analysis charts (ggplot2), and appendices

------------------------------------------------------------------------

## 6. Agent Architecture

### Agent Inventory

The project goal (Section 4) defines 8 modular agents. The implementation extends this to 10 agents plus an orchestrator, adding a Market Synthesis Agent (to handle the two-pass architecture) and a Critic Agent (for cross-validation quality control).

| Agent | Defined In | Project Goal Mapping | LLM Calls |
|----------------|----------------|------------------------|----------------|
| Market Research Agent | `R/agents/agent_definitions.R` | Market Mapping Agent (Section 4) | 5 (one per segment) |
| Market Synthesis Agent | `R/agents/agent_definitions.R` | *Added* — Structures research into JSON | 1 |
| Company Ingestion Agent | `R/agents/agent_definitions.R` | Company Ingestion Agent (Section 4) | 1 |
| Moat Agent | `R/agents/agent_definitions.R` | Moat Analysis Agent (Section 4) | 1 per company |
| Margin Agent | `R/agents/agent_definitions.R` | Margin Analysis Agent (Section 4) | 1 per company |
| Growth Agent | `R/agents/agent_definitions.R` | Growth Forecast Agent (Section 4) | 1 per company |
| Risk Agent | `R/agents/agent_definitions.R` | Risk Adjustment Agent (Section 4) | 1 per company |
| Ranking Agent | `R/agents/agent_definitions.R` | Ranking Agent (Section 4) | 0 (deterministic) |
| Report Agent | `R/agents/agent_definitions.R` | Report Agent (Section 4) | 6 (summary + 5 profiles) |
| Critic Agent | `R/agents/agent_definitions.R` | *Added* — Cross-validation review | 1–4 per company |
| LeadAgent | `R/agents/lead_agent_setup.R` | Implied by "cross-validate assumptions" | Orchestration only |

### Agent Interaction Model

Per the `mini007` framework, the LeadAgent acts as a pure orchestrator with **no domain-specific instructions**. It receives complex prompts, generates execution plans via `generate_plan()`, and delegates to registered specialist agents. Cross-validation flows through the LeadAgent — agents do not communicate peer-to-peer.

```         
User/Pipeline → LeadAgent → [plan] → Specialist Agent → [result] → LeadAgent → [synthesis]
```

### Two-Pass Scoring Architecture

All 4 scoring agents use a two-pass architecture implemented in `extract_structured()` (`R/agents/agent_tools.R`):

1.  **Pass 1 (Reasoning):** Agent invoked with company context via `agent$invoke()`. Web search enabled. Returns prose reasoning with embedded analysis.
2.  **Pass 2 (Extraction):** Agent's prose response fed to `scoring_llm` (clean LLM, no web search, 32K tokens) via `chat$chat_structured()` with typed output specification. Returns validated JSON.

This separation is necessary because ellmer's `google_tool_web_search()` grounding metadata conflicts with structured JSON output in the streaming layer, causing `AssistantTurn @json must be <list>, not <NULL>` errors.

### Type Specifications

Each scoring dimension has a formal type specification in `R/agents/agent_tools.R`:

-   **`moat_type_spec()`** — `lock_in`, `ecosystem`, `switching_costs`, `scarcity`, `overall_score`, `narrative`, `key_risks`
-   **`margin_type_spec()`** — `current_margin_pct`, `yoy_change_bps`, `margin_score`, `trend_assessment`, `narrative`
-   **`growth_type_spec()`** — `historical_cagr`, `ai_exposure_pct`, `base_cagr`, `bull_cagr`, `bear_cagr`, `narrative`, `key_risks`
-   **`risk_type_spec()`** — `execution_risk_pct`, `cyclicality_risk_pct`, `concentration_risk_pct`, `total_discount`, `narrative`, `mitigating_factors`

------------------------------------------------------------------------

## 7. Scoring Methodology (TAFGS)

### Formula

From the project goal (Section 2), the Total AI Factory Growth Score:

```         
TAFGS = (Moat Score × Margin Score) × Growth CAGR × (1 - Risk Discount)
```

**Design extension:** The original project goal defines the formula as `(Moat × Margin) × Growth` without an explicit risk term. The implementation extends this by incorporating risk as a multiplicative discount `(1 - Risk Discount)`. The rationale: the project goal describes risk adjustments as a scoring dimension (Section 3.2) and dedicates a Risk Adjustment Agent to it (Section 4), but does not integrate risk into the formula expression. Without this term, two companies with identical moat, margin, and growth would be ranked equally regardless of risk profile — the Risk Agent's output would be informational only and not affect the ranking.

### Component Definitions

#### Moat Score (0–5)

Average of 4 AI Factory-specific dimensions, grounded in the Morningstar 5-Source Taxonomy:

| Dimension | What It Measures | Example |
|----------------------|--------------------------------|------------------|
| AI Factory Architectural Lock-In | Switching costs, proprietary ecosystems | CUDA ecosystem lock-in |
| AI Factory Ecosystem Dominance | Design wins, reference architectures | NVIDIA AI Enterprise platform |
| AI Factory IP & Standards Influence | Patents, standard-setting bodies | 800G Ethernet standards |
| AI Factory Supply Chain Bottleneck | Sole-source position, scarcity | CoWoS advanced packaging |

Optional **Buffett durability adjustment**: −0.5 if the AI Factory moat is likely to erode within 5 years.

Quantitative signals extracted from financial data (`extract_moat_signals()` in `R/data/financial_metrics.R`): - Gross margin % (pricing power proxy) - Gross margin trend (Expanding / Stable / Compressing, ±200bps threshold) - R&D % of revenue (intangible asset investment)

#### Margin Score (0–5)

Normalized from operating margin percentage per the project goal (Section 2):

| Operating Margin | Score |
|------------------|-------|
| ≥ 40%            | 5     |
| 30–40%           | 4     |
| 20–30%           | 3     |
| 10–20%           | 2     |
| 5–10%            | 1     |
| \< 5%            | 0     |

**Momentum adjustment** (±0.5): - +0.5 if year-over-year margin expansion exceeds +300 basis points - −0.5 if year-over-year margin compression exceeds −300 basis points

The Margin Agent also assesses whether margin strength is driven by AI Factory demand (pricing power, supply scarcity, AI mix shift) versus unrelated factors.

#### Growth CAGR (3-Year Forecast %)

The Growth Agent projects AI-driven revenue CAGR (2026–2029) using the 4 growth drivers from the project goal (Section 2):

1.  AI Factory capex exposure
2.  Order backlog growth
3.  Hyperscaler / sovereign AI commitments
4.  Product cycle timing (800G networking, liquid cooling, next-gen AI servers)

Three scenarios are produced (bull \> base \> bear), with the **base case** used as the TAFGS input. The agent also estimates AI exposure percentage to weight AI-driven growth versus legacy business growth.

#### Risk Discount (0–50%)

Sum of 3 risk components, each with a defined range:

| Risk Component | Range | What It Measures |
|--------------------------|------------------|-----------------------------|
| Execution Risk | 0–20% | AI Factory product roadmap delivery, management quality |
| Cyclicality Risk | 0–15% | Sensitivity to hyperscaler CapEx cycles |
| Concentration Risk | 0–15% | Customer, product, or geographic concentration in AI Factory business |

Total discount is capped at 50%.

### Score Interpretation

| TAFGS Range | Interpretation |
|----------------------------------|--------------------------------------|
| \> 100 | Likely score inflation — flagged as anomaly |
| 60–100 | Exceptional — dominant AI Factory position with strong execution |
| 30–60 | Strong — meaningful AI Factory exposure with solid fundamentals |
| 10–30 | Average — moderate AI Factory participation |
| \< 5 | Likely score deflation — flagged as anomaly |

------------------------------------------------------------------------

## 8. Data Sources and Financial Infrastructure

### External APIs

| Source | Endpoint | Purpose | Rate Limit | Cache Strategy |
|---------------|---------------|---------------|---------------|---------------|
| FMP (Financial Modeling Prep) | Income statement, balance sheet (stable), shares outstanding (as-reported), profile | Primary financials | 250 calls/day (free) | Permanent per-ticker RDS |
| Alpha Vantage | INCOME_STATEMENT, BALANCE_SHEET | Backfill for incomplete FMP tickers | 25 calls/day (free) | Permanent except transient failures |
| tidyquant (Yahoo Finance) | Stock prices | Market cap calculation | No strict limit | Not cached (real-time) |
| Google Gemini | LLM inference + web search grounding | Agent reasoning, structured extraction | API key-based | Not cached |

### Persistent File Cache

Per-ticker RDS files in `data/financial_cache/` accumulate across pipeline runs:

-   **Key format:** `{source}_{ticker}.rds` (e.g., `fmp_NVDA.rds`, `av_DELL.rds`)
-   **FMP cache:** Permanent. FMP errors indicate genuine lack of coverage, not transient failures. Exception: cached entries missing `shares_outstanding` are backfilled automatically on the next run.
-   **AV cache:** Transient failures (rate limits, auth errors) are evicted and re-fetched. Entries with `data_errors` only (no `api_errors`) are treated as permanent "no coverage."
-   **AV rate limit early stop:** If the first AV fetch in a run returns a rate limit error, remaining tickers are skipped. Daily limit: 12 tickers per run (24 API calls).

### Market Cap Calculation

Consistent across both data sources using `commonStockSharesOutstanding`:

1.  `shares_outstanding$commonStockSharesOutstanding` × latest stock price
2.  `balance_sheet$commonStockSharesOutstanding` × latest stock price
3.  `income_statement$weightedAverageShsOut` × latest stock price
4.  `profile$marketCap` / 1e9 (direct, no stock price multiplication)

### AV → FMP Field Normalization

Alpha Vantage and FMP use different column names. Normalization in `av_normalize_income_statement()` ensures a consistent schema:

| FMP Column | Alpha Vantage Column |
|-------------------------|-----------------------------------------------|
| `revenue` | `totalRevenue` |
| `costAndExpenses` | `costofGoodsAndServicesSold` |
| `sellingGeneralAndAdministrativeExpenses` | `sellingGeneralAndAdministrative` |
| `researchAndDevelopmentExpenses` | `researchAndDevelopment` |
| `operatingIncome` | `operatingIncome` (same) |
| `grossProfit` | `grossProfit` (same) |

Additionally, `fiscalYear` is derived from `fiscalDateEnding` (year extraction).

------------------------------------------------------------------------

## 9. Cross-Validation Framework

### Architecture

Cross-validation uses a two-role design:

-   **CriticAgent** — Performs the actual validation. Receives score summaries and evaluates consistency across dimensions, checking for red flags and logical contradictions.
-   **LeadAgent** — Orchestrates the flow. When `rescore_on_flag` is enabled and CriticAgent flags an inconsistency, LeadAgent coordinates re-invocation of the relevant scoring agents with validation feedback.

### Validation Checkpoints

| Checkpoint | Agents Compared | Example Red Flag |
|------------------|--------------------------|----------------------------|
| `post_moat` | Moat + Growth | High growth forecast but weak moat (no defensibility to sustain growth) |
| `post_margin` | Margin + Moat | Strong moat claimed but declining margins (moat not translating to pricing power) |
| `post_growth` | Growth + Risk | Aggressive growth but minimal risk discount (unbalanced optimism) |
| `pre_ranking` | All 4 dimensions | TAFGS preview calculation to catch formula-level inconsistencies |

### Re-scoring Flow

When enabled (`validation_rescore_on_flag: true`):

```         
Checkpoint flags inconsistency
    → rescore_flagged_agents() re-invokes relevant agents with validation feedback
    → Financial anchor blocks (FMP data) provided to prevent web re-derivation
    → Updated scores re-validated
    → Capped by max_iterations (default: 2)
```

### Configuration Profiles

| Profile     | Checkpoints   | Max Iterations | Rescore | LLM Calls/Company |
|-------------|---------------|----------------|---------|-------------------|
| default     | `pre_ranking` | 1              | No      | 1                 |
| development | 3 unique      | 1              | No      | 3                 |
| CI          | `pre_ranking` | 1              | No      | 1                 |
| integration | All 4         | 2              | Yes     | 4–12              |
| production  | All 4         | 2              | Yes     | 4–12              |

------------------------------------------------------------------------

## 10. Reporting and Output

### Report Structure

The final output is a self-contained HTML report rendered from `reports/ai_factory_report.qmd`:

| Section | Source | LLM? |
|----------------------------|-------------------------|-------------------|
| Executive Summary | ReportAgent narrative | Yes |
| Methodology | Static Quarto template (TAFGS formula, component definitions) | No |
| Top 20 Ranking Table | `tafgs_summary` target, formatted with kable | No |
| Tier 1 Company Profiles (×5) | ReportAgent narrative per company | Yes |
| Tier 2/3 Summary Table | `ranked_companies` target | No |
| Portfolio Analysis | ggplot2 charts (segment distribution, score scatter, tier composition) | No |
| Appendix | Full scoring table, anomaly flags, segment definitions, glossary | No |

### Isolated Reporting LLM

The Stage 1 `report_agent` target (which shares the web-search-enabled `gemini_llm`) is **not used** in Stage 7. Instead, `report_narratives` creates a fresh LLM via `create_report_llm()` with no web search registered. This ensures narrative output is reproducible and grounded entirely in the data collected in Stages 2–4.

### Data Serialization

All pipeline data + narratives are serialized to `reports/report_data/report_data_{date}.rds` (gitignored). The Quarto template reads this RDS file via params, decoupling data generation from rendering.

------------------------------------------------------------------------

## 11. Configuration and Environment

### config.yml

Environment-specific settings are managed via the `config` R package:

``` yaml
default:
  run_api_tests: false
  fmp_rate_limit_rpm: 300
  fmp_cache_ttl_hours: 24
  run_llm_tests: false
  validation_checkpoints: [pre_ranking]
  validation_max_iterations: 1
  validation_rescore_on_flag: false

production:
  validation_checkpoints: [post_moat, post_margin, post_growth, pre_ranking]
  validation_max_iterations: 2
  validation_rescore_on_flag: true
```

Activate a specific profile by setting `R_CONFIG_ACTIVE`:

``` bash
export R_CONFIG_ACTIVE=production
```

### LLM Configuration

Centralized in `create_llm_config()` (`R/data/data_sources.R`):

| Parameter | Value | Notes |
|-------------------------------|---------------------|---------------------|
| Provider | Google Gemini | Via `ellmer::chat_google_gemini()` |
| Model | `gemini-2.5-flash` | Balanced cost/quality for agent workloads |
| Temperature | 0 | Low temperature for consistent, analytical outputs |
| Max Tokens | 16,384 (agents), 32,768 (scoring extraction) | Higher limit for structured JSON extraction |

------------------------------------------------------------------------

## 12. File Organization

```         
.
├── _targets.R                          # Pipeline definition (7 stages, 19 targets)
├── config.yml                          # Environment-specific settings
├── run_pipeline.sh                     # Shell script: export config + run pipeline
├── .Rprofile                           # Activates renv environment
├── renv.lock                           # Dependency lockfile
├── CLAUDE.md                           # AI assistant project instructions
│
├── R/
│   ├── agents/
│   │   ├── agent_definitions.R         # 10 agent system prompts and constructors
│   │   ├── agent_tools.R              # Execution wrappers, type specs, JSON extraction
│   │   └── lead_agent_setup.R         # LeadAgent orchestrator, cross-validation logic
│   ├── data/
│   │   ├── data_sources.R             # LLM config, segment definitions, validation rules
│   │   ├── financial_cache.R          # File-based RDS cache (read/write/list)
│   │   ├── fmp_client.R              # Financial Modeling Prep API client
│   │   ├── alpha_vantage.R           # Alpha Vantage API client + field normalization
│   │   ├── company_universe.R        # Company identification, enrichment, filtering
│   │   └── financial_metrics.R       # Financial data fetching + metric extraction
│   ├── scoring/
│   │   ├── moat_scoring.R            # Moat dimension parsing, validation, calculation
│   │   ├── margin_scoring.R          # Margin score calculation with momentum adjustment
│   │   ├── growth_forecasting.R      # Growth forecast parsing, scenario analysis
│   │   ├── risk_adjustment.R         # Risk discount parsing, component validation
│   │   └── tafgs_calculation.R       # TAFGS formula, ranking, tier assignment, anomalies
│   ├── reporting/
│   │   └── report_agent_runner.R     # Report LLM, narrative generation, data packaging
│   └── pipeline_helpers.R            # Segment normalization, agent creation helpers
│
├── data/
│   └── financial_cache/               # Persistent per-ticker RDS files (gitignored)
│
├── reports/
│   ├── ai_factory_report.qmd         # Quarto template for HTML report
│   └── report_data/                   # Serialized report data RDS files (gitignored)
│
├── resources/
│   ├── economics_references/
│   │   └── moat_frameworks_reference.md  # Porter, Buffett, Morningstar, Dorsey frameworks
│   ├── planning/                      # Implementation plans
│   └── completion_reports/            # Phase completion summaries
│
├── docs/
│   ├── project_goal.md               # Original project objective and requirements
│   ├── pipeline_reference.md         # Target-by-target pipeline documentation
│   └── project_documentation.md      # This document
│
├── tests/                             # Test suite
└── scripts/
    └── development.R                  # Development/debugging helpers
```

------------------------------------------------------------------------

## 13. Running the Pipeline

### Prerequisites

1.  R (≥ 4.1) with renv activated (automatic via `.Rprofile`)
2.  Environment variables set: `GOOGLE_API_KEY`, `FMP_API_KEY`, `AV_API_KEY`
3.  Dependencies installed via `renv::restore()`

### Commands

``` bash
# Full pipeline (all 7 stages)
Rscript -e "targets::tar_make()"

# Production mode with full cross-validation
export R_CONFIG_ACTIVE=production
Rscript -e "targets::tar_make()"

# Or use the convenience script
bash run_pipeline.sh

# Run up to a specific target
Rscript -e "targets::tar_make(names = company_universe_final)"

# Visualize the pipeline DAG
Rscript -e "targets::tar_visnetwork()"

# Check pipeline status
Rscript -e "targets::tar_progress()"

# Invalidate and rerun a specific target
Rscript -e "targets::tar_invalidate(market_mapping); targets::tar_make()"
```

### Expected Runtime

| Stage            | Approximate Duration | Primary Cost Driver              |
|------------------|----------------------|----------------------------------|
| Setup            | \< 1 minute          | LLM initialization               |
| Market Mapping   | 2–5 minutes          | 6 LLM calls with web search      |
| Company Universe | 5–15 minutes         | FMP/AV API calls (rate limited)  |
| Scoring          | 25–50 minutes        | 4 LLM calls × \~50 companies     |
| Cross-Validation | 5–30 minutes         | 1–4 checkpoints × \~50 companies |
| Ranking          | \< 1 minute          | Deterministic computation        |
| Reporting        | 3–5 minutes          | 6 LLM calls + Quarto rendering   |

**Total:** \~40–100 minutes for a full run, depending on universe size and config profile.

### Incremental Execution

The `targets` framework caches all intermediate results. If upstream targets haven't changed, downstream targets are skipped. This means:

-   Re-running after a scoring change only re-executes Stages 4–7
-   Financial cache persists across runs, avoiding redundant API calls
-   Agent outputs are cached — unchanged companies are not re-scored

------------------------------------------------------------------------

## 14. Design Decisions and Trade-offs

### Two-Pass Architecture (Reasoning + Extraction)

**Decision:** Separate web-search-enabled reasoning from structured JSON extraction using two LLM calls per scoring action.

**Trade-off:** Doubles LLM call count for scoring, but eliminates the ellmer streaming bug where `google_tool_web_search()` grounding metadata corrupts structured output. The alternative — disabling web search for scoring agents — would remove access to current market data during analysis.

### Risk Discount in TAFGS Formula

**Decision:** Extend the project goal's formula `(Moat × Margin) × Growth` to `(Moat × Margin) × Growth × (1 - Risk)`.

**Trade-off:** Deviates from the literal formula in the project goal (Section 2), but fulfills the goal's intent: the project goal defines a Risk Adjustment Agent (Section 4) and lists risk adjustments as a scoring dimension (Section 3.2). Without integration into the formula, risk scores would be informational only and would not differentiate otherwise identical companies.

### Sequential vs. Parallel Scoring

**Decision:** Score companies sequentially, not in parallel.

**Trade-off:** Slower (\~30–60 seconds per company), but respects Google Gemini API rate limits and avoids race conditions on the shared `gemini_llm` R6 object (which mutates in place).

### Shared LLM Object

**Decision:** All agents except Market Synthesis share a single `gemini_llm` R6 object.

**Trade-off:** Resource efficient (single connection), but `register_tool()` mutations affect all agents. This is acceptable because all agents benefit from web search. Market Synthesis requires its own LLM only because structured JSON output conflicts with web search grounding metadata.

### CriticAgent vs. Peer-to-Peer Validation

**Decision:** Cross-validation flows through a dedicated CriticAgent and LeadAgent, not peer-to-peer between scoring agents.

**Trade-off:** More centralized (single point of review), but prevents scoring agents from being biased by each other's outputs. The CriticAgent has no stake in any particular score and can objectively assess consistency.

### Persistent Financial Cache

**Decision:** Cache financial data permanently in per-ticker RDS files.

**Trade-off:** Data may become stale across runs (quarter-over-quarter), but avoids exhausting free-tier API limits (250 FMP calls/day, 25 AV calls/day). For a quarterly refresh cadence — which aligns with the project goal's "repeatable quarterly refresh capability" (Section 3) — this is acceptable.

------------------------------------------------------------------------

## 15. Academic and Industry Frameworks

The scoring agents, particularly the Moat Agent, are grounded in established economic and financial frameworks. Full bibliographic references are maintained in [`resources/economics_references/moat_frameworks_reference.md`](../resources/economics_references/moat_frameworks_reference.md).

| Framework | Author | Year | Applied In |
|-------------------|-----------------|-----------------|-------------------|
| Competitive Strategy / Competitive Advantage | Porter | 1980, 1985 | Moat Agent: Five Forces, barriers to entry, switching costs, value chain analysis |
| The Five Competitive Forces That Shape Strategy | Porter | 2008 (HBR) | Moat Agent: structural industry analysis applied to AI semiconductor ecosystem |
| Berkshire Hathaway Annual Letters | Buffett | 1986–2007 | Moat Agent: durability test (20+ year horizon), widening moat concept, −0.5 adjustment |
| Morningstar Equity Research Methodology | Morningstar | 2022 | Moat Agent: 5-Source Taxonomy (primary framework) — Switching Costs, Network Effects, Intangible Assets, Cost Advantage, Efficient Scale |
| The Little Book That Builds Wealth | Dorsey | 2008 | Moat Agent: operationalized moat identification, pseudo-moat warnings |

These frameworks are applied specifically in the **AI Factory context** — dimensions like "Architectural Lock-In" map to Porter's switching costs as manifested in GPU software ecosystems (e.g., CUDA), while "Supply Chain Bottleneck Position" maps to Morningstar's Efficient Scale applied to advanced semiconductor packaging capacity.

------------------------------------------------------------------------

## 16. Limitations and Scope

### In-Scope (per project goal, Section 3)

-   Equity research automation for AI Factory-exposed public companies
-   AI Factory CapEx attribution and value chain mapping
-   Margin and operating leverage analysis
-   Moat and ecosystem power modeling
-   Multi-agent ranking and scoring
-   Repeatable quarterly refresh capability

### Out-of-Scope (per project goal, Phase 1)

-   **Valuation timing** — No P/E, DCF, or entry point analysis. TAFGS measures growth positioning, not whether the stock is cheap.
-   **Short-term trading signals** — 3-year horizon; not designed for tactical trading.
-   **Private companies** — Public equities only; requires ticker, financial statements, and stock price data.
-   **Venture-stage startups** — Minimum \$500M market cap filter excludes pre-revenue or early-stage companies.
-   **Macroeconomic forecasting** — No rate-cycle, inflation, or recession modeling. AI Factory demand is treated as a secular trend.

### Known Limitations

-   **LLM non-determinism:** Even with temperature 0.2, agent outputs vary across runs. Cross-validation mitigates but does not eliminate inconsistency.
-   **Free-tier API constraints:** FMP (250/day) and AV (25/day) limits constrain universe size to \~50 companies per run. Premium tiers would allow larger universes.
-   **Shared LLM mutation:** R6 reference semantics mean `register_tool()` on the shared Gemini object is a global side effect. This is managed by design (all agents benefit from web search) but could cause subtle issues if the tool set diverges.
-   **Web search grounding dependency:** Market mapping and company identification quality depend on Google's web search grounding, which may return different results over time.
-   **Single LLM provider:** Currently hardcoded to Google Gemini. The `ellmer` abstraction layer supports other providers, but prompts are tuned for Gemini's behavior.

------------------------------------------------------------------------

*This documentation was generated from inspection of the codebase, [`docs/project_goal.md`](project_goal.md), and [`docs/pipeline_reference.md`](pipeline_reference.md).*