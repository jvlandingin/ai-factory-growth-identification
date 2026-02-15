# TAFGS Calculation Module
# Calculates Total AI Factory Growth Score, ranks companies, identifies anomalies

#' Calculate TAFGS (Total AI Factory Growth Score)
#'
#' Core formula: TAFGS = (Moat × Margin) × Growth × (1 - Risk)
#' Where:
#' - Moat: 0-5 (competitive moat strength)
#' - Margin: 0-5 (normalized operating margin)
#' - Growth: % (3-year AI-driven CAGR forecast)
#' - Risk: 0-0.50 (total risk discount as decimal)
#'
#' @param moat_score Numeric (0-5) moat score
#' @param margin_score Numeric (0-5) margin score
#' @param growth_cagr Numeric growth CAGR % (e.g., 25 for 25%)
#' @param risk_discount Numeric (0-0.50) risk discount as decimal (e.g., 0.15 for 15%)
#' @return Numeric TAFGS score
#' @export
#' @examples
#' calculate_tafgs(4.5, 4.0, 25, 0.15)  # Returns ~153
#' calculate_tafgs(3.0, 3.5, 18, 0.20)  # Returns ~151
calculate_tafgs <- function(moat_score, margin_score, growth_cagr, risk_discount) {
  # Handle NA inputs
  if (any(is.na(c(moat_score, margin_score, growth_cagr, risk_discount)))) {
    warning("NA values in TAFGS calculation")
    return(NA_real_)
  }

  # Validate inputs
  if (moat_score < 0 || moat_score > 5) {
    warning(glue::glue("Moat score {moat_score} out of range [0, 5]"))
    return(NA_real_)
  }

  if (margin_score < 0 || margin_score > 5) {
    warning(glue::glue("Margin score {margin_score} out of range [0, 5]"))
    return(NA_real_)
  }

  if (risk_discount < 0 || risk_discount > 0.50) {
    warning(glue::glue("Risk discount {risk_discount} out of range [0, 0.50]"))
    return(NA_real_)
  }

  # Calculate TAFGS
  quality_multiplier <- moat_score * margin_score
  risk_adjusted_growth <- growth_cagr * (1 - risk_discount)
  tafgs <- quality_multiplier * risk_adjusted_growth

  return(tafgs)
}


#' Calculate TAFGS for Single Company
#'
#' Calculates TAFGS and provides component breakdown for a single company.
#'
#' @param company_scores List or tibble row with fields:
#'   company_name, ticker, segment (optional), moat_score, margin_score,
#'   growth_cagr, risk_discount
#' @return Tibble with TAFGS and component breakdown
#' @export
calculate_company_tafgs <- function(company_scores) {
  # Extract fields
  company_name <- company_scores$company_name %||% "Unknown"
  ticker <- company_scores$ticker %||% NA_character_

  # Handle segment column name (could be 'segment' or 'primary_segment')
  segment <- if ("segment" %in% names(company_scores)) {
    company_scores$segment
  } else if ("primary_segment" %in% names(company_scores)) {
    company_scores$primary_segment
  } else {
    NA_character_
  }

  moat <- as.numeric(company_scores$moat_score %||% NA)
  margin <- as.numeric(company_scores$margin_score %||% NA)
  growth <- as.numeric(company_scores$growth_cagr %||% company_scores$base_cagr %||% NA)

  # Handle risk_discount (may be decimal or percentage)
  risk <- as.numeric(company_scores$risk_discount %||% company_scores$total_discount %||% NA)
  if (!is.na(risk) && risk > 1) {
    # Convert from percentage to decimal
    risk <- risk / 100
  }

  # Calculate TAFGS
  tafgs <- calculate_tafgs(moat, margin, growth, risk)

  # Calculate intermediate components
  quality_multiplier <- if (!is.na(moat) && !is.na(margin)) moat * margin else NA_real_
  risk_adjusted_growth <- if (!is.na(growth) && !is.na(risk)) growth * (1 - risk) else NA_real_

  # Return tibble
  tibble::tibble(
    company_name = company_name,
    ticker = ticker,
    segment = segment,
    moat_score = moat,
    margin_score = margin,
    growth_cagr = growth,
    risk_discount = risk,
    quality_multiplier = quality_multiplier,
    risk_adjusted_growth = risk_adjusted_growth,
    tafgs = tafgs
  )
}


