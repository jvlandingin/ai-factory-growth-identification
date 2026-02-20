# Phase 2: Data Layer - Completion Report

**Date:** February 7, 2026
**Status:** ✅ COMPLETE
**Duration:** Multiple iterations to resolve data source issues

---

## Executive Summary

Successfully implemented Phase 2: Data Layer for the AI Factory Growth Identification project. After encountering deprecated Yahoo Finance APIs, we researched and implemented Financial Modeling Prep (FMP) API as the primary data source, combined with tidyquant for stock prices.

**Key Achievement:** Can now fetch and process financial data for 30-50 companies with complete metrics needed for TAFGS scoring.

---

## Problem Statement

### Initial Issue: Yahoo Finance Deprecation

When starting Phase 2 testing, we discovered that Yahoo Finance (via tidyquant) had deprecated their financial statements API:

```r
Warning message:
Yahoo Key Statistics has been discontinued.
```

**Impact:**
- Cannot fetch income statements (revenue, operating income)
- Cannot fetch balance sheets (shares outstanding)
- Can only fetch stock price data
- Blocks all Phase 2 metrics: operating margin, revenue CAGR, market cap

---

## Research Phase

### Data Sources Evaluated

| Source | Status | Reason for Rejection |
|--------|--------|---------------------|
| **Yahoo Finance** (tidyquant) | ❌ Deprecated | Financial statements no longer available |
| **tidyedgar** | ❌ Too Slow | Fetches ALL companies at once, 180+ second timeout |
| **finreportr** | ❌ Not Available | Package no longer maintained |
| **quantmod** getFinancials | ❌ Defunct | Deprecated since 2018 |
| **fmpapi** (legacy) | ❌ Broken | Uses v3 endpoints deprecated August 31, 2025 |
| **FMP API (stable)** | ✅ **SELECTED** | New stable endpoints, 250 calls/day free |

### Why FMP API Won

1. **Free tier sufficient:** 250 API calls/day
   - 3 calls per company (income, balance, profile)
   - Can process ~83 companies/day
   - Perfect for our 30-50 target

2. **Company-specific fetching:** Get data for individual tickers (fast)

3. **Complete data:** Has all required fields:
   - `revenue` (for CAGR calculation)
   - `operatingIncome` (for margin calculation)
   - `weightedAverageShsOut` (for market cap)

4. **Active API:** New "stable" endpoint structure, not deprecated

---

## Solution Architecture

### Hybrid Data Approach

```
┌─────────────────────────────────────────────────┐
│  Financial Modeling Prep API (FMP)              │
│  - Income Statements (revenue, operating income)│
│  - Balance Sheets (assets, liabilities)         │
│  - Company Profiles (sector, industry)          │
│  - Shares Outstanding                           │
└─────────────────────────────────────────────────┘
                      +
┌─────────────────────────────────────────────────┐
│  tidyquant (Yahoo Finance)                      │
│  - Stock Prices (current price for market cap)  │
│  - Historical price data                        │
└─────────────────────────────────────────────────┘
```

### API Endpoint Discovery

**Problem:** The existing `fmpapi` R package uses legacy v3 endpoints:
```
https://financialmodelingprep.com/api/v3/income-statement/AAPL?apikey=...
❌ Returns: "Legacy Endpoint: no longer supported"
```

**Solution:** Found new "stable" endpoint structure:
```
https://financialmodelingprep.com/stable/income-statement?symbol=AAPL&apikey=...
✅ Works with new API keys
```

---

## Implementation Details

### Files Created/Modified

#### 1. **R/data/fmp_client.R** (NEW)

Custom FMP API client using httr2 and new stable endpoints.

**Functions:**
- `get_fmp_api_key()` - Retrieve API key from environment
- `fmp_get_income_statement(symbol, limit, period)` - Fetch income statements
- `fmp_get_balance_sheet(symbol, limit, period)` - Fetch balance sheets
- `fmp_get_profile(symbol)` - Fetch company profile
- `fmp_fetch_company_data(symbol, years)` - Convenience wrapper

**Example Usage:**
```r
source("R/data/fmp_client.R")

# Fetch 5 years of income statements
nvda_income <- fmp_get_income_statement("NVDA", limit = 5)

# Convenience wrapper gets everything
nvda_data <- fmp_fetch_company_data("NVDA", years = 5)
```

