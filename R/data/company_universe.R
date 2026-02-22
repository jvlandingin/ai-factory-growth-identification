# Company Universe - Company Identification and Management
# Functions for building and managing the company universe for AI Factory analysis

#' Extract Company Universe from Market Mapping
#'
#' @description
#' Extracts representative companies directly from market mapping output, avoiding
#' redundant LLM call to re-identify the same companies.
#'
#' @param market_mapping_result Tibble from market mapping with representative_companies column
#'
#' @return Tibble with columns:
#'   - company_id: Unique integer identifier
#'   - company_name: Company name
#'   - ticker: Stock ticker symbol (uppercase)
#'   - segment: AI Factory segment (may have duplicates if company spans segments)
#'   - exposure_rationale: Why company belongs in segment
#'   - status: Processing status (active)
#'
#' @export
extract_companies_from_market_mapping <- function(market_mapping_result) {
  universe <- market_mapping_result %>%
    dplyr::select(segment_name, representative_companies) %>%
    tidyr::unnest(representative_companies) %>%
    unnest_wider(col = representative_companies) |>
    dplyr::transmute(
      company_id = dplyr::row_number(),
      company_name = company,
      ticker = toupper(ticker),
      segment = segment_name,
      exposure_rationale = rationale,
      status = "active",
      added_date = Sys.Date()
    )

  message(glue::glue(
    "✓ Extracted {nrow(universe)} companies from market mapping"
  ))

  universe
}

#' Build Company Universe from Agent Output
#'
#' Takes the output from the Company Ingestion Agent and creates a structured
#' company universe tibble ready for financial data enrichment and scoring.
#'
#' @description
#' This function processes the raw agent output and structures it into a clean
#' tibble format. It validates ticker symbols, assigns unique IDs, and prepares
#' the data structure for downstream financial analysis.
#'
#' @param agent_output Tibble from run_company_ingestion_agent()
#'
#' @return Tibble with columns:
#'   - company_id: Unique integer identifier
#'   - company_name: Official company name
#'   - ticker: Stock ticker symbol (uppercase)
#'   - exchange: Stock exchange (NYSE, NASDAQ, etc.)
#'   - market_cap_tier: Size classification (Mega/Large/Mid/Small)
#'   - segment: AI Factory segment (Infrastructure/Compute/Networking/Power/Software)
#'   - ai_exposure_level: Exposure level (High/Medium)
#'   - exposure_rationale: Brief explanation of AI Factory revenue linkage
#'   - status: Processing status (active/pending/excluded)
#'
#' @details
#' **Assumptions:**
#' - Ticker symbols are valid and tradeable on major exchanges
#' - Market cap tiers are agent-assigned, not verified against actual data
#' - AI exposure levels are qualitative assessments, not precise revenue %
#'
#' **Purpose:**
#' Creates the foundation dataset for the entire scoring pipeline. All downstream
#' analysis depends on this company universe.
#'
#' @examples
#' \dontrun{
#' agent <- create_company_ingestion_agent(llm)
#' agent_output <- run_company_ingestion_agent(agent, market_mapping)
#' universe <- build_company_universe(agent_output)
#' }
#'
#' @export
build_company_universe <- function(agent_output) {
  # Validate input
  if (!is.data.frame(agent_output)) {
    stop("agent_output must be a data frame or tibble")
  }

  required_cols <- c(
    "company_name",
    "ticker",
    "segment",
    "ai_exposure_level"
  )
  missing_cols <- setdiff(required_cols, names(agent_output))
  if (length(missing_cols) > 0) {
    stop(glue::glue(
      "Missing required columns: {paste(missing_cols, collapse = ', ')}"
    ))
  }

  # Build universe
  universe <- agent_output %>%
    dplyr::mutate(
      company_id = dplyr::row_number(),
      ticker = toupper(ticker),
      status = "active",
      added_date = Sys.Date()
    ) %>%
    dplyr::select(
      company_id,
      company_name,
      ticker,
      exchange,
      market_cap_tier,
      segment,
      ai_exposure_level,
      exposure_rationale,
      status,
      added_date
    )

  message(glue::glue(
    "✓ Built company universe with {nrow(universe)} companies"
  ))

  universe
}

