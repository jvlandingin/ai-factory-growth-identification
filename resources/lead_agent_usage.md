# LeadAgent Usage Guide

## What is LeadAgent?

According to mini007 architecture, **LeadAgent is a pure orchestrator** that: - Has **NO instructions** (unlike specialized agents) - Takes complex prompts requiring multiple agents - Generates execution plans with `generate_plan()` - Delegates work to registered specialized agents - Synthesizes results from agent interactions

## Key Difference from Specialized Agents

| Agent Type | Instructions | Role |
|--------------------------|-----------------------------|-----------------|
| **Specialized Agents** | ✅ Detailed instructions | Domain experts (MoatAgent, MarginAgent, etc.) |
| **LeadAgent** | ❌ No instructions | Pure orchestrator/coordinator |

## When to Use LeadAgent in This Project

### ✅ USE LeadAgent for Multi-Agent Workflows

#### 1. Full Company Scoring (Recommended)

``` r
# Orchestrate all 4 scoring agents for a single company
result <- lead_agent$invoke(
  "Analyze NVIDIA Corporation (NVDA) across all AI Factory dimensions:
   moat strength, margin profile, growth forecast, and risk assessment"
)

# LeadAgent generates plan:
# → MoatAgent: Assess competitive advantages
# → MarginAgent: Analyze operating margin trends
# → GrowthAgent: Forecast 3-year revenue CAGR
# → RiskAgent: Evaluate execution/cyclical/concentration risks
```

#### 2. Cross-Validation Orchestration

``` r
# Coordinate validation across scoring dimensions
result <- lead_agent$invoke(
  "Review NVIDIA scores for logical consistency:
   - Moat vs Growth alignment
   - Margin vs Moat alignment
   - Growth vs Risk alignment"
)

# LeadAgent generates plan:
# → MoatAgent: Re-review moat if growth seems inconsistent
# → MarginAgent: Explain margin-moat relationship
# → RiskAgent: Justify risk discount given growth forecast
```

#### 3. End-to-End Analysis

``` r
# Full pipeline for a single company
result <- lead_agent$invoke(
  "Complete AI Factory analysis for NVIDIA:
   1. Identify primary AI Factory segment
   2. Score across 4 dimensions (moat, margin, growth, risk)
   3. Calculate TAFGS and provide investment recommendation"
)

# LeadAgent generates plan:
# → CompanyIngestionAgent: Categorize segment
# → [Scoring Agents]: Moat, Margin, Growth, Risk
# → RankingAgent: Calculate TAFGS and rank
```

### ❌ DON'T Use LeadAgent for Single-Agent Tasks

``` r
# BAD - Using LeadAgent for a single-agent task
result <- lead_agent$invoke("Analyze NVIDIA's competitive moat")
# This will work but is inefficient - just use MoatAgent directly

# GOOD - Use specialized agent directly
result <- moat_agent$invoke("Analyze NVIDIA's competitive moat")
```

## Tracking Agent Interactions

LeadAgent provides `agents_interaction` to track execution history:

``` r
# Execute multi-agent workflow
lead_agent$invoke("Score NVIDIA on all dimensions")

# View execution history
lead_agent$agents_interaction
# Returns:
# [[1]] - MoatAgent interaction
#   $agent_id: "abc-123"
#   $agent_name: "MoatAgent"
#   $prompt: "Assess NVIDIA's competitive moat..."
#   $response: "Moat Score: 4.5/5..."
#   $edited_by_hitl: FALSE
#
# [[2]] - MarginAgent interaction
#   $agent_id: "def-456"
#   $agent_name: "MarginAgent"
#   ...
```

This is invaluable for: - Debugging agent workflows - Understanding delegation decisions - Auditing HITL interventions - Validating agent reasoning chains

## Current Implementation Status

### ✅ Fixed (Phase 4a)

-   LeadAgent now has NO instructions (mini007 pattern)
-   Specialized agents registered with `lead_agent$register_agents()`
-   LeadAgent can orchestrate multi-agent workflows

### 🚧 TODO (Phase 4b)

-   Refactor `score_all_companies()` to use LeadAgent orchestration instead of sequential agent calls
-   Redesign cross-validation to use LeadAgent delegation pattern
-   Add HITL intervention points to `agents_interaction` flow

## Example: Comparing Old vs New Pattern

### ❌ Old Pattern (Sequential Agent Calls)

``` r
# Current implementation in score_all_companies()
moat_result <- moat_agent$invoke(moat_prompt)
margin_result <- margin_agent$invoke(margin_prompt)
growth_result <- growth_agent$invoke(growth_prompt)
risk_result <- risk_agent$invoke(risk_prompt)
```

### ✅ New Pattern (LeadAgent Orchestration)

``` r
# Recommended pattern using LeadAgent
result <- lead_agent$invoke(
  "Score {company_name} ({ticker}) on all AI Factory dimensions.

   Context:
   - Primary Segment: {segment}
   - Market Cap: {market_cap}
   - Financial Data: {financials}

   Required outputs: moat_score, margin_score, growth_forecast, risk_discount"
)

# LeadAgent automatically:
# 1. Generates plan (which agents to call, in what order)
# 2. Executes plan (delegates to MoatAgent, MarginAgent, etc.)
# 3. Synthesizes results into coherent output
# 4. Tracks all interactions in agents_interaction
```

## Benefits of LeadAgent Pattern

1.  **Automatic Task Decomposition**: LeadAgent figures out which agents to call
2.  **Context Propagation**: Later agents can reference earlier agent outputs
3.  **Flexible Orchestration**: Plan adapts based on company-specific needs
4.  **Full Audit Trail**: `agents_interaction` logs complete execution history
5.  **HITL Integration**: Can pause and edit at any agent interaction point

## References

-   mini007 documentation: https://github.com/tidyverse/mini007
-   LeadAgent implementation: `R/agents/lead_agent_setup.R`
-   Specialized agents: `R/agents/agent_definitions.R`