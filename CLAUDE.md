# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Multi-agent system for identifying and ranking public companies positioned for growth from AI Factory/hyperscale data center buildout. Produces a Top 20 Growth Ranking based on the Total AI Factory Growth Score (TAFGS).

**Tech Stack:** R with `targets` (pipeline), `ellmer` (LLM), `mini007` (multi-agent), `tidyverse`, `tidyquant` (financial data)

## Commands

```bash
# Activate renv environment (automatic via .Rprofile)
# Install dependencies
renv::restore()

# Run the full pipeline
targets::tar_make()

# Visualize pipeline DAG
targets::tar_visnetwork()

# Check pipeline status
targets::tar_progress()

# Invalidate and rerun specific target
targets::tar_invalidate(target_name)
targets::tar_make()

# Run pipeline up to specific target
targets::tar_make(names = target_name)
```

## Architecture

### Pipeline Flow (7 Stages)
```
Setup → Market Mapping → Company Universe → Scoring → Cross-Validation → Ranking → Reporting
```

### Agent Architecture (mini007)
- **LeadAgent** orchestrates 8 specialized agents
- Cross-validation is mediated through LeadAgent (not peer-to-peer)
- Agents: Market Mapping, Company Ingestion, Moat Analysis, Margin Analysis, Growth Forecast, Risk Adjustment, Ranking, Report

### Scoring Formula
```
TAFGS = (Moat Score × Margin Score) × Growth CAGR × (1 - Risk Discount)
```
- Moat Score: 0-5 (lock-in, ecosystem, switching costs, scarcity)
- Margin Score: 0-5 (normalized from operating margin %)
- Risk Discount: 0-50%

## Key Configuration

- **LLM Provider:** Google Gemini via `ellmer::chat_google()`
- **Required env var:** `GOOGLE_API_KEY`
- **HITL Mode:** Pipeline pauses after scoring and cross-validation for manual review

## File Organization

- `_targets.R` - Pipeline definition (all targets and dependencies)
- `R/agents/` - Agent definitions, LeadAgent setup, execution wrappers
- `R/data/` - LLM config, company universe, financial data fetching
- `R/scoring/` - TAFGS calculation, moat/margin/growth/risk scoring
- `R/reporting/` - Report generation helpers
- `reports/` - Quarto templates for output
- `resources/` - Project goal and implementation plan docs