#' Enrich Universe with Financial Data
#'
#' Fetches financial data for all companies in the universe and merges it with
#' the company information. This creates the complete dataset for scoring.
#'
#' @description
#' Iterates through the company universe, fetches financial data via tidyquant,
#' and creates financial summaries. Handles fetch failures gracefully by marking
#' data quality status.
#'
#' @param universe Tibble from extract_companies_from_market_mapping()
#' @param years Number of years of historical financial data to fetch (default 3)
#' @param parallel Use parallel processing for faster fetching (default TRUE)
#'
#' @return Tibble combining universe data with financial metrics:
#'   - All original universe columns
#'   - market_cap_tier: Derived from actual market cap (Mega/Large/Mid/Small)
#'   - market_cap_billions: Actual market cap from financial data
#'   - operating_margin_pct: Current operating margin (TTM)
#'   - margin_yoy_change_bps: Year-over-year margin change in basis points
#'   - margin_trend: Expanding/Stable/Compressing
#'   - revenue_cagr_3y: 3-year historical revenue CAGR
#'   - revenue_trend: Accelerating/Stable/Decelerating
#'   - data_quality: Complete/Incomplete (flags missing data)
#'   - financial_data: Nested list with full financial objects
#'
#' @details
#' **Assumptions:**
#' - Yahoo Finance data via tidyquant is sufficiently accurate for analysis
#' - Quarterly financial data is available for TTM calculations
#' - Operating margin = Operating Income / Revenue (GAAP definition)
#'
#' **Data Quality:**
#' Companies with incomplete financial data are flagged but not excluded.
#' Downstream agents must handle NA values appropriately.
#'
#' **Performance:**
#' With parallel=TRUE, fetches ~4 companies simultaneously. Expect ~30 seconds
#' for 30 companies, ~2 minutes for 50 companies.
#'
#' @examples
#' \dontrun{
#' universe <- build_company_universe(agent_output)
#' enriched <- enrich_universe_with_financials(universe, years = 3, parallel = TRUE)
#' }
#'
#' @export
enrich_universe_with_financials <- function(
  universe,
  years = 3,
  parallel = TRUE
) {
  # Deduplicate tickers to avoid redundant API calls
  unique_tickers <- unique(universe$ticker)

  # Load cached FMP data to avoid redundant API calls
  cached_fmp <- cache_read_all("fmp")
  cached_tickers <- intersect(names(cached_fmp), unique_tickers)
  uncached_tickers <- setdiff(unique_tickers, cached_tickers)

  if (length(cached_tickers) > 0) {
    message(glue::glue(
      "Loaded {length(cached_tickers)} tickers from FMP cache, fetching {length(uncached_tickers)} remaining..."
    ))
  } else {
    message(glue::glue(
      "Fetching financial data for {length(unique_tickers)} unique tickers ({nrow(universe)} total rows)..."
    ))
  }

  # Fetch only uncached tickers from FMP API
  if (length(uncached_tickers) > 0) {
    new_financials <- fetch_multiple_financials(
      uncached_tickers,
      years = years,
      parallel = parallel
    )

    # Save newly fetched data to cache
    for (tkr in names(new_financials)) {
      cache_write(tkr, "fmp", new_financials[[tkr]])
    }
  } else {
    new_financials <- list()
  }

  # Backfill shares_outstanding for cached FMP entries that don't have it
  needs_shares <- cached_tickers[
    purrr::map_lgl(cached_fmp[cached_tickers], ~ is.null(.x$shares_outstanding))
  ]
  if (length(needs_shares) > 0) {
    cli::cli_alert_info(
      "Backfilling shares_outstanding for {length(needs_shares)} cached FMP tickers"
    )
    for (tkr in needs_shares) {
      shares <- tryCatch(
        fmp_get_shares_outstanding(tkr, limit = years),
        error = function(e) NULL
      )
      cached_fmp[[tkr]]$shares_outstanding <- shares
      cache_write(tkr, "fmp", cached_fmp[[tkr]])
    }
  }

  # Combine cached + newly fetched data
  financials_list <- c(cached_fmp[cached_tickers], new_financials)

  # Create financial summaries
  financial_summaries <- purrr::map_dfr(
    names(financials_list),
    function(ticker) {
      create_financial_summary(financials_list[[ticker]])
    }
  )

  # Merge with universe
  enriched <- universe %>%
    dplyr::left_join(
      financial_summaries %>% dplyr::select(-dplyr::any_of("market_cap_tier")),
      by = "ticker"
    ) %>%
    dplyr::mutate(
      # Derive market cap tier from actual financial data
      market_cap_tier = classify_market_cap_tier(market_cap_billions)
    )

  # Add nested financial data for downstream use
  enriched$financial_data <- financials_list[enriched$ticker]

  message(glue::glue("✓ Enriched universe with financial data"))
  message(glue::glue(
    "  Complete data: {sum(enriched$data_quality == 'Complete')} companies"
  ))
  message(glue::glue(
    "  Incomplete data: {sum(enriched$data_quality == 'Incomplete')} companies"
  ))

  enriched
}