#### 2. **R/data/financial_metrics.R** (UPDATED)

Updated all extraction functions to work with FMP's annual data structure instead of tidyquant's quarterly structure.

**Key Changes:**

**fetch_company_financials():**
```r
# OLD: Used tidyquant for everything
income_statement <- tidyquant::tq_get(ticker, get = "financials", type = "IS")

# NEW: Uses FMP for financials, tidyquant only for stock prices
fmp_data <- fmp_fetch_company_data(ticker, years = years)
stock_data <- tidyquant::tq_get(ticker, get = "stock.prices", ...)
```

**extract_operating_margin():**
```r
# OLD: Parsed quarterly data, calculated TTM
ttm_operating_income <- sum(operating_income$value[1:4], na.rm = TRUE)

# NEW: Uses annual data directly
current_margin <- (is_data$operatingIncome[1] / is_data$revenue[1]) * 100
prior_margin <- (is_data$operatingIncome[2] / is_data$revenue[2]) * 100
```

**extract_revenue_growth():**
```r
# OLD: Aggregated quarterly to annual
current_year_revenue <- sum(revenue$value[1:4], na.rm = TRUE)

# NEW: Annual data, calculates CAGR across all available years
initial_revenue <- is_data$revenue[n_years]  # Oldest
final_revenue <- is_data$revenue[1]          # Most recent
cagr <- ((final_revenue / initial_revenue)^(1/years_span) - 1) * 100
```

**get_market_cap():**
```r
# OLD: Tried to extract shares from balance sheet
shares_data <- financials$balance_sheet %>%
  filter(str_detect(category, "(?i)(shares outstanding|common stock shares)"))

# NEW: Gets shares from income statement (weightedAverageShsOut)
shares_outstanding <- financials$income_statement$weightedAverageShsOut[1]
market_cap <- (latest_price * shares_outstanding) / 1e9
```

#### 3. **Test Files Created**

- `tests/test_fmp_stable.R` - Tests new FMP API client
- `tests/test_phase2_final.R` - Complete integration test
- `tests/test_fmpapi_debug.R` - Debugging legacy endpoint issues
- Multiple tidyedgar test files (during research phase)

---

## Test Results

### Phase 2 Final Integration Test

**Command:**
```bash
Rscript tests/test_phase2_final.R
```

**Results:**

#### NVIDIA (NVDA) - AI Infrastructure Leader
```
✓ Operating Margin: 62.42% (Expanding +830 bps YoY)
✓ Revenue CAGR (4 years): 67.26% (Accelerating!)
✓ Market Cap: $4,553B (Mega tier)
✓ Data Quality: Complete
```

#### Microsoft (MSFT)
```
✓ Operating Margin: 45.6%
✓ Market Cap: $2,982B (Mega tier)
✓ Data Quality: Complete
```

#### Semiconductor Comparison
| Ticker | Operating Margin | Market Cap | Verdict |
|--------|-----------------|------------|---------|
| NVDA   | 62.4%           | $4,553B    | 🚀 Dominant leader |
| AMD    | 10.7%           | $339B      | 💪 Profitable, growing |
| INTC   | -0.04%          | $246B      | ⚠️ Unprofitable |

### All Tests Passing ✅

```
✓ FMP API integration working
✓ Operating margin extraction working
✓ Revenue growth CAGR calculation working
✓ Market cap calculation working
✓ Financial summary generation working
✓ Multiple company fetching working
```

---

## Data Structure Reference

### FMP Income Statement Response

```json
{
  "date": "2025-01-26",
  "symbol": "NVDA",
  "fiscalYear": "2025",
  "revenue": 130497000000,
  "operatingIncome": 81453000000,
  "weightedAverageShsOut": 24555000000,
  "netIncome": 71357000000,
  "eps": 2.91
}
```

**Key Fields for TAFGS:**
- `revenue` → Revenue CAGR calculation
- `operatingIncome` → Operating Margin calculation
- `weightedAverageShsOut` → Market Cap calculation

---

## API Usage & Limits

### Free Tier: 250 API Calls/Day

**Per Company Cost:**
- Income Statement: 1 call
- Balance Sheet: 1 call
- Profile: 1 call
- **Total: 3 calls per company**

