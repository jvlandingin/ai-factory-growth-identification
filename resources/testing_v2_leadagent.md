# Testing V2 LeadAgent Orchestration

## Quick Start: Test V2 on Small Subset

### Step 1: Activate Test Target

Uncomment the test target in `_targets.R`:

```r
# Around line 215, uncomment:
tar_target(
  name = test_company_scores_v2,
  command = {
    test_subset <- company_universe_final %>% dplyr::slice(1:3)
    score_all_companies_v2(
      company_universe_final = test_subset,
      lead_agent = lead_agent,
      market_mapping = market_mapping,
      parallel = FALSE
    )
  }
)
```

### Step 2: Run Test Pipeline

```r
# Run just the V2 test
targets::tar_make(test_company_scores_v2)

# Or run full pipeline including test
targets::tar_make()
```

### Step 3: Compare Results

```r
# Load both V1 and V2 results
v1_results <- targets::tar_read(all_company_scores)
v2_results <- targets::tar_read(test_company_scores_v2)

# Filter V1 to same companies as V2 test
v1_test <- v1_results %>% dplyr::slice(1:3)

# Compare approaches
comparison <- compare_scoring_approaches(v1_test, v2_results)

# View score differences
comparison$score_comparison

# Review V2 execution plans
comparison$execution_summary

# Inspect V2 agent interactions (first company)
comparison$interaction_logs[[1]]
```

## What to Look For

### 1. Score Consistency

V2 should show **better cross-dimensional consistency**:

```r
# Check for red flags (inconsistencies)
comparison$score_comparison %>%
  dplyr::mutate(
    # High growth + weak moat = red flag
    v1_growth_moat_flag = (v1_growth > 25 & v1_moat < 2.5),
    v2_growth_moat_flag = (v2_growth > 25 & v2_moat < 2.5),

    # High margin + weak moat = red flag
    v1_margin_moat_flag = (v1_margin > 4 & v1_moat < 2.5),
    v2_margin_moat_flag = (v2_margin > 4 & v2_moat < 2.5),

    # Aggressive growth + low risk = red flag
    v1_growth_risk_flag = (v1_growth > 30 & v1_risk < 0.15),
    v2_growth_risk_flag = (v2_growth > 30 & v2_risk < 0.15)
  ) %>%
  dplyr::select(company, contains("flag"))

# V2 should have fewer flags (more consistent)
```

### 2. Context Propagation

V2 narratives should **reference other dimensions**:

```r
# V1 narratives (isolated)
v1_results$risk_discount[[1]]$narrative
# Example: "Moderate execution risk due to unproven technology..."

# V2 narratives (context-aware)
v2_results$risk_discount[[1]]$narrative
# Example: "Given aggressive 35% growth forecast with weak moat (2.5),
#           increased execution risk to 25% to reflect delivery challenges..."
```

### 3. Execution Plans

Review what agents V2 called:

```r
comparison$execution_summary

# Example output:
# company_name          plan_summary
# NVIDIA Corp          4 steps: MoatAgent → MarginAgent → GrowthAgent → RiskAgent
# Arista Networks      4 steps: MoatAgent → MarginAgent → GrowthAgent → RiskAgent
# Vertiv Holdings      4 steps: MoatAgent → MarginAgent → GrowthAgent → RiskAgent

# All companies should follow same pattern (for now)
# Later, LeadAgent may adapt plan based on company specifics
```

### 4. Agent Interactions

Inspect full reasoning chain:

```r
# View first company's agent interactions
interactions <- comparison$interaction_logs[[1]]

# Check each agent step
lapply(interactions, function(step) {
  list(
    agent = step$agent_name,
    prompt_preview = substr(step$prompt, 1, 200),
    response_preview = substr(step$response, 1, 200),
    edited_by_hitl = step$edited_by_hitl
  )
})
```

## Expected Results

### ✅ V2 Should Show:

1. **Fewer consistency flags** - Agents are aware of each other's outputs
2. **Context-aware narratives** - Later agents reference earlier scores
3. **Complete audit trail** - Full execution history in `agents_interaction`
4. **Logical coherence** - Risk should align with growth forecast and moat strength

### ⚠️ Potential Issues:

1. **Longer execution time** - LeadAgent adds planning overhead
2. **Token usage** - V2 uses more tokens (context passed between agents)
3. **Parsing errors** - More complex JSON response structure
4. **Rate limits** - Multiple agent calls per company

## Next Steps After Testing

### If V2 Works Well:

1. **Activate full universe target**:
   ```r
   # Uncomment in _targets.R:
   tar_target(
     name = all_company_scores_v2,
     command = score_all_companies_v2(...)
   )
   ```

2. **Compare full results**:
   ```r
   v1_full <- tar_read(all_company_scores)
   v2_full <- tar_read(all_company_scores_v2)

   full_comparison <- compare_scoring_approaches(v1_full, v2_full)
   ```

3. **Evaluate consistency improvements**:
   - Run Stage 5 cross-validation on both
   - Count validation flags: V1 vs V2
   - V2 should have fewer flags

4. **Switch to V2 permanently**:
   - Replace `all_company_scores` target with V2 implementation
   - Archive V1 code to `pipeline_helpers_v1_archived.R`

### If V2 Needs Work:

1. **Debug common issues**:
   - Check `scoring_status` - how many successes vs failures?
   - Review `execution_plan` - any unexpected agent sequences?
   - Inspect `agents_interaction` - where did it fail?

2. **Refine prompts**:
   - Adjust `build_company_scoring_prompt()` for clarity
   - Improve JSON schema specification
   - Add examples to prompt

3. **Improve error handling**:
   - Better fallback logic when LeadAgent fails
   - More robust JSON parsing
   - Retry mechanism for transient failures

## Reference

- V1 implementation: `R/pipeline_helpers.R`
- V2 implementation: `R/pipeline_helpers_v2.R`
- LeadAgent setup: `R/agents/lead_agent_setup.R`
- Comparison function: `compare_scoring_approaches()` in `pipeline_helpers_v2.R`