#' Backfill Incomplete Tickers with Alpha Vantage Data
#'
#' For tickers where FMP returned incomplete data, fetches from Alpha Vantage,
#' normalizes to FMP schema, and updates the enriched universe.
#'
#' @param enriched_universe Tibble from enrich_universe_with_financials()
#' @param years Number of years of historical data (default 3)
#' @return Same schema as input plus `data_source` column ("FMP" or "Alpha Vantage")
#' @export
backfill_with_alpha_vantage <- function(enriched_universe, years = 3) {
  # Add data_source column — existing rows are all FMP
  enriched_universe$data_source <- "FMP"

  # Identify incomplete tickers
  incomplete <- enriched_universe |>
    dplyr::filter(data_quality == "Incomplete") |>
    dplyr::distinct(ticker) |>
    dplyr::pull(ticker)

  if (length(incomplete) == 0) {
    cli::cli_alert_info("No incomplete tickers to backfill")
    return(enriched_universe)
  }

  # Load cached AV data

  cached_av <- cache_read_all("av")
  # Evict only transient failures (rate limits, missing API key) so they get re-fetched.
  # Keep entries where AV genuinely has no data (no api_errors = not a transient issue).
  cached_av <- purrr::discard(cached_av, ~ {
    has_api_errors <- !is.null(.x$api_errors)
    has_data_errors <- !is.null(.x$data_errors)
    # Transient: has api_errors (rate limit, auth issues) alongside data_errors
    # Permanent: has data_errors but no api_errors (AV simply doesn't cover this ticker)
    has_data_errors && has_api_errors
  })
  cached_tickers <- intersect(names(cached_av), incomplete)
  uncached_tickers <- setdiff(incomplete, cached_tickers)

  if (length(cached_tickers) > 0) {
    cli::cli_alert_info(
      "Loaded {length(cached_tickers)} tickers from AV cache"
    )
  }

  # Apply daily limit to uncached tickers (12/day = 24 API calls, under 25 limit)
  daily_limit <- 12
  if (length(uncached_tickers) > daily_limit) {
    cli::cli_alert_warning(
      "{length(uncached_tickers)} tickers need AV data, fetching {daily_limit} today (daily limit)"
    )
    uncached_tickers <- uncached_tickers[seq_len(daily_limit)]
  }

  cli::cli_h2(
    "Backfilling {length(incomplete)} incomplete tickers from Alpha Vantage ({length(cached_tickers)} cached, {length(uncached_tickers)} to fetch)"
  )

  # Fetch AV data for uncached tickers only
  new_av_financials <- list()
  rate_limited <- FALSE
  for (tkr in uncached_tickers) {
    result <- av_fetch_company_financials(tkr, years = years)
    new_av_financials[[tkr]] <- result
    cache_write(tkr, "av", result)

    # Stop fetching if we hit the daily rate limit
    all_errors <- c(result$api_errors, result$data_errors)
    if (!is.null(all_errors) && any(grepl("rate limit", all_errors, ignore.case = TRUE))) {
      rate_limited <- TRUE
      cli::cli_alert_warning("AV daily rate limit reached — skipping remaining {length(uncached_tickers) - which(uncached_tickers == tkr)} tickers")
      break
    }
    Sys.sleep(1.5) # AV rate limit between tickers
  }

  # Combine cached + newly fetched AV data
  av_financials <- c(cached_av[cached_tickers], new_av_financials)

  # Merge existing stock_data into AV results for market cap calculation
  for (tkr in names(av_financials)) {
    if (!is.null(av_financials[[tkr]]$income_statement)) {
      row_idx <- which(enriched_universe$ticker == tkr)
      existing <- enriched_universe$financial_data[row_idx][[1]]
      av_financials[[tkr]]$stock_data <- existing$stock_data
      av_financials[[tkr]]$profile <- existing$profile
    }
  }

  # Normalize AV column names to match FMP format expected by create_financial_summary
  av_col_map <- c(
    "totalRevenue" = "revenue",
    "fiscalDateEnding" = "fiscalYear"
  )
  for (tkr in names(av_financials)) {
    for (tbl in c("income_statement", "balance_sheet")) {
      if (!is.null(av_financials[[tkr]][[tbl]])) {
        nms <- names(av_financials[[tkr]][[tbl]])
        for (i in seq_along(av_col_map)) {
          nms[nms == names(av_col_map)[i]] <- av_col_map[i]
        }
        names(av_financials[[tkr]][[tbl]]) <- nms
      }
    }
  }

  # Create summaries for successfully fetched tickers
  av_summaries <- purrr::map_dfr(
    names(av_financials),
    function(tkr) {
      create_financial_summary(av_financials[[tkr]])
    }
  )

  # Identify which tickers AV actually improved
  av_complete <- av_summaries |>
    dplyr::filter(data_quality == "Complete") |>
    dplyr::pull(ticker)

  cli::cli_alert_info(
    "{length(av_complete)} of {length(incomplete)} tickers improved by Alpha Vantage"
  )

  if (length(av_complete) == 0) {
    return(enriched_universe)
  }

  # Update rows for successfully backfilled tickers
  summary_cols <- c(
    "market_cap_billions",
    "operating_margin_pct",
    "margin_yoy_change_bps",
    "margin_trend",
    "revenue_cagr_3y",
    "revenue_trend",
    "data_quality"
  )

  for (tkr in av_complete) {
    row_idx <- which(enriched_universe$ticker == tkr)
    av_row <- av_summaries |> dplyr::filter(ticker == tkr)

    for (col in summary_cols) {
      if (col %in% names(av_row)) {
        enriched_universe[[col]][row_idx] <- av_row[[col]]
      }
    }

    # Update market cap tier from new data
    enriched_universe$market_cap_tier[row_idx] <- classify_market_cap_tier(
      av_row$market_cap_billions
    )

    # Merge AV statements into existing financial_data (preserves stock_data, profile)
    existing <- enriched_universe$financial_data[row_idx][[1]]
    existing$income_statement <- av_financials[[tkr]]$income_statement
    existing$balance_sheet <- av_financials[[tkr]]$balance_sheet
    existing$fetch_date <- av_financials[[tkr]]$fetch_date
    existing$api_errors <- NULL
    existing$data_errors <- NULL
    enriched_universe$financial_data[row_idx] <- list(existing)

    # Mark data source
    enriched_universe$data_source[row_idx] <- "Alpha Vantage"
  }

  cli::cli_alert_success("Backfill complete")
  cli::cli_alert_info(
    "Complete: {sum(enriched_universe$data_quality == 'Complete')} | Incomplete: {sum(enriched_universe$data_quality == 'Incomplete')}"
  )

  enriched_universe
}

