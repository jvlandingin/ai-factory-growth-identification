# Financial Data Cache
# Persistent file-based cache for financial data (FMP + Alpha Vantage).
# Saves per-ticker RDS files to data/financial_cache/ so API calls accumulate
# across pipeline runs instead of re-fetching everything each time.

#' Get Cache Directory Path
#'
#' @return Character path to cache directory (created if needed)
#' @keywords internal
cache_dir <- function() {
  dir <- "data/financial_cache"
  if (!dir.exists(dir)) {
    dir.create(dir, recursive = TRUE)
    cli::cli_alert_info("Created financial cache directory: {.path {dir}}")
  }
  dir
}

#' Get Cache File Path for a Ticker
#'
#' @param ticker Stock ticker symbol
#' @param source Data source identifier ("fmp" or "av")
#' @return Character file path
#' @keywords internal
cache_path <- function(ticker, source) {
  file.path(cache_dir(), paste0(source, "_", ticker, ".rds"))
}

#' Read Cached Financial Data for a Ticker
#'
#' @param ticker Stock ticker symbol
#' @param source Data source identifier ("fmp" or "av")
#' @return Cached data list, or NULL if not cached
#' @keywords internal
cache_read <- function(ticker, source) {
  path <- cache_path(ticker, source)
  if (file.exists(path)) {
    readRDS(path)
  } else {
    NULL
  }
}

#' Write Financial Data to Cache
#'
#' @param ticker Stock ticker symbol
#' @param source Data source identifier ("fmp" or "av")
#' @param data Financial data list to cache
#' @keywords internal
cache_write <- function(ticker, source, data) {
  path <- cache_path(ticker, source)
  saveRDS(data, path)
}

#' List All Cached Tickers for a Source
#'
#' @param source Data source identifier ("fmp" or "av")
#' @return Character vector of ticker symbols
#' @keywords internal
cache_list <- function(source) {
  dir <- cache_dir()
  pattern <- paste0("^", source, "_(.+)\\.rds$")
  files <- list.files(dir, pattern = pattern)
  sub(pattern, "\\1", files)
}

#' Read All Cached Data for a Source
#'
#' @param source Data source identifier ("fmp" or "av")
#' @return Named list of financial data (keyed by ticker), empty list if none
#' @keywords internal
cache_read_all <- function(source) {
  tickers <- cache_list(source)
  if (length(tickers) == 0) return(list())

  result <- purrr::map(tickers, ~ cache_read(.x, source))
  names(result) <- tickers
  result
}
