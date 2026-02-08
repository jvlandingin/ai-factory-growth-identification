# Setup file - automatically run before all tests
# This file sources all the R code that needs to be tested

# Load required packages
library(tibble)
library(dplyr)
library(purrr)
library(httr2)
library(glue)
library(readr)

# Source the files under test
source(here::here("R/data/fmp_client.R"))
source(here::here("R/data/financial_metrics.R"))
source(here::here("R/data/company_universe.R"))