#' Filter Universe by Quality Criteria
#'
#' Applies quality filters to the enriched universe to ensure only companies
#' with sufficient data quality proceed to scoring.
#'
#' @description
#' Filters out companies that don't meet minimum data quality standards. This
#' prevents scoring failures and ensures results are based on complete information.
#'
#' @param enriched_universe Tibble from enrich_universe_with_financials()
#' @param require_complete_data Require complete financial data (default TRUE)
#' @param min_market_cap_billions Minimum market cap in billions (default 0.5)
#' @param exclude_tickers Vector of tickers to manually exclude (default NULL)
#'
#' @return Filtered tibble with only companies meeting quality criteria
#'
#' @details
#' **Default Filters:**
#' - data_quality == "Complete" (if require_complete_data = TRUE)
#' - market_cap_billions >= min_market_cap_billions
#' - status == "active"
#' - ticker not in exclude_tickers
#'
#' **Purpose:**
#' Ensures scoring pipeline only processes companies with adequate data.
#' Prevents NA propagation and incomplete analysis.
#'
#' @examples
#' \dontrun{
#' filtered <- filter_universe_by_quality(
#'   enriched_universe,
#'   require_complete_data = TRUE,
#'   min_market_cap_billions = 1.0
#' )
#' }
#'
#' @export
filter_universe_by_quality <- function(
  enriched_universe,
  require_complete_data = TRUE,
  min_market_cap_billions = 0.5,
  exclude_tickers = NULL
) {
  original_count <- nrow(enriched_universe)

  filtered <- enriched_universe %>%
    dplyr::filter(status == "active")

  if (require_complete_data) {
    filtered <- filtered %>%
      dplyr::filter(data_quality == "Complete")
  }

  if (!is.null(min_market_cap_billions)) {
    filtered <- filtered %>%
      dplyr::filter(
        !is.na(market_cap_billions),
        market_cap_billions >= min_market_cap_billions
      )
  }

  if (!is.null(exclude_tickers)) {
    filtered <- filtered %>%
      dplyr::filter(!ticker %in% exclude_tickers)
  }

  excluded_count <- original_count - nrow(filtered)

  message(glue::glue("✓ Quality filtering complete"))
  message(glue::glue("  Retained: {nrow(filtered)} companies"))
  message(glue::glue("  Excluded: {excluded_count} companies"))

  filtered
}

