# Setup ------------------------------------------------------------------
library(targets)
library(dplyr)
library(tidyr)

# fetch data -------------------------------------------------------------

tar_load(company_universe_enriched)


# let's go ---------------------------------------------------------------

company_universe_enriched |>
  select(financial_data, data_quality) |>
  unnest_wider(financial_data) |>
  distinct(ticker, income_statement, balance_sheet, data_quality) |>
  count(data_quality)


# check agents web search ------------------------------------------------

tar_load(all_agents)
all_agents$moat$list_tools()

all_agents$market_research$list_tools()


all_agents$market_research$llm_object$get_tools()
all_agents$growth$llm_object$get_tools()

names(all_agents)


# Experiment web search --------------------------------------------------
tar_load(gemini_llm)

gemini_llm_clone <- gemini_llm

gemini_llm_clone$get_tools()

gemini_llm_clone$chat(
  "get news about Prince Andrew's arrest. Provide URLs."
)
gemini_llm_clone_mini <-
  mini007::Agent$new(
    name = "researcher",
    instruction = "research current news with web search about a topic.",
    llm_object = gemini_llm_clone
  )
gemini_llm_clone_mini$invoke(
  "get news about Prince Andrew's arrest. Provide URLs."
)


# check scores -----------------------------------------------------------

all_company_scores |>
  select(scoring_status)


# test -------------------------------------------------------------------

tar_load(company_universe_final)
company_universe_final


cached_tickers_raw <-
  list.files(here::here("data", "financial_cache"))
cached_tickers_filtered <-
  cached_tickers_raw |>
  stringr::str_subset(pattern = "av_")
cached_tickers <-
  cached_tickers_filtered |>
  stringr::str_remove_all(pattern = "av_|fmp_|.rds")

# Check all cache
map(
  .x = cached_tickers_filtered,
  .f = ~ readr::read_rds(here::here(paste0("data/financial_cache/", .x)))
)

tar_load(company_universe_raw)

readr::read_rds("data/financial_cache/av_DELL.rds")


company_universe_final

tar_load(company_universe_backfilled)
company_universe_backfilled |>
  dplyr::count(data_quality, data_source)

tar_load(company_universe_enriched)

company_universe_enriched |>
  select(financial_data) |>
  tidyr::unnest_wider(financial_data) |>
  select(shares_outstanding) |>
  unnest_wider(shares_outstanding) |>
  unnest_longer(commonStockSharesOutstanding)

tar_load(company_universe_enriched)


# check validation -------------------------------------------------------

tar_load(all_company_scores)
tar_load(validated_scores)

all_company_scores |>
  filter(ticker == "INTC") |>
  select(moat_score) |>
  unnest_wider(moat_score)
validated_scores |>
  filter(ticker == "INTC") |>
  select(moat_score) |>
  unnest_wider(moat_score)

validated_scores |>
  filter(ticker == "INTC") |>
  pull(validation_log)


# check ranking ----------------------------------------------------------

tar_load(ranked_companies)
ranked_companies %>%
  filter(ticker == "TSM")

tar_load(all_tafgs_scores)
all_tafgs_scores
tar_load(validated_scores)
validated_scores

validated_scores %>%
  filter(ticker == "TSM") %>%
  as.data.frame()

tar_load(growth_scores)

tar_load(company_universe_final)
company_universe_final

existing_tickers <-
  list.files("data/financial_cache") %>%
  stringr::str_remove_all(pattern = "av_|fmp_|.rds") %>%
  unique()

tar_load(company_universe_backfilled)
company_universe_backfilled %>%
  distinct(ticker)
