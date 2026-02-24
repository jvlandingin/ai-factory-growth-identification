# R/reporting/report_agent_runner.R
#
# Functions for invoking ReportAgent to generate LLM narrative sections,
# and for preparing the full data package for the Quarto template.
#
# Architecture note:
#   The report_agent target in Stage 1 (agent_definitions.R) is dead code —
#   it shares gemini_llm with 8 other agents, meaning web search is registered
#   on it non-reproducibly. This module creates a FRESH, isolated LLM for
#   report generation (no web search), ensuring consistent output across runs.
#   All current market data was gathered in Stages 2-4; no new web search needed.

#' Create Isolated Report LLM
#'
#' Creates a fresh LLM instance for report generation without web search
#' registered. This prevents non-reproducible narrative output that would
#' result from using the shared gemini_llm (which has web search registered
#' by multiple other agents via R6 in-place mutation).
#'
#' @return ellmer chat_google object (no tools registered)
#' @export
create_report_llm <- function() {
  create_llm()
}


#' Generate Executive Summary via ReportAgent
#'
#' @param report_agent ReportAgent instance (from create_report_agent())
#' @param final_report List from final_report target
#' @param ranked_companies Tibble from ranked_companies target
#' @return Character string of executive summary in markdown
#' @keywords internal
generate_executive_summary <- function(
  report_agent,
  final_report,
  ranked_companies
) {
  top_5 <- ranked_companies %>%
    dplyr::filter(rank <= 5) %>%
    dplyr::select(
      rank,
      company_name,
      ticker,
      segment,
      tafgs,
      moat_score,
      growth_cagr
    )

  market_context <- final_report$market_mapping %>%
    dplyr::select(segment_name, growth_outlook, estimated_cagr) %>%
    dplyr::mutate(dplyr::across(where(is.numeric), ~ round(.x, 1)))

  universe_total <- final_report$universe_summary$total_companies %||% "N/A"

  prompt <- glue::glue(
    "Generate a one-page Executive Summary for an AI Factory growth equity research report.

**Report Date:** {final_report$report_date}
**Company Universe Screened:** {universe_total} companies

**AI Factory Segment Market Context (2026-2029 estimated CAGR):**
{jsonlite::toJSON(market_context, auto_unbox = TRUE, pretty = TRUE)}

**Top 5 Companies by TAFGS Score:**
{jsonlite::toJSON(top_5, auto_unbox = TRUE, pretty = TRUE)}

Write in clean markdown. Include these subsections:
1. Market Context — 2-3 sentences on the AI Factory buildout opportunity
2. Methodology Overview — 2 sentences on TAFGS and the 4 scoring dimensions
3. Key Findings — Top 5 companies, one sentence thesis per company
4. Investment Implications — 2-3 sentences on portfolio themes

Tone: institutional, analytical, balanced. No hyperbole.
Do NOT include a top-level heading (e.g., '## Executive Summary') — the heading is already in the report template. Start directly with the subsection content.
Do NOT include tables — those are rendered separately by Quarto.
Target length: 300-400 words."
  )

  report_agent$invoke(prompt)
}


#' Generate Tier 1 Company Profile via ReportAgent
#'
#' @param report_agent ReportAgent instance
#' @param company_row Single-row tibble from ranked_companies (rank 1-5)
#' @param validated_row Single-row tibble from validated_scores for this company
#' @return Character string of company profile in markdown
#' @keywords internal
generate_tier1_profile <- function(report_agent, company_row, validated_row) {
  # Extract narratives safely from list columns
  moat_narrative <- tryCatch(
    validated_row$moat_score[[1]]$narrative,
    error = function(e) NULL
  ) %||%
    "N/A"
  margin_narrative <- tryCatch(
    validated_row$margin_score[[1]]$narrative,
    error = function(e) NULL
  ) %||%
    "N/A"
  growth_narrative <- tryCatch(
    validated_row$growth_forecast[[1]]$narrative,
    error = function(e) NULL
  ) %||%
    "N/A"
  risk_narrative <- tryCatch(
    validated_row$risk_discount[[1]]$narrative,
    error = function(e) NULL
  ) %||%
    "N/A"

  prompt <- glue::glue(
    "Write a half-page company profile for an institutional investment research report.

**Company:** {company_row$company_name} ({company_row$ticker})
**Rank:** #{company_row$rank} of 20  |  **Tier:** {company_row$tier}
**AI Factory Segment:** {company_row$segment}

**TAFGS Score Breakdown:**
- Moat Score: {round(company_row$moat_score, 2)} / 5.0
- Margin Score: {round(company_row$margin_score, 2)} / 5.0
- 3Y Growth CAGR: {round(company_row$growth_cagr, 1)}%
- Risk Discount: {round(company_row$risk_discount * 100, 1)}%
- **TAFGS: {round(company_row$tafgs, 1)}**

**Research Narratives (synthesize these; do not quote directly):**
Moat analysis: {moat_narrative}
Margin analysis: {margin_narrative}
Growth forecast: {growth_narrative}
Risk assessment: {risk_narrative}

Write in markdown. Include these subsections:
1. Company Overview — what the company does in the AI Factory ecosystem (2-3 sentences)
2. Investment Thesis — why this company ranks in Tier 1 (3-4 sentences, reference moat and growth)
3. Key Risks — 2-3 bullet points

Tone: professional, balanced, no excessive optimism.
Do NOT include a top-level heading with the company name — the heading is already in the report template. Start directly with the Company Overview subsection.
Do NOT include tables. Target length: 200-250 words."
  )

  Sys.sleep(2) # brief pause between calls to respect rate limits
  report_agent$invoke(prompt)
}