#' Get Company by Ticker
#'
#' Retrieves a single company record from the universe by ticker symbol.
#'
#' @description
#' Convenience function for looking up individual companies. Returns full record
#' including financial data if available.
#'
#' @param universe Company universe tibble (from any stage: build/enrich/filter)
#' @param ticker Stock ticker symbol (case-insensitive)
#'
#' @return Single-row tibble with company data, or NULL if not found
#'
#' @examples
#' \dontrun{
#' nvda <- get_company_by_ticker(universe, "NVDA")
#' }
#'
#' @export
get_company_by_ticker <- function(universe, ticker_symbol) {
  result <- universe %>%
    dplyr::filter(toupper(ticker) == toupper(ticker_symbol))

  if (nrow(result) == 0) {
    warning(glue::glue("Ticker '{ticker_symbol}' not found in universe"))
    return(NULL)
  }

  result
}

#' Get Companies by Segment
#'
#' Retrieves all companies in a specific AI Factory segment.
#'
#' @description
#' Filters the universe to a specific segment for segment-level analysis or
#' processing batches.
#'
#' @param universe Company universe tibble
#' @param segment Segment name (Infrastructure/Compute/Networking/Power/Software)
#'
#' @return Tibble with companies in the specified segment
#'
#' @examples
#' \dontrun{
#' compute_companies <- get_companies_by_segment(universe, "Compute Hardware (GPUs/TPUs/ASICs)")
#' }
#'
#' @export
get_companies_by_segment <- function(universe, segment) {
  universe %>%
    dplyr::filter(segment == segment)
}

