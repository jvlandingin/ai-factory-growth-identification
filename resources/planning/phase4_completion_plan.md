# Phase 4 Completion Plan - Action Items

**Created:** February 16, 2026
**Goal:** Fix critical pipeline gaps to complete Phase 4 (Pipeline Integration)
**Estimated Effort:** 8-15 hours

---

## 🎯 Success Criteria

Phase 4 is complete when:
- ✅ All 7 pipeline stages wired and functional
- ✅ Stage 5 (Cross-Validation) integrated with working validation
- ✅ Stage 6 (Ranking) uses real validated scores (not mock data)
- ✅ V1 vs V2 scoring decision documented
- ✅ End-to-end pipeline test passes on 10-company subset
- ✅ Can generate real Top 20 ranking from actual company data

---

## 📋 Action Items (Priority Order)

### **Priority 1: Implement Stage 5 (Cross-Validation)** 🔴

**Time Estimate:** 2-4 hours

**Task 1.1: Create `validate_all_company_scores()` function**

Location: `R/pipeline_helpers.R` (or new `R/validation/cross_validation.R`)

```r
#' Validate All Company Scores
#'
#' Orchestrates cross-validation for entire company universe through all 4
#' checkpoints (post_moat, post_margin, post_growth, pre_ranking).
#'
#' @param all_company_scores Tibble from Stage 4 (score_all_companies output)
#' @param lead_agent LeadAgent instance for validation orchestration
#' @param max_iterations Max validation iterations per checkpoint (default 2)
#'
#' @return Tibble with validated scores plus validation metadata:
#'   - All columns from all_company_scores
#'   - validation_status: "fully_validated", "partial", "flagged"
#'   - validation_log: List column with full validation history per company
#'   - flagged_checkpoints: List of checkpoints that raised flags
#'
#' @export
validate_all_company_scores <- function(
  all_company_scores,
  lead_agent,
  max_iterations = 2
) {
  n_companies <- nrow(all_company_scores)
  message(glue::glue("Starting cross-validation for {n_companies} companies..."))

  # Run validation for each company
  validated <- purrr::map_dfr(
    seq_len(n_companies),
    function(i) {
      message(glue::glue("Validating company {i}/{n_companies}"))
      company_scores <- all_company_scores[i, ]

      # Run full validation (all 4 checkpoints)
      validation_result <- run_full_validation(
        company_scores = company_scores,
        lead_agent = lead_agent,
        max_iterations = max_iterations
      )

      # Attach validation metadata to company scores
      company_scores %>%
        dplyr::mutate(
          validation_status = ifelse(
            validation_result$fully_validated,
            "fully_validated",
            "flagged"
          ),
          validation_log = list(validation_result$validation_log),
          flagged_checkpoints = list(
            names(validation_result$validation_log)[
              !purrr::map_lgl(validation_result$validation_log, ~.$passed)
            ]
          )
        )
    }
  )

  # Summary
  n_validated <- sum(validated$validation_status == "fully_validated")
  n_flagged <- sum(validated$validation_status == "flagged")

  message(glue::glue("
Cross-validation complete!
- Fully Validated: {n_validated}/{n_companies}
- Flagged for Review: {n_flagged}/{n_companies}
  "))

  if (n_flagged > 0) {
    warning(glue::glue("
{n_flagged} companies have validation flags. Review flagged_checkpoints column.
Consider HITL review before proceeding to ranking.
    "))
  }

  return(validated)
}
```

**Task 1.2: Add Stage 5 target to `_targets.R`**

Location: `_targets.R` (insert after Stage 4, before Stage 6)