#' Invoke ReportAgent for All Narrative Sections
#'
#' Generates executive summary and 5 Tier 1 company profiles via 6 targeted
#' LLM calls. Uses a fresh, isolated ReportAgent (no web search) for
#' reproducible narrative output.
#'
#' @param report_agent ReportAgent instance from create_report_agent()
#' @param final_report List from final_report target
#' @param ranked_companies Tibble from ranked_companies target
#' @param validated_scores Tibble from validated_scores target
#' @return Named list:
#'   - executive_summary: character (markdown)
#'   - tier1_profiles: named list keyed by ticker (e.g. list(NVDA = "...", ...))
#'   - generated_at: POSIXct
#' @export
invoke_report_agent <- function(
  report_agent,
  final_report,
  ranked_companies,
  validated_scores
) {
  message(
    "Stage 7: Generating report narratives via ReportAgent (6 LLM calls)..."
  )

  # 1. Executive Summary
  message("  [1/6] Executive summary...")
  exec_summary <- tryCatch(
    generate_executive_summary(report_agent, final_report, ranked_companies),
    error = function(e) {
      warning(glue::glue("Executive summary failed: {e$message}"))
      "_Executive summary generation failed. See pipeline logs._"
    }
  )

  # 2-6. Tier 1 profiles (ranks 1-5, in order)
  tier1 <- ranked_companies %>%
    dplyr::filter(rank <= 5) %>%
    dplyr::arrange(rank)

  tier1_profiles <- list()
  for (i in seq_len(nrow(tier1))) {
    company_row <- tier1[i, ]
    ticker <- company_row$ticker
    label <- glue::glue("{company_row$company_name} ({ticker})")
    message(glue::glue("  [{i + 1}/6] {label}..."))

    validated_row <- validated_scores %>%
      dplyr::filter(ticker == !!ticker)

    tier1_profiles[[ticker]] <- if (nrow(validated_row) == 0) {
      warning(glue::glue(
        "No validated scores for {ticker} — skipping profile."
      ))
      glue::glue("_Profile unavailable for {company_row$company_name}._")
    } else {
      tryCatch(
        generate_tier1_profile(report_agent, company_row, validated_row[1, ]),
        error = function(e) {
          warning(glue::glue("Profile failed for {ticker}: {e$message}"))
          glue::glue(
            "_Profile generation failed for {company_row$company_name}. See pipeline logs._"
          )
        }
      )
    }
  }

  message("  Report narratives complete.")
  list(
    executive_summary = exec_summary,
    tier1_profiles = tier1_profiles,
    generated_at = Sys.time()
  )
}


#' Prepare Report Data Package for Quarto Template
#'
#' Assembles all pipeline data and LLM narratives into a single RDS file
#' that the Quarto template reads via params. Also handles the known
#' inconsistent_components anomaly structure (those entries lack a tafgs field).
#'
#' @param final_report List from final_report target
#' @param ranked_companies Tibble from ranked_companies target
#' @param validated_scores Tibble from validated_scores target
#' @param report_narratives List from invoke_report_agent()
#' @param output_dir Directory to write the RDS (default: "reports/report_data")
#' @return Path to the written RDS file (character scalar)
#' @export
prepare_report_data <- function(
  final_report,
  ranked_companies,
  validated_scores,
  report_narratives,
  output_dir = "reports/report_data"
) {
  dir.create(output_dir, recursive = TRUE, showWarnings = FALSE)

  # Normalize inconsistent_components: these entries lack a tafgs field,
  # which causes errors in purrr::map_dfr() downstream. Add NA explicitly.
  anomalies <- final_report$anomalies
  anomalies$inconsistent_components <- purrr::map(
    anomalies$inconsistent_components,
    function(entry) {
      if (is.null(entry$tafgs)) {
        entry$tafgs <- NA_real_
      }
      entry
    }
  )

  report_data <- list(
    top_20 = final_report$top_20,
    anomalies = anomalies,
    market_mapping = final_report$market_mapping,
    universe_summary = final_report$universe_summary,
    report_date = final_report$report_date,
    generated_at = final_report$generated_at,
    ranked_companies = ranked_companies,
    narratives = report_narratives
  )

  output_path <- file.path(
    output_dir,
    glue::glue("report_data_{Sys.Date()}.rds")
  )
  saveRDS(report_data, output_path)
  message(glue::glue("Report data saved: {output_path}"))

  output_path
}
