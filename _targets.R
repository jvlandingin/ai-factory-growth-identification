# Load packages required to define the pipeline:
library(targets)
library(tarchetypes) # Load other packages as needed.

# Set target options:
tar_option_set(
  packages = c(
    # Core tidyverse
    "tibble", "dplyr", "purrr", "tidyr", "stringr", "readr",
    # Financial data
    "tidyquant", "httr2", "lubridate",
    # Multi-agent & LLM
    "mini007", "ellmer",
    # Utilities
    "glue", "jsonlite"
  )
)

# Run the R scripts in the R/ folder with your custom functions:
tar_source()

# Replace the target list below with your own:
list(
  tar_target(
    name = gemini_llm,
    command = create_llm()
  )
)
