# Tests for TAFGS Calculation Module

# Source the TAFGS calculation module
tafgs_calculation_path <- file.path(
  dirname(dirname(getwd())),
  "R", "scoring", "tafgs_calculation.R"
)

if (file.exists(tafgs_calculation_path)) {
  source(tafgs_calculation_path)
} else {
  # Try alternative path
  alt_path <- file.path("..", "..", "R", "scoring", "tafgs_calculation.R")
  if (file.exists(alt_path)) {
    source(alt_path)
  }
}

# Helper function to create mock company scores
create_mock_company <- function(name = "TestCo", ticker = "TEST", segment = "Compute",
                                  moat = 3.5, margin = 4.0, growth = 25, risk = 0.15) {
  list(
    company_name = name,
    ticker = ticker,
    segment = segment,
    moat_score = moat,
    margin_score = margin,
    growth_cagr = growth,
    risk_discount = risk
  )
}

# ==============================================================================
# calculate_tafgs Tests
# ==============================================================================

test_that("calculate_tafgs applies formula correctly", {
  # (4 × 3) × 20 × (1 - 0.10) = 12 × 20 × 0.9 = 216
  expect_equal(calculate_tafgs(4, 3, 20, 0.10), 216)

  # (3.5 × 4) × 25 × (1 - 0.15) = 14 × 25 × 0.85 = 297.5
  expect_equal(calculate_tafgs(3.5, 4, 25, 0.15), 297.5)

  # (5 × 5) × 30 × (1 - 0.20) = 25 × 30 × 0.80 = 600
  expect_equal(calculate_tafgs(5, 5, 30, 0.20), 600)
})

test_that("calculate_tafgs handles zero risk", {
  # (4 × 3) × 20 × (1 - 0) = 240
  expect_equal(calculate_tafgs(4, 3, 20, 0), 240)
})

test_that("calculate_tafgs handles maximum risk (50%)", {
  # (4 × 3) × 20 × (1 - 0.50) = 12 × 20 × 0.50 = 120
  expect_equal(calculate_tafgs(4, 3, 20, 0.50), 120)
})

test_that("calculate_tafgs handles zero growth", {
  # (4 × 3) × 0 × (1 - 0.15) = 0
  expect_equal(calculate_tafgs(4, 3, 0, 0.15), 0)
})

test_that("calculate_tafgs handles negative growth", {
  # (4 × 3) × -10 × (1 - 0.15) = 12 × -10 × 0.85 = -102
  expect_equal(calculate_tafgs(4, 3, -10, 0.15), -102)
})

test_that("calculate_tafgs handles low quality scores", {
  # (1 × 1) × 50 × (1 - 0.10) = 1 × 50 × 0.90 = 45
  expect_equal(calculate_tafgs(1, 1, 50, 0.10), 45)
})

test_that("calculate_tafgs handles NA inputs", {
  expect_warning(result <- calculate_tafgs(NA, 3, 20, 0.15))
  expect_true(is.na(result))

  expect_warning(result2 <- calculate_tafgs(4, NA, 20, 0.15))
  expect_true(is.na(result2))

  expect_warning(result3 <- calculate_tafgs(4, 3, NA, 0.15))
  expect_true(is.na(result3))

  expect_warning(result4 <- calculate_tafgs(4, 3, 20, NA))
  expect_true(is.na(result4))
})

test_that("calculate_tafgs rejects out-of-range moat score", {
  expect_warning(result <- calculate_tafgs(6, 3, 20, 0.15))  # Moat > 5
  expect_true(is.na(result))

  expect_warning(result2 <- calculate_tafgs(-1, 3, 20, 0.15))  # Moat < 0
  expect_true(is.na(result2))

  expect_warning(result3 <- calculate_tafgs(0.5, 3, 20, 0.15))  # Moat < 1
  expect_true(is.na(result3))
})

test_that("calculate_tafgs rejects out-of-range margin score", {
  expect_warning(result <- calculate_tafgs(4, 6, 20, 0.15))  # Margin > 5
  expect_true(is.na(result))

  expect_warning(result2 <- calculate_tafgs(4, -1, 20, 0.15))  # Margin < 0
  expect_true(is.na(result2))

  expect_warning(result3 <- calculate_tafgs(4, 0.5, 20, 0.15))  # Margin < 1
  expect_true(is.na(result3))
})

test_that("calculate_tafgs rejects out-of-range risk discount", {
  expect_warning(result <- calculate_tafgs(4, 3, 20, 0.60))  # Risk > 0.50
  expect_true(is.na(result))

  expect_warning(result2 <- calculate_tafgs(4, 3, 20, -0.10))  # Risk < 0
  expect_true(is.na(result2))
})

