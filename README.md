# AI Factory Growth Equity Identification

Multi-agent system for identifying and ranking public companies positioned for growth from AI Factory and hyperscale data center buildout. Produces a **Top 20 Growth Ranking** based on the **Total AI Factory Growth Score (TAFGS)**.

## How It Works

A `targets` pipeline orchestrates 10 specialized LLM agents (via Google Gemini) through 7 stages:

```
Setup → Market Mapping → Company Universe → Scoring → Cross-Validation → Ranking → Reporting
```

**Scoring formula:**

```
TAFGS = (Moat Score x Margin Score) x Growth CAGR x (1 - Risk Discount)
```

Four independent agents score each company on competitive moat (0-5), operating margin quality (0-5), 3-year revenue growth forecast (CAGR %), and risk discount (0-50%). A CriticAgent cross-validates consistency across dimensions before final ranking.

**Output:** Self-contained HTML report with ranking tables, LLM-generated narratives, portfolio analysis charts, and appendices.

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Pipeline | `targets` (DAG-based orchestration with caching) |
| LLM Interface | `ellmer` (R interface to Google Gemini) |
| Multi-Agent Framework | `mini007` (R6-based Agent/LeadAgent classes) |
| Financial Data | FMP API (primary), Alpha Vantage (fallback), tidyquant (stock prices) |
| Reporting | Quarto (.qmd to HTML) with ggplot2 charts |

## Prerequisites

- R (>= 4.1) with `renv`
- Environment variables: `GOOGLE_API_KEY`, `FMP_API_KEY`, `AV_API_KEY`

## Quick Start

```bash
# Install dependencies
Rscript -e "renv::restore()"

# Run the full pipeline (production config with full cross-validation)
bash run_pipeline.sh

# Or run with default config (faster, minimal validation)
Rscript -e "targets::tar_make()"

# Visualize pipeline DAG
Rscript -e "targets::tar_visnetwork()"
```

## Project Structure

```
_targets.R                  # Pipeline definition (7 stages)
config.yml                  # Environment-specific settings
R/
  agents/                   # Agent definitions, execution wrappers, LeadAgent
  data/                     # LLM config, financial APIs, caching, company universe
  scoring/                  # TAFGS calculation, moat/margin/growth/risk scoring
  reporting/                # Report generation, data packaging
reports/
  ai_factory_report.qmd    # Quarto template for HTML report
data/
  financial_cache/          # Persistent per-ticker RDS cache
```

## Documentation

- [Project Documentation](docs/project_documentation.md) - Full system architecture, agent details, scoring methodology, design decisions
- [Pipeline Reference](docs/pipeline_reference.md) - Target-by-target pipeline documentation
- [Project Goal](docs/project_goal.md) - Original project objective and requirements
- [Moat Frameworks Reference](resources/economics_references/moat_frameworks_reference.md) - Porter, Buffett, Morningstar, Dorsey frameworks applied to AI Factory context
- [Implementation Plan](resources/planning/implementation_plan.md) - Phased implementation plan

## Agents

| Agent | Role |
|-------|------|
| MarketResearchAgent | Web search for per-segment market analysis (TAM, CAGR, drivers) |
| MarketSynthesisAgent | Structures research briefs into validated JSON |
| CompanyIngestionAgent | Identifies 30-50 eligible public companies |
| MoatAgent | Scores competitive moat across 4 dimensions (1-5) |
| MarginAgent | Scores operating margin quality with trend adjustment (1-5) |
| GrowthAgent | Forecasts 3Y revenue CAGR with base/bull/bear scenarios |
| RiskAgent | Quantifies risk discount across 3 dimensions (0-50%) |
| CriticAgent | Cross-validates scoring consistency, flags contradictions |
| ReportAgent | Generates institutional-quality narrative sections |
| LeadAgent | Pure orchestrator - coordinates cross-validation rescoring |