#' Create Universe Summary
#'
#' Generates a summary report of the company universe for validation and reporting.
#'
#' @description
#' Creates a high-level summary showing distribution across segments, market cap
#' tiers, exposure levels, and data quality. Useful for pipeline validation and
#' understanding universe composition.
#'
#' @param universe Company universe tibble (any stage)
#'
#' @return List with summary statistics:
#'   - total_companies: Total count
#'   - by_segment: Tibble with counts per segment
#'   - by_market_cap_tier: Tibble with counts per tier
#'   - by_exposure_level: Tibble with counts per exposure level
#'   - data_quality_summary: If financial data present, quality statistics
#'
#' @details
#' **Purpose:**
#' Provides visibility into universe composition for quality assurance and
#' reporting. Helps identify over/under-representation of segments or tiers.
#'
#' @examples
#' \dontrun{
#' summary <- create_universe_summary(enriched_universe)
#' print(summary$by_segment)
#' }
#'
#' @export
create_universe_summary <- function(universe) {
  summary <- list(
    total_companies = nrow(universe),
    by_segment = universe %>%
      dplyr::count(segment, name = "count") %>%
      dplyr::arrange(dplyr::desc(count))
  )

  # Add market cap tier summary if available
  if ("market_cap_tier" %in% names(universe)) {
    summary$by_market_cap_tier <- universe %>%
      dplyr::count(market_cap_tier, name = "count") %>%
      dplyr::arrange(dplyr::desc(count))
  }

  # Add exposure level summary if available (legacy field)
  if ("ai_exposure_level" %in% names(universe)) {
    summary$by_exposure_level <- universe %>%
      dplyr::count(ai_exposure_level, name = "count") %>%
      dplyr::arrange(dplyr::desc(count))
  }

  # Add financial data quality summary if available
  if ("data_quality" %in% names(universe)) {
    summary$data_quality_summary <- universe %>%
      dplyr::count(data_quality, name = "count")
  }

  summary
}

#' Export Universe to CSV
#'
#' Saves the company universe to a CSV file for external review or archival.
#'
#' @description
#' Exports the universe excluding nested list columns (like financial_data) to
#' a flat CSV format. Useful for manual review, sharing with stakeholders, or
#' checkpoint archival.
#'
#' @param universe Company universe tibble
#' @param output_path File path for CSV output (default: "data-raw/company_universe.csv")
#'
#' @return Invisibly returns the universe (for piping)
#'
#' @details
#' **Assumptions:**
#' - Output directory exists or can be created
#' - Nested columns (lists) are removed before export
#'
#' @examples
#' \dontrun{
#' universe %>%
#'   filter_universe_by_quality() %>%
#'   export_universe_to_csv("output/final_universe.csv")
#' }
#'
#' @export
export_universe_to_csv <- function(
  universe,
  output_path = "data-raw/company_universe.csv"
) {
  # Remove nested list columns
  flat_universe <- universe %>%
    dplyr::select(
      -dplyr::any_of(c(
        "financial_data",
        "key_drivers",
        "representative_companies"
      ))
    )

  # Ensure output directory exists
  output_dir <- dirname(output_path)
  if (!dir.exists(output_dir)) {
    dir.create(output_dir, recursive = TRUE)
  }

  readr::write_csv(flat_universe, output_path)

  message(glue::glue("✓ Exported universe to {output_path}"))

  invisible(universe)
}