```r
# ===========================================================================
# STAGE 5: CROSS-VALIDATION
# ===========================================================================
# Purpose: Validate logical consistency across scoring dimensions via LeadAgent
#
# This stage:
# 1. validated_scores: Runs 4 validation checkpoints for each company
#    - post_moat: Do moat advantages support growth assumptions?
#    - post_margin: Does margin align with pricing power claims?
#    - post_growth: Are growth risks captured in risk adjustments?
#    - pre_ranking: Any logical inconsistencies across all 4 dimensions?
#
# WHY LLM?
# - LeadAgent evaluates cross-dimensional consistency using reasoning
# - Can identify subtle inconsistencies that rule-based validation would miss
# - Provides actionable feedback for score refinement
#
# Output: Validated scores with flags for HITL review
# ===========================================================================

tar_target(
  name = validated_scores,
  command = validate_all_company_scores(
    all_company_scores = all_company_scores,  # Or test_company_scores_v2 for V2
    lead_agent = lead_agent,
    max_iterations = 2  # Allow 2 validation iterations per checkpoint
  )
),
```

**Task 1.3: Test Stage 5**

```r
# In R console:
targets::tar_make(validated_scores)

# Check results
validated <- targets::tar_read(validated_scores)

# How many flagged?
table(validated$validation_status)

# Which checkpoints flagged?
validated %>%
  filter(validation_status == "flagged") %>%
  select(company_name, flagged_checkpoints)

# Review validation logs for first flagged company
flagged_idx <- which(validated$validation_status == "flagged")[1]
validated$validation_log[[flagged_idx]]
```

**Success Check:** ✅ Stage 5 target builds without errors, produces validation flags

---

### **Priority 2: Fix Stage 6 (Ranking)** 🔴

**Time Estimate:** 1-2 hours

**Task 2.1: Replace mock data with real TAFGS calculation**

Location: `_targets.R` (lines 287-299, replace entire target)

```r
tar_target(
  name = all_tafgs_scores,
  command = {
    # Extract scores from validated_scores and calculate TAFGS
    validated_scores %>%
      dplyr::rowwise() %>%
      dplyr::mutate(
        # Extract individual score components from list columns
        moat = moat_score[[1]]$overall_score,
        margin = margin_score[[1]]$margin_score,
        growth = growth_forecast[[1]]$base_cagr,
        risk = risk_discount[[1]]$total_discount,

        # Calculate TAFGS using existing function
        tafgs_result = list(calculate_company_tafgs(
          moat_score = moat,
          margin_score = margin,
          growth_cagr = growth,
          risk_discount = risk
        ))
      ) %>%
      dplyr::ungroup() %>%
      # Unnest TAFGS components
      tidyr::unnest_wider(tafgs_result) %>%
      # Keep essential columns
      dplyr::select(
        company_name, ticker, primary_segment,
        moat, margin, growth, risk,
        quality_score, growth_adjusted, risk_adjusted, tafgs,
        validation_status, flagged_checkpoints
      )
  }
),
```

**Task 2.2: Verify ranking targets work with real data**

The existing targets should work as-is once `all_tafgs_scores` has real data:
- `ranked_companies` - Already uses `rank_companies_by_tafgs()` ✅
- `tafgs_summary` - Already uses `create_tafgs_summary_table()` ✅
- `anomaly_report` - Already uses `identify_tafgs_anomalies()` ✅

**Task 2.3: Test Stage 6**

```r
# In R console:
targets::tar_make(all_tafgs_scores)
targets::tar_make(ranked_companies)
targets::tar_make(tafgs_summary)

# Review Top 20
top_20 <- targets::tar_read(tafgs_summary)
print(top_20, n = 20)

# Check for anomalies
anomalies <- targets::tar_read(anomaly_report)
if (nrow(anomalies) > 0) {
  print(anomalies)
}
```

**Success Check:** ✅ Real Top 20 ranking generated from actual company scores

---

### **Priority 3: Decide V1 vs V2 Scoring** 🟡

**Time Estimate:** 2-3 hours

**Task 3.1: Run V2 test on same companies as V1**

Currently `test_company_scores_v2` uses `company_universe_final` (all companies).
Fix to use same subset as V1 for fair comparison:

```r
# In _targets.R, update test_company_scores_v2 target (around line 234):
tar_target(
  name = test_company_scores_v2,
  command = {
    # Use SAME subset as V1 for comparison (first 3 companies)
    test_subset <- company_universe_final %>% dplyr::slice(1:3)
    score_all_companies_v2(
      company_universe_final = test_subset,
      lead_agent = lead_agent,
      market_mapping = market_mapping,
      parallel = FALSE
    )
  }
),
```