#' Rank Companies by TAFGS
#'
#' Ranks companies by TAFGS and assigns tier classifications.
#' Tier 1: Ranks 1-5, Tier 2: Ranks 6-10, Tier 3: Ranks 11-20
#'
#' @param all_company_scores Tibble with multiple companies' scores
#'   (must have moat_score, margin_score, growth_cagr, risk_discount)
#' @return Tibble with ranking, sorted by TAFGS descending
#' @export
rank_companies_by_tafgs <- function(all_company_scores) {
  # Calculate TAFGS for each company
  if ("tafgs" %in% names(all_company_scores) && !all(is.na(all_company_scores$tafgs))) {
    # TAFGS already calculated
    ranked <- all_company_scores
  } else {
    # Calculate TAFGS for each row
    ranked <- all_company_scores %>%
      dplyr::rowwise() %>%
      dplyr::mutate(
        tafgs_result = list(calculate_company_tafgs(dplyr::pick(dplyr::everything()))),
        tafgs = tafgs_result$tafgs[[1]]
      ) %>%
      dplyr::ungroup() %>%
      dplyr::select(-tafgs_result)
  }

  # Sort by TAFGS descending
  ranked <- ranked %>%
    dplyr::arrange(dplyr::desc(tafgs))

  # Add rank
  ranked <- ranked %>%
    dplyr::mutate(rank = dplyr::row_number())

  # Assign tiers
  ranked <- ranked %>%
    dplyr::mutate(
      tier = dplyr::case_when(
        rank <= 5 ~ "Tier 1",
        rank <= 10 ~ "Tier 2",
        rank <= 20 ~ "Tier 3",
        TRUE ~ "Outside Top 20"
      )
    )

  # Reorder columns: rank first, then tier, then company info, then scores
  ranked <- ranked %>%
    dplyr::select(
      rank, tier,
      dplyr::any_of(c("company_name", "ticker", "segment", "primary_segment")),
      tafgs,
      dplyr::any_of(c("moat_score", "margin_score", "growth_cagr", "risk_discount")),
      dplyr::everything()
    )

  return(ranked)
}