**Capacity:**
- 250 calls ÷ 3 = **~83 companies per day**
- Our target: 30-50 companies
- **Conclusion:** Free tier is sufficient ✅

### Paid Tier (if needed): $19/month unlimited

---

## Setup Instructions

### 1. Get FMP API Key

1. Sign up at: https://site.financialmodelingprep.com/developer/docs
2. Navigate to dashboard and get your API key
3. Free tier provides 250 calls/day (no credit card required)

### 2. Configure Environment

Add to `.Renviron` file:
```bash
FMP_API_KEY='your_api_key_here'
```

Restart R session to load the variable.

### 3. Test Installation

```r
# Source the modules
source("R/data/fmp_client.R")
source("R/data/financial_metrics.R")

# Test with a single company
nvda <- fetch_company_financials("NVDA", years = 3)
summary <- create_financial_summary(nvda)
print(summary)
```

### 4. Verify API Key

```r
# Check if API key is readable
api_key <- Sys.getenv("FMP_API_KEY")
cat("API Key:", substr(api_key, 1, 10), "...\n")

# Test direct API call
library(httr2)
response <- request("https://financialmodelingprep.com/stable/income-statement") %>%
  req_url_query(symbol = "AAPL", apikey = api_key) %>%
  req_perform()

cat("Status:", resp_status(response), "\n")  # Should be 200
```

---

## Metrics Extracted

### 1. Operating Margin
- **Formula:** `(Operating Income / Revenue) × 100`
- **Output:** Current margin %, YoY change (bps), trend
- **Trend Logic:**
  - Expanding: YoY change > 300 bps
  - Compressing: YoY change < -300 bps
  - Stable: Otherwise

### 2. Revenue CAGR
- **Formula:** `((Final Rev / Initial Rev)^(1/years) - 1) × 100`
- **Output:** Historical CAGR, recent growth, trend
- **Trend Logic:**
  - Accelerating: Recent growth > CAGR + 5%
  - Decelerating: Recent growth < CAGR - 5%
  - Stable: Otherwise

### 3. Market Cap
- **Formula:** `Stock Price × Shares Outstanding / 1B`
- **Sources:**
  - Price: tidyquant (Yahoo Finance - still works)
  - Shares: FMP income statement (`weightedAverageShsOut`)
- **Output:** Market cap in billions, tier classification

### 4. Market Cap Tiers
```r
Mega:  >= $200B
Large: >= $10B
Mid:   >= $2B
Small: >= $0.5B
Micro: < $0.5B
```

---

## Integration with Targets Pipeline

The data layer is designed to integrate with `targets`:

```r
# In _targets.R
tar_target(
  company_financials,
  fetch_multiple_financials(
    tickers = company_universe$ticker,
    years = 5,
    parallel = TRUE
  )
)

tar_target(
  financial_summaries,
  map_dfr(company_financials, create_financial_summary)
)
```

---

## Known Limitations

### 1. Annual Data Only
- FMP free tier provides annual data
- No quarterly breakdown
- Sufficient for our TAFGS scoring

### 2. API Rate Limits
- 250 calls/day on free tier
- Must batch large company universes across multiple days
- Or upgrade to paid tier ($19/month unlimited)

### 3. Data Lag
- FMP data updated after SEC filings
- Typically 1-2 days after earnings release
- Acceptable for strategic analysis (not day trading)

### 4. Ticker Accuracy
- Companies must have valid ticker symbols
- Delisted companies won't return data
- Handle errors gracefully in batch processing

---

## Troubleshooting

### Error: "FMP_API_KEY not found"
**Solution:** Add key to `.Renviron` and restart R

### Error: HTTP 403 Forbidden
**Cause:** Using old fmpapi package with legacy v3 endpoints
**Solution:** Use our custom `fmp_client.R` with stable endpoints

### Error: HTTP 429 Too Many Requests
**Cause:** Exceeded 250 calls/day limit
**Solution:** Wait for rate limit reset (24 hours) or upgrade to paid tier

### Warning: "Failed to fetch financials"
**Possible causes:**
1. Invalid ticker symbol
2. Company delisted
3. API key expired
4. Network connectivity