**Task 3.2: Run comparison**

```r
# Build both V1 and V2 results
targets::tar_make(all_company_scores)
targets::tar_make(test_company_scores_v2)

# Load results
v1_results <- targets::tar_read(all_company_scores) %>% slice(1:3)
v2_results <- targets::tar_read(test_company_scores_v2)

# Compare
comparison <- compare_scoring_approaches(v1_results, v2_results)

# Review score differences
print(comparison$score_comparison)

# Check V2 execution plans
print(comparison$execution_summary)

# Inspect narratives for context awareness
v1_results$moat_score[[1]]$narrative
v2_results$moat_score[[1]]$narrative  # Should reference other dimensions if V2 working
```

**Task 3.3: Evaluate using decision matrix**

| Criterion | V1 | V2 | Winner |
|-----------|----|----|--------|
| **Simplicity** | Straightforward | Complex orchestration | V1 |
| **Speed** | ~30s/company | ~45s/company (est.) | V1 |
| **Token Cost** | Lower | Higher (+30-50%) | V1 |
| **Score Quality** | Independent | Context-aware | V2 |
| **Audit Trail** | Basic | Full interaction log | V2 |
| **Consistency** | May have gaps | Cross-dimensional coherence | V2 |

**Task 3.4: Document decision**

Create: `resources/v1_vs_v2_decision.md`

Include:
- Comparison test results
- Decision matrix evaluation
- Final choice with rationale
- Next steps (archive unused code or keep both)

**Success Check:** ✅ V1 vs V2 decision documented, one approach chosen for production

---

### **Priority 4: End-to-End Pipeline Test** 🟡

**Time Estimate:** 2-4 hours

**Task 4.1: Run full pipeline on small universe**

```r
# Option A: Test with 10 real companies (requires API calls)
# In R console, before running pipeline:
# Modify company_universe_final to limit to 10 companies for testing
targets::tar_invalidate(company_universe_final)

# Then in company_universe.R or via targets, add slice:
# company_universe_final <- filter_universe_by_quality(...) %>% slice(1:10)

# Option B: Use mock company universe (faster, no API calls)
# Create test fixture with 10 mock companies with realistic financials
```

**Task 4.2: Run all stages**

```r
# Clear cache to start fresh
targets::tar_destroy()

# Run full pipeline
targets::tar_make()

# Or run stage by stage with inspection:
targets::tar_make(gemini_llm)
targets::tar_make(all_agents)
targets::tar_make(lead_agent)
targets::tar_make(market_mapping)
targets::tar_make(company_universe_final)
targets::tar_make(all_company_scores)
targets::tar_make(validated_scores)  # NEW - Stage 5
targets::tar_make(all_tafgs_scores)   # FIXED - real data
targets::tar_make(ranked_companies)
targets::tar_make(final_report)
```

**Task 4.3: Validate outputs at each stage**

```r
# Stage 2: Market Mapping
market_map <- targets::tar_read(market_mapping)
stopifnot(nrow(market_map) >= 5)  # At least 5 segments
stopifnot(all(!is.na(market_map$estimated_cagr)))

# Stage 3: Company Universe
universe <- targets::tar_read(company_universe_final)
stopifnot(nrow(universe) >= 5)  # At least 5 companies
stopifnot(all(!is.na(universe$operating_margin_pct)))

# Stage 4: Scoring
scores <- targets::tar_read(all_company_scores)
stopifnot(sum(scores$scoring_status == "success") >= nrow(scores) * 0.8)  # 80%+ success

# Stage 5: Validation
validated <- targets::tar_read(validated_scores)
stopifnot(all(!is.na(validated$validation_status)))

# Stage 6: Ranking
ranked <- targets::tar_read(ranked_companies)
stopifnot(all(!is.na(ranked$tafgs)))
stopifnot(all(!is.na(ranked$rank)))

# Check Top 20
top_20 <- targets::tar_read(tafgs_summary)
print(top_20, n = 20)
```

