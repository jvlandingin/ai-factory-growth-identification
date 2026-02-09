# Setup file - automatically run before all tests
# This file sources all the R code that needs to be tested

# Load required packages
library(tibble)
library(dplyr)
library(purrr)
library(httr2)
library(glue)
library(readr)

# Load project configuration
test_config <- config::get()

# Source the files under test
source(here::here("R/data/fmp_client.R"))
source(here::here("R/data/financial_metrics.R"))
source(here::here("R/data/company_universe.R"))

# Source Phase 3 scoring modules
source(here::here("R/scoring/margin_scoring.R"))
source(here::here("R/scoring/moat_scoring.R"))
source(here::here("R/scoring/risk_adjustment.R"))
source(here::here("R/scoring/growth_forecasting.R"))
source(here::here("R/scoring/tafgs_calculation.R"))

# Helper: Check if API tests should run
should_run_api_tests <- function() {
  isTRUE(test_config$run_api_tests)
}

# Helper: Check if LLM tests should run
should_run_llm_tests <- function() {
  isTRUE(test_config$run_llm_tests)
}