# ==============================================================================
# calculate_company_tafgs Tests
# ==============================================================================

test_that("calculate_company_tafgs calculates for single company", {
  company <- create_mock_company(
    name = "NVIDIA", ticker = "NVDA", segment = "Compute",
    moat = 4.5, margin = 4.0, growth = 30, risk = 0.15
  )

  result <- calculate_company_tafgs(company)

  expect_s3_class(result, "tbl_df")
  expect_equal(result$company_name, "NVIDIA")
  expect_equal(result$ticker, "NVDA")
  expect_equal(result$segment, "Compute")
  expect_equal(result$moat_score, 4.5)
  expect_equal(result$tafgs, calculate_tafgs(4.5, 4.0, 30, 0.15))
})

test_that("calculate_company_tafgs includes component breakdown", {
  company <- create_mock_company(moat = 3, margin = 4, growth = 20, risk = 0.10)

  result <- calculate_company_tafgs(company)

  expect_true("quality_multiplier" %in% names(result))
  expect_true("risk_adjusted_growth" %in% names(result))
  expect_equal(result$quality_multiplier, 12)  # 3 × 4
  expect_equal(result$risk_adjusted_growth, 18)  # 20 × (1 - 0.10)
})

test_that("calculate_company_tafgs handles risk as percentage", {
  company <- create_mock_company(risk = 15)  # 15% as integer

  result <- calculate_company_tafgs(company)

  expect_equal(result$risk_discount, 0.15)  # Converted to decimal
  expect_true(!is.na(result$tafgs))
})

test_that("calculate_company_tafgs handles missing fields with defaults", {
  incomplete_company <- list(
    moat_score = 3,
    margin_score = 4,
    growth_cagr = 20,
    risk_discount = 0.10
  )

  result <- calculate_company_tafgs(incomplete_company)

  expect_equal(result$company_name, "Unknown")
  expect_true(is.na(result$ticker))
  expect_true(!is.na(result$tafgs))
})

test_that("calculate_company_tafgs handles alternative field names", {
  company_alt_fields <- list(
    company_name = "Test",
    ticker = "TST",
    primary_segment = "Networking",  # Alternative to segment
    moat_score = 3,
    margin_score = 4,
    base_cagr = 20,  # Alternative to growth_cagr
    total_discount = 10  # Alternative to risk_discount (as percentage)
  )

  result <- calculate_company_tafgs(company_alt_fields)

  expect_equal(result$segment, "Networking")
  expect_equal(result$growth_cagr, 20)
  expect_equal(result$risk_discount, 0.10)
  expect_true(!is.na(result$tafgs))
})

# ==============================================================================
# rank_companies_by_tafgs Tests
# ==============================================================================

test_that("rank_companies_by_tafgs ranks multiple companies correctly", {
  companies <- tibble::tibble(
    company_name = c("CompanyA", "CompanyB", "CompanyC"),
    ticker = c("A", "B", "C"),
    moat_score = c(4, 3, 5),
    margin_score = c(4, 3, 3),
    growth_cagr = c(25, 30, 20),
    risk_discount = c(0.15, 0.20, 0.10)
  )

  result <- rank_companies_by_tafgs(companies)

  expect_s3_class(result, "tbl_df")
  expect_true("rank" %in% names(result))
  expect_true("tier" %in% names(result))
  expect_true("tafgs" %in% names(result))
  expect_equal(nrow(result), 3)

  # Check ranks are 1, 2, 3
  expect_equal(result$rank, c(1, 2, 3))

  # Check TAFGS is sorted descending
  expect_true(all(diff(result$tafgs) <= 0))
})

test_that("rank_companies_by_tafgs assigns tiers correctly", {
  # Create 15 companies
  companies <- tibble::tibble(
    company_name = paste0("Company", 1:15),
    ticker = paste0("C", 1:15),
    moat_score = seq(5, 3.5, length.out = 15),
    margin_score = seq(5, 3.5, length.out = 15),
    growth_cagr = seq(30, 15, length.out = 15),
    risk_discount = rep(0.15, 15)
  )

  result <- rank_companies_by_tafgs(companies)

  # Check tier assignments
  expect_equal(result$tier[result$rank <= 5], rep("Tier 1", 5))
  expect_equal(result$tier[result$rank > 5 & result$rank <= 10], rep("Tier 2", 5))
  expect_equal(result$tier[result$rank > 10 & result$rank <= 15], rep("Tier 3", 5))
})