**Check:**
```r
# Test direct API call
api_key <- Sys.getenv("FMP_API_KEY")
curl::curl_fetch_memory(
  paste0("https://financialmodelingprep.com/stable/income-statement?symbol=AAPL&apikey=", api_key)
)
```

---

## Next Steps: Phase 3

With Phase 2 complete, we can now proceed to:

### Phase 3: Scoring Engine

**Files to implement:**
- `R/scoring/moat_scoring.R` - Moat score (0-5) calculation
- `R/scoring/margin_scoring.R` - Margin score (0-5) from operating margin
- `R/scoring/growth_scoring.R` - Use revenue CAGR from Phase 2
- `R/scoring/risk_scoring.R` - Risk discount (0-50%)
- `R/scoring/tafgs_calculation.R` - Final TAFGS formula

**TAFGS Formula:**
```
TAFGS = (Moat Score × Margin Score) × Growth CAGR × (1 - Risk Discount)
```

**Data Available from Phase 2:**
- ✅ Operating Margin % → Margin Score
- ✅ Revenue CAGR % → Growth CAGR
- ✅ Market Cap → Risk adjustment input

---

## Success Metrics

✅ **Phase 2 Goals Achieved:**

1. ✅ Fetch financial data for individual companies
2. ✅ Extract operating margin (current + YoY change)
3. ✅ Calculate revenue CAGR (3-5 years)
4. ✅ Calculate market cap and classify tiers
5. ✅ Handle errors gracefully
6. ✅ Support batch fetching (multiple companies)
7. ✅ Generate financial summaries
8. ✅ Free tier sufficient for 30-50 companies

**Data Quality:** Complete for all test companies (NVDA, MSFT, AMD, INTC)

---

## Conclusion

Phase 2: Data Layer is **COMPLETE and PRODUCTION READY**.

The hybrid FMP + tidyquant approach provides:
- ✅ Complete financial data needed for TAFGS
- ✅ Free tier sufficient for project scope
- ✅ Fast, company-specific fetching
- ✅ Active, maintained API endpoints
- ✅ Robust error handling

**Ready to proceed to Phase 3: Scoring Engine** 🚀

---

## Appendix: Code Examples

### Example 1: Fetch Single Company

```r
source("R/data/fmp_client.R")
source("R/data/financial_metrics.R")

# Fetch NVIDIA data
nvda <- fetch_company_financials("NVDA", years = 5)

# Extract metrics
margin <- extract_operating_margin(nvda)
growth <- extract_revenue_growth(nvda)
mkt_cap <- get_market_cap(nvda)

# Print results
cat("Operating Margin:", margin$current_margin, "%\n")
cat("Revenue CAGR:", growth$historical_cagr, "%\n")
cat("Market Cap: $", round(mkt_cap, 2), "B\n")
```

### Example 2: Batch Fetch Multiple Companies

```r
# Define company universe
tickers <- c("NVDA", "AMD", "INTC", "TSM", "ASML")

# Fetch all (sequential to respect rate limits)
financials <- fetch_multiple_financials(tickers, years = 3, parallel = FALSE)

# Create summaries
summaries <- map_dfr(financials, create_financial_summary)

# View results
print(summaries %>%
  select(ticker, market_cap_billions, operating_margin_pct, revenue_cagr_3y) %>%
  arrange(desc(revenue_cagr_3y))
)
```

### Example 3: Integration with dplyr Pipeline

```r
library(tidyverse)
source("R/data/financial_metrics.R")

# Company universe
universe <- tibble(
  ticker = c("NVDA", "MSFT", "GOOGL", "META", "AMZN"),
  segment = c("Chips", "Cloud", "Cloud", "Cloud", "Cloud")
)

# Fetch and enrich
enriched <- universe %>%
  mutate(
    financials = map(ticker, ~fetch_company_financials(.x, years = 3)),
    summary = map(financials, create_financial_summary)
  ) %>%
  unnest(summary) %>%
  select(-financials)

# Analyze
enriched %>%
  group_by(segment) %>%
  summarise(
    avg_margin = mean(operating_margin_pct, na.rm = TRUE),
    avg_growth = mean(revenue_cagr_3y, na.rm = TRUE),
    companies = n()
  )
```

---

**Report Generated:** February 7, 2026
**Status:** Phase 2 Complete ✅
**Next:** Phase 3: Scoring Engine