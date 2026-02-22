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

- **LLM Provider:** Google Gemini via `ellmer::chat_google_gemini()`
- **Required env vars:** `GOOGLE_API_KEY`, `FMP_API_KEY`, `AV_API_KEY`
- **Financial data:** FMP (primary, 250 calls/day) + Alpha Vantage (fallback, 25 calls/day) + tidyquant (stock prices)
- **Financial cache:** `data/financial_cache/` — persistent per-ticker RDS files, accumulates across runs
- **HITL Mode:** Pipeline pauses after scoring and cross-validation for manual review

## Package Reference (Skills)

Detailed reference for the two core LLM packages lives in `.claude/skills/`:

- **`.claude/skills/ellmer/SKILL.md`** - ellmer chat interface: constructors, tool registration, built-in Google tools (`google_tool_web_search`, `google_tool_web_fetch`), structured output types, and gotchas (ToolBuiltIn vs ToolDef, in-place mutation)
- **`.claude/skills/mini007/SKILL.md`** - mini007 agent framework: Agent/LeadAgent R6 classes, `invoke()`, `register_tools()`, `export_messages_history()`, budget tracking, and gotchas (shared LLM mutation, ToolDef-only registration)

**Key gotchas to remember:**
- `register_tool()` on ellmer chat objects **mutates in place** — if a shared `llm` is used across agents, tool registration affects all of them
- mini007's `register_tools()` only accepts `ellmer::ToolDef`. For built-in tools like `google_tool_web_search()` (returns `ToolBuiltIn`), register directly on the `llm` object before passing to `Agent$new()`
- `agent$export_messages_history()` returns a **file path**, not content. Use `agent$llm_object` to access the conversation directly

## File Organization

- `_targets.R` - Pipeline definition (all targets and dependencies)
- `R/agents/` - Agent definitions, LeadAgent setup, execution wrappers
- `R/data/` - LLM config, company universe, financial data fetching, caching
- `R/scoring/` - TAFGS calculation, moat/margin/growth/risk scoring
- `R/reporting/` - Report generation helpers
- `data/financial_cache/` - Persistent per-ticker RDS cache (FMP + AV)
- `reports/` - Quarto templates for output
- `resources/` - Project goal and implementation plan docs