test_that("rank_companies_by_tafgs handles pre-calculated TAFGS", {
  companies_with_tafgs <- tibble::tibble(
    company_name = c("A", "B", "C"),
    ticker = c("A", "B", "C"),
    tafgs = c(300, 250, 200)
  )

  result <- rank_companies_by_tafgs(companies_with_tafgs)

  expect_equal(result$rank, c(1, 2, 3))
  expect_equal(result$tafgs, c(300, 250, 200))
})

test_that("rank_companies_by_tafgs handles single company", {
  single_company <- tibble::tibble(
    company_name = "Solo",
    ticker = "SOLO",
    moat_score = 4,
    margin_score = 3,
    growth_cagr = 20,
    risk_discount = 0.15
  )

  result <- rank_companies_by_tafgs(single_company)

  expect_equal(result$rank, 1)
  expect_equal(result$tier, "Tier 1")
})

# ==============================================================================
# identify_tafgs_anomalies Tests
# ==============================================================================

test_that("identify_tafgs_anomalies flags extreme high TAFGS", {
  companies <- tibble::tibble(
    company_name = c("HighScore", "Normal"),
    moat_score = c(5, 4),
    margin_score = c(5, 3),
    growth_cagr = c(50, 20),
    risk_discount = c(0.05, 0.15),
    tafgs = c(1187.5, 204)  # Pre-calculated
  )

  anomalies <- identify_tafgs_anomalies(companies)

  expect_true(length(anomalies$extreme_high) >= 1)
  expect_equal(anomalies$extreme_high[[1]]$company, "HighScore")
})

test_that("identify_tafgs_anomalies flags extreme low TAFGS", {
  companies <- tibble::tibble(
    company_name = c("LowScore", "Normal"),
    moat_score = c(1, 4),
    margin_score = c(1, 3),
    growth_cagr = c(3, 20),
    risk_discount = c(0.10, 0.15),
    tafgs = c(2.7, 204)  # Pre-calculated
  )

  anomalies <- identify_tafgs_anomalies(companies)

  expect_true(length(anomalies$extreme_low) >= 1)
  expect_equal(anomalies$extreme_low[[1]]$company, "LowScore")
})

test_that("identify_tafgs_anomalies flags single driver high", {
  companies <- tibble::tibble(
    company_name = "GrowthDriven",
    moat_score = 2,
    margin_score = 2,
    growth_cagr = 60,  # Very high growth
    risk_discount = 0.10,
    tafgs = 216  # (2×2) × 60 × 0.9 = 216
  )

  anomalies <- identify_tafgs_anomalies(companies)

  expect_true(length(anomalies$single_driver_high) >= 1)
})

test_that("identify_tafgs_anomalies flags inconsistent components", {
  # High moat, low margin
  companies1 <- tibble::tibble(
    company_name = "Inconsistent1",
    moat_score = 4.5,
    margin_score = 2.0,
    growth_cagr = 20,
    risk_discount = 0.15,
    tafgs = 153
  )

  anomalies1 <- identify_tafgs_anomalies(companies1)
  expect_true(length(anomalies1$inconsistent_components) >= 1)

  # Low moat, high margin
  companies2 <- tibble::tibble(
    company_name = "Inconsistent2",
    moat_score = 2.0,
    margin_score = 4.5,
    growth_cagr = 20,
    risk_discount = 0.15,
    tafgs = 153
  )

  anomalies2 <- identify_tafgs_anomalies(companies2)
  expect_true(length(anomalies2$inconsistent_components) >= 1)
})

test_that("identify_tafgs_anomalies handles clean data", {
  # Use moderate TAFGS values (5-100 range) that won't trigger anomalies
  # TAFGS = (moat × margin) × growth × (1 - risk)
  # Example: (3 × 3) × 10 × 0.8 = 72
  companies <- tibble::tibble(
    company_name = c("A", "B", "C"),
    moat_score = c(3, 3, 3),
    margin_score = c(3, 2.5, 2),
    growth_cagr = c(10, 12, 15),
    risk_discount = c(0.20, 0.20, 0.20),
    tafgs = c(72, 72, 72)
  )

  anomalies <- identify_tafgs_anomalies(companies)

  expect_equal(length(anomalies$extreme_high), 0)
  expect_equal(length(anomalies$extreme_low), 0)
  expect_equal(length(anomalies$single_driver_high), 0)
  expect_equal(length(anomalies$inconsistent_components), 0)
})

test_that("identify_tafgs_anomalies handles NA TAFGS gracefully", {
  companies <- tibble::tibble(
    company_name = c("Valid", "Invalid"),
    tafgs = c(250, NA)
  )

  anomalies <- identify_tafgs_anomalies(companies)

  # Should not error, and should only analyze valid row
  expect_type(anomalies, "list")
})

