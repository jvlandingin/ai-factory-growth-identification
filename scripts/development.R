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

gemini_llm_clone$register_tool(ellmer::google_tool_web_search())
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