#' Identify TAFGS Anomalies
#'
#' Flags companies with extreme or inconsistent TAFGS scores for review.
#'
#' @param ranked_companies Tibble from rank_companies_by_tafgs()
#' @return List with anomaly flags:
#'   - extreme_high: TAFGS > 100
#'   - extreme_low: TAFGS < 5
#'   - single_driver_high: TAFGS > 80 driven by one extreme component
#'   - inconsistent_components: Conflicting score patterns
#' @export
identify_tafgs_anomalies <- function(ranked_companies) {
  anomalies <- list(
    extreme_high = list(),
    extreme_low = list(),
    single_driver_high = list(),
    inconsistent_components = list()
  )

  for (i in seq_len(nrow(ranked_companies))) {
    row <- ranked_companies[i, ]
    company_name <- row$company_name %||% row$ticker %||% paste("Row", i)
    tafgs <- row$tafgs

    # Skip if TAFGS is NA, NULL, or empty
    if (is.null(tafgs) || length(tafgs) == 0 || is.na(tafgs)) next

    # Flag 1: Extreme high (>100)
    if (tafgs > 100) {
      anomalies$extreme_high <- c(
        anomalies$extreme_high,
        list(list(
          company = company_name,
          tafgs = tafgs,
          reason = "TAFGS > 100"
        ))
      )
    }

    # Flag 2: Extreme low (<5)
    if (tafgs < 5) {
      anomalies$extreme_low <- c(
        anomalies$extreme_low,
        list(list(
          company = company_name,
          tafgs = tafgs,
          reason = "TAFGS < 5"
        ))
      )
    }

    # Flag 3: Single driver high (TAFGS > 80, but one component dominates)
    if (tafgs > 80) {
      moat <- if ("moat_score" %in% names(row)) row$moat_score else NA
      margin <- if ("margin_score" %in% names(row)) row$margin_score else NA
      growth <- if ("growth_cagr" %in% names(row)) row$growth_cagr else if ("base_cagr" %in% names(row)) row$base_cagr else NA

      # Check if growth is extremely high (>50%) while quality is low (<3.5)
      if (!is.na(growth) && !is.na(moat) && !is.na(margin)) {
        quality <- moat * margin
        if (growth > 50 && quality < 12.25) {  # 3.5 * 3.5
          anomalies$single_driver_high <- c(
            anomalies$single_driver_high,
            list(list(
              company = company_name,
              tafgs = tafgs,
              reason = glue::glue("High growth ({growth}%) but low quality ({round(quality, 1)})")
            ))
          )
        }
      }
    }

    # Flag 4: Inconsistent components (high moat + low margin, or vice versa)
    moat <- if ("moat_score" %in% names(row)) row$moat_score else NA
    margin <- if ("margin_score" %in% names(row)) row$margin_score else NA

    if (!is.na(moat) && !is.na(margin)) {
      # High moat (>4) but low margin (<2.5)
      if (moat > 4 && margin < 2.5) {
        anomalies$inconsistent_components <- c(
          anomalies$inconsistent_components,
          list(list(
            company = company_name,
            reason = glue::glue("High moat ({moat}) but low margin ({margin})")
          ))
        )
      }

      # Low moat (<2.5) but high margin (>4)
      if (moat < 2.5 && margin > 4) {
        anomalies$inconsistent_components <- c(
          anomalies$inconsistent_components,
          list(list(
            company = company_name,
            reason = glue::glue("Low moat ({moat}) but high margin ({margin})")
          ))
        )
      }
    }
  }

  return(anomalies)
}


#' Create TAFGS Summary Table
#'
#' Formats ranked companies into a summary table for reporting.
#' Includes Top 20 companies with tier assignments and key metrics.
#'
#' @param ranked_companies Tibble from rank_companies_by_tafgs()
#' @return Tibble with formatted summary for top 20 companies
#' @export
create_tafgs_summary_table <- function(ranked_companies) {
  # Filter to top 20
  top_20 <- ranked_companies %>%
    dplyr::filter(rank <= 20)

  # Format summary table
  summary_table <- top_20 %>%
    dplyr::select(
      rank,
      tier,
      company_name,
      ticker,
      segment = dplyr::any_of(c("segment", "primary_segment")),
      tafgs,
      moat_score,
      margin_score,
      growth_cagr,
      risk_discount
    ) %>%
    dplyr::mutate(
      # Round numeric values for readability
      tafgs = round(tafgs, 1),
      moat_score = round(moat_score, 2),
      margin_score = round(margin_score, 2),
      growth_cagr = round(growth_cagr, 1),
      risk_discount = round(risk_discount * 100, 1)  # Convert to percentage
    ) %>%
    dplyr::rename(
      Rank = rank,
      Tier = tier,
      Company = company_name,
      Ticker = ticker,
      Segment = segment,
      TAFGS = tafgs,
      Moat = moat_score,
      Margin = margin_score,
      `Growth (%)` = growth_cagr,
      `Risk (%)` = risk_discount
    )

  return(summary_table)
}


#' Null-coalescing Operator (if not already defined)
#'
#' Returns the right-hand side if left-hand side is NULL.
#'
#' @param a Left-hand side value
#' @param b Right-hand side value (default if a is NULL)
#' @return a if not NULL, otherwise b
#' @keywords internal
if (!exists("%||%")) {
  `%||%` <- function(a, b) {
    if (is.null(a)) b else a
  }
}