# ==============================================================================
# create_tafgs_summary_table Tests
# ==============================================================================

test_that("create_tafgs_summary_table formats top 20", {
  # Create 25 companies
  companies <- tibble::tibble(
    rank = 1:25,
    tier = c(rep("Tier 1", 5), rep("Tier 2", 5), rep("Tier 3", 10), rep("Outside Top 20", 5)),
    company_name = paste0("Company", 1:25),
    ticker = paste0("C", 1:25),
    segment = rep("Compute", 25),
    moat_score = seq(5, 3, length.out = 25),
    margin_score = seq(5, 3, length.out = 25),
    growth_cagr = seq(30, 10, length.out = 25),
    risk_discount = seq(0.10, 0.30, length.out = 25),
    tafgs = seq(600, 100, length.out = 25)
  )

  result <- create_tafgs_summary_table(companies)

  expect_s3_class(result, "tbl_df")
  expect_equal(nrow(result), 20)  # Only top 20
  expect_true("Rank" %in% names(result))
  expect_true("Tier" %in% names(result))
  expect_true("TAFGS" %in% names(result))
})

test_that("create_tafgs_summary_table rounds numeric values", {
  companies <- tibble::tibble(
    rank = 1,
    tier = "Tier 1",
    company_name = "Test",
    ticker = "TST",
    segment = "Compute",
    moat_score = 4.567,
    margin_score = 3.891,
    growth_cagr = 25.432,
    risk_discount = 0.1543,
    tafgs = 345.678
  )

  result <- create_tafgs_summary_table(companies)

  expect_equal(result$TAFGS, 345.7)
  expect_equal(result$Moat, 4.57)
  expect_equal(result$Margin, 3.89)
  expect_equal(result$`Growth (%)`, 25.4)
  expect_equal(result$`Risk (%)`, 15.4)  # Converted to percentage
})

test_that("create_tafgs_summary_table renames columns for readability", {
  companies <- tibble::tibble(
    rank = 1,
    tier = "Tier 1",
    company_name = "Test",
    ticker = "TST",
    segment = "Compute",
    moat_score = 4,
    margin_score = 3,
    growth_cagr = 20,
    risk_discount = 0.15,
    tafgs = 204
  )

  result <- create_tafgs_summary_table(companies)

  expect_equal(names(result),
               c("Rank", "Tier", "Company", "Ticker", "Segment", "TAFGS",
                 "Moat", "Margin", "Growth (%)", "Risk (%)"))
})

# ==============================================================================
# Integration Tests
# ==============================================================================

test_that("Full workflow: calculate → rank → identify anomalies → summarize", {
  # 1. Create mock companies
  companies <- tibble::tibble(
    company_name = c("HighGrowth", "Balanced", "ValuePlay", "RiskyBet", "LowPerformer"),
    ticker = c("HG", "BAL", "VAL", "RISK", "LOW"),
    segment = rep("Compute", 5),
    moat_score = c(4.5, 4.0, 3.5, 2.0, 2.0),
    margin_score = c(4.0, 4.0, 4.5, 3.0, 1.5),
    growth_cagr = c(35, 25, 18, 45, 8),
    risk_discount = c(0.15, 0.15, 0.10, 0.35, 0.20)
  )

  # 2. Rank companies
  ranked <- rank_companies_by_tafgs(companies)

  expect_equal(nrow(ranked), 5)
  expect_true(all(ranked$rank %in% 1:5))
  expect_true(all(ranked$tier == "Tier 1"))

  # 3. Identify anomalies
  anomalies <- identify_tafgs_anomalies(ranked)

  expect_type(anomalies, "list")
  expect_true(all(c("extreme_high", "extreme_low", "single_driver_high", "inconsistent_components") %in% names(anomalies)))

  # 4. Create summary table
  summary <- create_tafgs_summary_table(ranked)

  expect_equal(nrow(summary), 5)
  expect_true("TAFGS" %in% names(summary))
  expect_true(all(summary$Rank %in% 1:5))
})

test_that("TAFGS scores are reasonable for realistic company profiles", {
  # NVIDIA-like: high moat, high margin, strong growth
  nvidia_like <- calculate_tafgs(4.5, 4.5, 30, 0.12)
  expect_true(nvidia_like > 300)

  # AMD-like: medium moat, medium margin, good growth
  amd_like <- calculate_tafgs(3.5, 3.5, 25, 0.18)
  expect_true(amd_like > 200 && amd_like < 300)

  # Intel-like: declining, lower growth
  intel_like <- calculate_tafgs(3.0, 3.0, 12, 0.25)
  expect_true(intel_like < 100)
})
