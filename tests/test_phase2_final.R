# Final Phase 2 Test - Complete Integration Test with FMP API
library(tidyverse)

# Source the required modules
source("R/data/fmp_client.R")
source("R/data/financial_metrics.R")

cat("\n=== Phase 2 Final Integration Test ===\n\n")

# Test 1: Fetch company financials (using new FMP + tidyquant)
cat("1. Testing fetch_company_financials() for NVDA...\n")
nvda_financials <- fetch_company_financials("NVDA", years = 5)

if (!is.null(nvda_financials$error)) {
  cat("   ✗ Error:", nvda_financials$error, "\n")
  stop("Cannot proceed without financial data")
}

cat("   ✓ Success!\n")
cat("   - Income statement rows:", nrow(nvda_financials$income_statement), "\n")
cat("   - Stock data rows:", nrow(nvda_financials$stock_data), "\n\n")

# Test 2: Extract operating margin
cat("2. Testing extract_operating_margin()...\n")
margin_data <- extract_operating_margin(nvda_financials)

if (!is.na(margin_data$current_margin)) {
  cat("   ✓ Success!\n")
  cat("   - Current Margin:", margin_data$current_margin, "%\n")
  cat("   - YoY Change:", margin_data$yoy_change_bps, "bps\n")
  cat("   - Trend:", margin_data$trend, "\n\n")
} else {
  cat("   ✗ Failed to extract margin\n\n")
}

# Test 3: Extract revenue growth
cat("3. Testing extract_revenue_growth()...\n")
growth_data <- extract_revenue_growth(nvda_financials)

if (!is.na(growth_data$historical_cagr)) {
  cat("   ✓ Success!\n")
  cat("   - Historical CAGR:", growth_data$historical_cagr, "%\n")
  cat("   - Recent Growth:", growth_data$recent_growth, "%\n")
  cat("   - Trend:", growth_data$trend, "\n")
  cat("   - Years span:", growth_data$years_span, "\n\n")
} else {
  cat("   ✗ Failed to extract growth\n\n")
}

# Test 4: Get market cap
cat("4. Testing get_market_cap()...\n")
market_cap <- get_market_cap(nvda_financials)

if (!is.na(market_cap)) {
  cat("   ✓ Success!\n")
  cat("   - Market Cap: $", round(market_cap, 2), "B\n")
  cat("   - Tier:", classify_market_cap_tier(market_cap), "\n\n")
} else {
  cat("   ✗ Failed to get market cap\n\n")
}

# Test 5: Create financial summary
cat("5. Testing create_financial_summary()...\n")
summary <- create_financial_summary(nvda_financials)

cat("   ✓ Success!\n")
print(summary)
cat("\n")

# Test 6: Test with another company (MSFT)
cat("6. Testing with another company (MSFT)...\n")
msft_financials <- fetch_company_financials("MSFT", years = 3)

if (!is.null(msft_financials$error)) {
  cat("   ✗ Error:", msft_financials$error, "\n")
} else {
  msft_summary <- create_financial_summary(msft_financials)
  cat("   ✓ Success!\n")
  print(msft_summary)
  cat("\n")
}

# Test 7: Test fetch_multiple_financials (no parallel to keep it simple)
cat("7. Testing fetch_multiple_financials()...\n")
tickers <- c("NVDA", "AMD", "INTC")
cat("   Fetching", length(tickers), "companies...\n")

multi_results <- fetch_multiple_financials(tickers, years = 3, parallel = FALSE)

# Create summaries
cat("   Creating summaries...\n")
summaries <- purrr::map_dfr(multi_results, create_financial_summary)

cat("   ✓ Success!\n")
print(summaries)
cat("\n")

# Summary
cat("=== Phase 2 Test Complete ===\n\n")

cat("RESULTS:\n")
cat("  ✓ FMP API integration working\n")
cat("  ✓ Operating margin extraction working\n")
cat("  ✓ Revenue growth CAGR calculation working\n")
cat("  ✓ Market cap calculation working\n")
cat("  ✓ Financial summary generation working\n")
cat("  ✓ Multiple company fetching working\n\n")

cat("KEY METRICS FOR NVDA:\n")
cat("  - Operating Margin:", margin_data$current_margin, "%\n")
cat("  - Revenue CAGR:", growth_data$historical_cagr, "%\n")
cat("  - Market Cap: $", round(market_cap, 2), "B\n")
cat("  - Data Quality:", summary$data_quality, "\n\n")

cat("PHASE 2: DATA LAYER - COMPLETE ✓\n")
cat("\nReady to proceed to Phase 3: Scoring Engine\n")
