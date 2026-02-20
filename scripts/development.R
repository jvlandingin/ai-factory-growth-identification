market_mapping$result$representative_companies

market_mapping$result |>
  select(segment_name, representative_companies) |>
  mutate(
    count = map_dbl(
      .x = representative_companies,
      .f = n_distinct
    )
  )

library(tidyr)
market_mapping$result |>
  select(segment_name, representative_companies) |>
  unnest_longer(col = representative_companies) |>
  unnest_wider(col = representative_companies)

market_mapping$result |>
  select(segment_name, estimated_cagr, cagr_derivation)

market_mapping$result$market_research

market_mapping$result |>
  unnest_wider(col = market_research)


# company universe -------------------------------------------------------

tar_load(company_universe_enriched)

company_universe_enriched |> glimpse()

company_universe_enriched |>
  count(data_quality)


company_universe_enriched <-
  company_universe_enriched |>
  distinct()


company_universe_enriched |>
  select(financial_data) |>
  unnest_wider(financial_data) |>
  select(ticker, api_errors, data_errors)

# incomplete data --------------------------------------------------------
tickers_with_incomplete_data <-
  company_universe_enriched |>
  distinct() |>
  filter(data_quality == "Incomplete")


tickers_with_incomplete_data |>
  distinct(ticker, .keep_all = TRUE) |>
  select(financial_data) |>
  unnest_wider(financial_data) |>
  select(ticker, income_statement, balance_sheet, profile) |>
  print(n = 100)


ticker <- "ASTK"
years <- 3
# Option 1
fetch_company_financials <- function(ticker, years = 3) {
  # Try FMP first
  fmp_result <- tryCatch(fmp_fetch_company_data(ticker, years), error = \(e) {
    NULL
  })

  if (!is.null(fmp_result)) {
    return(fmp_result)
  }

  # Fallback to Yahoo via tidyquant
  tidyquant::tq_get(ticker, get = "financials") # Gets income statement, balance sheet, cash flow
}


library(quantmod)
getFinancials(ticker, src = "google") # Free, works for ORCL, AVGO, etc.

# try alpha vantage ------------------------------------------------------

library(httr2)

fetch_alpha_vantage <- function(
  ticker,
  api_key = Sys.getenv("AV_API_KEY")
) {
  base_url <- "https://www.alphavantage.co/query"

  income_statement <- request(base_url) |>
    req_url_query(
      `function` = "INCOME_STATEMENT",
      symbol = ticker,
      apikey = api_key
    ) |>
    req_perform() |>
    resp_body_json()

  Sys.sleep(5)
  balance_sheet <- request(base_url) |>
    req_url_query(
      `function` = "BALANCE_SHEET",
      symbol = ticker,
      apikey = api_key
    ) |>
    req_perform() |>
    resp_body_json()

  list(
    income_statement = income_statement,
    balance_sheet = balance_sheet
  )
}

# Example usage:
result <- fetch_alpha_vantage("ORCL")
result$income_statement$annualReports[1][[1]] |> names()
result$balance_sheet$annualReports[1][[1]] |> names()

# compare ----------------------------------------------------------------

tickers_with_complete_data <-
  company_universe_enriched |>
  distinct() |>
  filter(data_quality == "Complete")


tickers_with_complete_data |>
  select(financial_data) |>
  unnest_wider(financial_data) |>
  select(ticker, balance_sheet) |>
  unnest(balance_sheet) |>
  select(-ticker, -date, -symbol) |>
  colnames()

income_statement_fmp_names <-
  result$income_statement$annualReports[1][[1]] |> names()
income_statement_av_names <-
  tickers_with_complete_data |>
  select(financial_data) |>
  unnest_wider(financial_data) |>
  select(ticker, income_statement) |>
  unnest(income_statement) |>
  select(-ticker, -date, -symbol) |>
  colnames()

income_statement_fmp_names

intersect(income_statement_fmp_names, income_statement_av_names)
setdiff(income_statement_fmp_names, income_statement_av_names)
income_statement_av_names


balance_sheet_fmp_names <-
  result$balance_sheet$annualReports[1][[1]] |> names()
balance_sheet_av_names <-
  tickers_with_complete_data |>
  select(financial_data) |>
  unnest_wider(financial_data) |>
  select(ticker, balance_sheet) |>
  unnest(balance_sheet) |>
  select(-ticker, -date, -symbol) |>
  colnames()

balance_sheet_fmp_names
balance_sheet_av_names
intersect(balance_sheet_fmp_names, balance_sheet_av_names)
setdiff(balance_sheet_fmp_names, balance_sheet_av_names)