**Task 4.4: Document pipeline performance**

Track:
- Total execution time per stage
- API calls made (should be ~3 per company for Stage 3)
- Success rates (scoring, validation)
- Any errors or warnings

**Success Check:** ✅ Full pipeline runs end-to-end, generates Top 20 ranking

---

### **Priority 5: Add Missing Helper Functions** 🟢

**Time Estimate:** 1-2 hours

**Task 5.1: Implement `create_universe_summary()`**

Location: `R/data/company_universe.R`

```r
#' Create Company Universe Summary
#'
#' Generates summary statistics for the company universe.
#'
#' @param company_universe Tibble from company_universe_final
#'
#' @return List with summary statistics:
#'   - total_companies: Total count
#'   - by_segment: Count per AI Factory segment
#'   - by_market_cap_tier: Count per market cap tier
#'   - by_exposure: Count by AI exposure level
#'   - avg_operating_margin: Average operating margin
#'   - avg_market_cap_billions: Average market cap
#'
#' @export
create_universe_summary <- function(company_universe) {
  list(
    total_companies = nrow(company_universe),

    by_segment = company_universe %>%
      dplyr::count(primary_segment, name = "count") %>%
      dplyr::arrange(desc(count)),

    by_market_cap_tier = company_universe %>%
      dplyr::count(market_cap_tier, name = "count") %>%
      dplyr::arrange(desc(count)),

    by_exposure = company_universe %>%
      dplyr::count(ai_exposure_level, name = "count") %>%
      dplyr::arrange(desc(count)),

    avg_operating_margin = mean(company_universe$operating_margin_pct, na.rm = TRUE),
    avg_market_cap_billions = mean(company_universe$market_cap_billions, na.rm = TRUE),

    summary_date = Sys.Date()
  )
}
```

**Success Check:** ✅ `final_report` target builds without errors

---

## 🧪 Testing Checklist

Before marking Phase 4 complete, verify:

- [ ] **Stage 1**: LLM and agents initialize without errors
- [ ] **Stage 2**: Market mapping returns 5+ segments with CAGR estimates
- [ ] **Stage 3**: Universe has 10+ companies with complete financials
- [ ] **Stage 4**: Scoring succeeds for 80%+ of companies
- [ ] **Stage 5**: Validation runs for all companies, flags inconsistencies
- [ ] **Stage 6**: TAFGS calculated from real scores (not mock data)
- [ ] **Stage 7**: Final report packages all outputs
- [ ] **Integration**: Full pipeline runs end-to-end without critical errors
- [ ] **Output**: Can generate Top 20 ranking from real data
- [ ] **Documentation**: V1 vs V2 decision documented

---

## 📝 Completion Criteria

Phase 4 is **COMPLETE** when:

1. ✅ All checklist items above pass
2. ✅ Alignment assessment shows 90%+ pipeline integration
3. ✅ No critical (🔴) issues remaining
4. ✅ Can run `targets::tar_make()` and get real Top 20 ranking
5. ✅ Code reviewed and committed with message: "Complete Phase 4: Pipeline Integration"

---

## 🚀 After Phase 4 Complete

**Next Phase:** Phase 5 (Reporting)

**Estimated Effort:** 6-10 hours

**Tasks:**
1. Create Quarto template: `reports/top_20_ranking.qmd`
2. Implement `R/reporting/report_generation.R`
3. Implement `R/reporting/visualization.R`
4. Wire Report Agent into pipeline
5. Generate sample HTML/PDF output

---

## 📚 Reference Documentation

- [Alignment Assessment](alignment_assessment.md) - Full gap analysis
- [Implementation Plan](implementation_plan.md) - Overall project plan
- [Testing V2 LeadAgent](testing_v2_leadagent.md) - V1 vs V2 comparison guide
- [Phase 2 Completion Report](phase2_completion_report.md) - Data layer details

---

**Last Updated:** February 16, 2026
**Status:** Ready to execute