# LeadAgent Setup and Cross-Validation Logic
# Orchestrates multi-agent workflow and mediates cross-validation

#' Create LeadAgent for Multi-Agent Orchestration
#'
#' @description
#' Instantiates the LeadAgent following mini007's orchestrator pattern. The
#' LeadAgent has NO instructions - it's a pure orchestrator that:
#' 1. Takes complex prompts requiring multiple specialized agents
#' 2. Generates execution plans using `generate_plan()`
#' 3. Delegates tasks to registered specialist agents
#' 4. Synthesizes results from agent interactions
#'
#' @param llm LLM instance from ellmer (created via create_llm())
#' @param all_agents Optional named list of specialized agents to register. If
#'   provided, these agents will be available for LeadAgent to delegate to.
#'
#' @return mini007 LeadAgent object with registered specialized agents
#'
#' @details
#' **mini007 Pattern (IMPORTANT):**
#' - LeadAgent has NO instructions (unlike specialized agents)
#' - Specialized agents have specific instructions and expertise
#' - LeadAgent orchestrates by breaking down complex prompts and routing to agents
#'
#' **Usage Pattern:**
#' ```r
#' # Create LeadAgent and register agents
#' lead_agent <- create_lead_agent(llm, all_agents)
#'
#' # Use invoke() for complex multi-agent tasks
#' result <- lead_agent$invoke(
#'   "Analyze NVIDIA across all AI Factory dimensions (moat, margin, growth, risk)"
#' )
#'
#' # LeadAgent will:
#' # 1. Generate plan: MoatAgent → MarginAgent → GrowthAgent → RiskAgent
#' # 2. Execute each agent sequentially
#' # 3. Return synthesized result
#' ```
#'
#' **When to Use LeadAgent:**
#' - **Full Company Scoring**: Orchestrate all 4 scoring agents for one company
#' - **Cross-Validation**: Coordinate validation across multiple dimensions
#' - **End-to-End Analysis**: Route through market mapping → scoring → ranking
#'
#' **Agent Interaction Tracking:**
#' Access `lead_agent$agents_interaction` to see full execution history including
#' which agents were called, prompts sent, responses received, and HITL edits.
#'
#' @examples
#' \dontrun{
#' llm <- create_llm()
#' all_agents <- create_all_agents(llm)
#' lead_agent <- create_lead_agent(llm, all_agents)
#'
#' # Orchestrate multi-agent workflow
#' result <- lead_agent$invoke(
#'   "Score company XYZ on moat, margin, growth, and risk dimensions"
#' )
#'
#' # View execution plan and agent interactions
#' plan <- lead_agent$generate_plan(
#'   "Score company XYZ on moat, margin, growth, and risk dimensions"
#' )
#' print(plan)
#' print(lead_agent$agents_interaction)
#' }
#'
#' @export
create_lead_agent <- function(llm, all_agents = NULL) {
  # Create LeadAgent WITHOUT instructions (mini007 pattern)
  # LeadAgent is a pure orchestrator that delegates to specialized agents
  lead <- mini007::LeadAgent$new(
    name = "LeadAgent",
    llm_object = llm
  )

  # Register specialized agents if provided
  if (!is.null(all_agents)) {
    # Convert named list to vector of Agent objects
    agent_vector <- unname(all_agents)
    lead$register_agents(agent_vector)
    message("✓ Registered ", length(agent_vector), " specialized agents with LeadAgent")
  }

  lead
}

#' Run Cross-Validation Checkpoint
#'
#' @description
#' Executes a single cross-validation checkpoint by submitting relevant scores to
#' CriticAgent for consistency review. CriticAgent has domain expertise in the
#' TAFGS framework and cross-dimensional consistency rules.
#'
#' @param checkpoint_name Name of checkpoint to run: "post_moat", "post_margin",
#'   "post_growth", or "pre_ranking"
#' @param scores Named list of scores from relevant agents
#' @param critic_agent CriticAgent instance from create_critic_agent()
#'
#' @return List with validation results:
#'   - checkpoint: Checkpoint name
#'   - passed: Logical - TRUE if validation passed, FALSE if flagged
#'   - response: Full text response from CriticAgent
#'   - timestamp: When validation was performed
#'
#' @export
run_cross_validation <- function(checkpoint_name, scores, critic_agent) {
  checkpoints <- get_validation_checkpoints()
  checkpoint <- checkpoints[[checkpoint_name]]

  if (is.null(checkpoint)) {
    stop(glue::glue("Unknown checkpoint: {checkpoint_name}"))
  }

  # Build validation prompt — CriticAgent already knows the red flags and
  # consistency rules from its system instruction. We just provide the data.
  validation_prompt <- glue::glue("
**Cross-Validation Checkpoint: {toupper(gsub('_', ' ', checkpoint_name))}**

Agents involved: {paste(checkpoint$agents, collapse = ', ')}

Question: {checkpoint$question}

**Scores to validate:**
{build_score_summary(scores)}
  ")

  # Execute validation via CriticAgent (retry once on ellmer turn errors)
  validation_response <- tryCatch(
    critic_agent$invoke(validation_prompt),
    error = function(e) {
      if (grepl("AssistantTurn|@json", e$message)) {
        message("  Retrying after ellmer turn error (resetting conversation)...")
        critic_agent$reset_conversation_history()
        critic_agent$invoke(validation_prompt)
      } else {
        stop(e)
      }
    }
  )

  # Parse response
  validation_passed <- grepl("Decision:\\s*PASS", validation_response, ignore.case = TRUE)

  list(
    checkpoint = checkpoint_name,
    passed = validation_passed,
    response = validation_response,
    timestamp = Sys.time()
  )
}

#' Build Score Summary for Validation
#'
#' @description
#' Internal helper function that formats a named list of scores into a readable
#' text block for inclusion in validation prompts sent to LeadAgent.
#'
#' @param scores Named list of scores (can be numeric, lists, or tibbles)
#'
#' @return Character string with formatted score summary using markdown-style headers
#'
#' @details
#' **Purpose:**
#' Creates human-readable (and LLM-readable) representation of scores for validation
#' prompts. Handles nested list structures by converting to JSON.
#'
#' **Formatting:**
#' - Simple values: Displayed as-is
#' - Lists/tibbles: Converted to pretty JSON for readability
#' - Each score gets a **BOLD** header with the score name
#'
#' **Assumptions:**
#' - All scores can be reasonably represented as text or JSON
#' - LeadAgent can parse the formatted output
#'
#' @keywords internal
build_score_summary <- function(scores) {
  paste(
    purrr::imap_chr(scores, function(score, name) {
      if (is.list(score)) {
        score_text <- jsonlite::toJSON(score, auto_unbox = TRUE, pretty = TRUE)
      } else {
        score_text <- as.character(score)
      }
      glue::glue("**{toupper(name)}:**\n{score_text}")
    }),
    collapse = "\n\n"
  )
}

#' Run Full Cross-Validation Workflow
#'
#' @description
#' Executes cross-validation checkpoints sequentially for a single company.
#' CriticAgent reviews scoring consistency; LeadAgent orchestrates rescoring
#' if flags are raised.
#'
#' @param company_scores Tibble with all scores for one company
#' @param lead_agent LeadAgent instance (orchestrates rescoring)
#' @param critic_agent CriticAgent instance (reviews consistency)
#' @param max_iterations Maximum validation iterations per checkpoint (default 2)
#' @param checkpoints Character vector of checkpoint names to run
#' @param rescore_on_flag If TRUE, re-invoke flagged scoring agents with feedback
#' @param all_agents Named list of all scoring agents (required if rescore_on_flag=TRUE)
#'
#' @return List with validated_scores, validation_log, and fully_validated flag
#'
#' @export
run_full_validation <- function(
  company_scores,
  lead_agent,
  critic_agent,
  max_iterations = 2,
  checkpoints = c("post_moat", "post_margin", "post_growth", "pre_ranking"),
  rescore_on_flag = FALSE,
  all_agents = NULL,
  scoring_llm = NULL,
  company_financials = NULL
) {
  validation_log <- list()
  current_scores <- company_scores

  if (rescore_on_flag && is.null(all_agents)) {
    warning("rescore_on_flag = TRUE but all_agents not provided. Falling back to flag-only.")
    rescore_on_flag <- FALSE
  }

  for (checkpoint in checkpoints) {
    iteration <- 0
    passed <- FALSE

    while (!passed && iteration < max_iterations) {
      iteration <- iteration + 1

      # Extract relevant scores for this checkpoint
      relevant_scores <- extract_checkpoint_scores(current_scores, checkpoint)

      # Run validation
      validation_result <- run_cross_validation(
        checkpoint_name = checkpoint,
        scores = relevant_scores,
        critic_agent = critic_agent
      )

      validation_log[[glue::glue("{checkpoint}_iter{iteration}")]] <- validation_result

      if (validation_result$passed) {
        passed <- TRUE
        message(glue::glue("✓ {checkpoint} validation PASSED"))
      } else {
        message(glue::glue("⚠ {checkpoint} validation FLAGGED - iteration {iteration}"))

        if (rescore_on_flag && iteration < max_iterations) {
          # Re-score the flagged agents with validation feedback
          message(glue::glue("  Re-scoring flagged agents for {checkpoint}..."))
          rescore_result <- rescore_flagged_agents(
            company_scores = current_scores,
            checkpoint_name = checkpoint,
            feedback = validation_result$response,
            all_agents = all_agents,
            scoring_llm = scoring_llm,
            company_financials = company_financials
          )
          current_scores <- rescore_result$company_scores

          # Attach rescore log to validation entry
          validation_log[[glue::glue("{checkpoint}_iter{iteration}")]]$rescore_log <-
            rescore_result$rescore_log
        } else if (iteration == max_iterations) {
          warning(glue::glue(
            "{checkpoint} did not pass after {max_iterations} iterations. ",
            "Proceeding with current scores."
          ))
        }
      }
    }
  }

  # Determine final outcome per checkpoint (only the last iteration matters)
  log_names <- names(validation_log)
  checkpoint_bases <- unique(sub("_iter\\d+$", "", log_names))
  final_results <- purrr::map_lgl(checkpoint_bases, function(cp) {
    # Find the highest iteration for this checkpoint
    cp_entries <- log_names[startsWith(log_names, paste0(cp, "_iter"))]
    last_entry <- sort(cp_entries) |> tail(1)
    validation_log[[last_entry]]$passed
  })

  # A company that was flagged then rescored and passed is "validated_after_rescore"
  any_flagged <- any(!purrr::map_lgl(validation_log, ~.$passed))
  all_final_passed <- all(final_results)

  final_status <- if (all_final_passed && !any_flagged) {
    "fully_validated"
  } else if (all_final_passed && any_flagged) {
    "validated_after_rescore"
  } else {
    "flagged"
  }

  list(
    validated_scores = current_scores,
    validation_log = validation_log,
    fully_validated = all_final_passed,
    validation_status = final_status
  )
}


#' Re-score Flagged Agents with Validation Feedback
#'
#' When cross-validation flags an inconsistency, this function re-invokes the
#' relevant agents with a targeted prompt containing their original score and
#' the validator's feedback. This is cheaper than a full re-score because we
#' skip the financial data lookup and just ask the agent to reconsider.
#'
#' @param company_scores 1-row tibble with current scores (list columns)
#' @param checkpoint_name Which checkpoint flagged (determines which agents to re-run)
#' @param feedback Validation feedback text from LeadAgent
#' @param all_agents Named list of agent instances
#'
#' @return Updated company_scores tibble with revised scores for flagged agents
#'
#' @keywords internal
rescore_flagged_agents <- function(
  company_scores,
  checkpoint_name,
  feedback,
  all_agents,
  scoring_llm = NULL,
  company_financials = NULL
) {
  # Map checkpoint to agent names and score column names
  checkpoint_agents <- list(
    post_moat = list(
      agents = c("moat", "growth"),
      columns = c("moat_score", "growth_forecast"),
      score_fields = c("overall_score", "base_cagr")
    ),
    post_margin = list(
      agents = c("margin", "moat"),
      columns = c("margin_score", "moat_score"),
      score_fields = c("margin_score", "overall_score")
    ),
    post_growth = list(
      agents = c("growth", "risk"),
      columns = c("growth_forecast", "risk_discount"),
      score_fields = c("base_cagr", "total_discount")
    ),
    pre_ranking = list(
      agents = c("moat", "margin", "growth", "risk"),
      columns = c("moat_score", "margin_score", "growth_forecast", "risk_discount"),
      score_fields = c("overall_score", "margin_score", "base_cagr", "total_discount")
    )
  )

  mapping <- checkpoint_agents[[checkpoint_name]]
  if (is.null(mapping)) return(list(company_scores = company_scores, rescore_log = list()))

  rescore_log <- list()
  company_name <- company_scores$company_name

  # Unwrap helper for tibble list columns
  unwrap <- function(x) {
    if (is.list(x) && length(x) == 1 && is.list(x[[1]])) x[[1]] else x
  }

  # Extract score value with fallback field names (agents may use variant keys)
  extract_score <- function(data, primary_field) {
    if (!is.list(data)) return(data)
    # Try primary field first
    val <- data[[primary_field]]
    if (!is.null(val)) return(val)
    # Fallback aliases for known variant field names
    aliases <- list(
      base_cagr = c("base_case_3y_cagr_forecast", "base_cagr_forecast", "base_case_cagr"),
      total_discount = c("total_risk_discount")
    )
    for (alt in aliases[[primary_field]] %||% character(0)) {
      val <- data[[alt]]
      if (!is.null(val)) return(val)
    }
    NA_real_
  }

  for (idx in seq_along(mapping$agents)) {
    agent_name <- mapping$agents[idx]
    col_name <- mapping$columns[idx]
    score_field <- mapping$score_fields[idx]

    agent <- all_agents[[agent_name]]
    if (is.null(agent)) {
      warning(glue::glue("Agent '{agent_name}' not found in all_agents. Skipping rescore."))
      next
    }

    # Get current score for this agent
    current_score <- unwrap(company_scores[[col_name]])
    current_value <- extract_score(current_score, score_field)
    narrative <- current_score$narrative %||% "No narrative available"

    # Build agent-specific financial anchor block from FMP data.
    # Prevents agents from re-deriving financial metrics via web search,
    # which produces inconsistent figures across rescore iterations.
    financial_anchor_block <- if (!is.null(company_financials)) {
      switch(
        agent_name,
        margin = {
          m_pct <- company_financials$operating_margin_pct
          yoy   <- company_financials$margin_yoy_change_bps
          trend <- company_financials$margin_trend
          if (!is.na(m_pct) || !is.na(yoy)) {
            m_pct_str <- if (!is.na(m_pct)) m_pct else "N/A"
            yoy_str   <- if (!is.na(yoy)) yoy else "N/A"
            trend_str <- if (!is.null(trend) && !is.na(trend)) trend else "Unknown"
            glue::glue(
              "\n**AUTHORITATIVE FINANCIAL DATA (pre-computed from FMP — treat as ground truth, do not re-derive from web search):**\n",
              "- Current Operating Margin: {m_pct_str}%\n",
              "- YoY Margin Change: {yoy_str} bps\n",
              "- 3-Year Margin Trend: {trend_str}\n\n"
            )
          } else ""
        },
        growth = {
          hist  <- company_financials$revenue_cagr_3y
          trend <- company_financials$revenue_trend
          if (!is.na(hist)) {
            trend_str <- if (!is.null(trend) && !is.na(trend)) trend else "Unknown"
            glue::glue(
              "\n**AUTHORITATIVE FINANCIAL DATA (pre-computed from FMP — treat as ground truth, do not re-derive from web search):**\n",
              "- Historical 3Y Revenue CAGR: {hist}%\n",
              "- Revenue Trend: {trend_str}\n\n"
            )
          } else ""
        },
        ""  # moat/risk: no FMP anchor needed
      )
    } else ""

    # Build targeted rescore prompt
    rescore_prompt <- glue::glue(
      "
**Re-assessment Request for {company_name}**

You previously scored this company. A cross-validation review has flagged a potential inconsistency.

**Your previous score:**
- {score_field}: {current_value}
- Narrative: {narrative}
{financial_anchor_block}
**Validation feedback:**
{feedback}

**Your task:**
Reconsider your assessment in light of this feedback. If the feedback raises valid concerns,
adjust your score accordingly. If you believe your original score is justified, explain why.

Respond with the SAME JSON format as your original assessment.
      "
    )

    # Map agent names to type specs for two-pass structured extraction
    type_spec_map <- list(
      moat   = moat_type_spec(),
      margin = margin_type_spec(),
      growth = growth_type_spec(),
      risk   = risk_type_spec()
    )

    # Re-invoke the agent (two-pass: prose → structured extraction via scoring_llm)
    rescore_result <- tryCatch(
      {
        response <- agent$invoke(rescore_prompt)
        type_spec <- type_spec_map[[agent_name]]
        parsed <- if (!is.null(scoring_llm) && !is.null(type_spec)) {
          extract_structured(response, type_spec, agent_name, scoring_llm)
        } else {
          parse_agent_json_response(response, agent_name)
        }
        new_value <- extract_score(parsed, score_field)
        message(glue::glue(
          "  {agent_name}: {score_field} {current_value} -> {new_value}"
        ))
        list(new_score = parsed, raw_response = response, rescored = TRUE)
      },
      error = function(e) {
        warning(glue::glue(
          "Rescore failed for {agent_name} on {company_name}: {e$message}. Keeping original."
        ))
        list(new_score = current_score, raw_response = e$message, rescored = FALSE)
      }
    )

    # Update the score in company_scores
    company_scores[[col_name]] <- list(rescore_result$new_score)

    # Track rescore in log
    rescore_log[[agent_name]] <- list(
      previous_value = current_value,
      new_value = extract_score(rescore_result$new_score, score_field),
      raw_response = rescore_result$raw_response,
      rescored = rescore_result$rescored
    )

    # Rate limiting between agent calls
    Sys.sleep(2)
  }

  list(company_scores = company_scores, rescore_log = rescore_log)
}

#' Extract Relevant Scores for Checkpoint
#'
#' @description
#' Internal helper that extracts only the scores relevant to a specific validation
#' checkpoint from the full company score set. Reduces noise in validation prompts.
#'
#' @param company_scores Full score set (tibble or list with all 4 dimensions)
#' @param checkpoint_name Name of checkpoint: "post_moat", "post_margin",
#'   "post_growth", or "pre_ranking"
#'
#' @return Named list containing only scores relevant to the specified checkpoint
#'
#' @details
#' **Purpose:**
#' Focuses validation on relevant dimensions only. For example, post_moat validation
#' only needs moat and growth scores, not margin or risk.
#'
#' **Checkpoint Mappings:**
#' - **post_moat**: moat + growth
#' - **post_margin**: margin + moat
#' - **post_growth**: growth + risk
#' - **pre_ranking**: all 4 dimensions + TAFGS preview
#'
#' **Assumptions:**
#' - company_scores contains all required fields for the checkpoint
#' - Scores may be nested lists (extracts relevant sub-fields)
#'
#' @keywords internal
extract_checkpoint_scores <- function(company_scores, checkpoint_name) {
  # When company_scores is a 1-row tibble, list columns like $moat_score

  # return a list of length 1 wrapping the actual score list. Unwrap with [[1]].
  unwrap <- function(x) {
    if (is.list(x) && length(x) == 1 && is.list(x[[1]])) x[[1]] else x
  }

  switch(
    checkpoint_name,
    post_moat = list(
      moat = unwrap(company_scores$moat_score),
      growth = unwrap(company_scores$growth_forecast)
    ),
    post_margin = list(
      margin = unwrap(company_scores$margin_score),
      moat = unwrap(company_scores$moat_score)
    ),
    post_growth = list(
      growth = unwrap(company_scores$growth_forecast),
      risk = unwrap(company_scores$risk_discount)
    ),
    pre_ranking = list(
      moat = unwrap(company_scores$moat_score),
      margin = unwrap(company_scores$margin_score),
      growth = unwrap(company_scores$growth_forecast),
      risk = unwrap(company_scores$risk_discount),
      tafgs_preview = calculate_tafgs_preview(company_scores)
    )
  )
}

#' Calculate Preview TAFGS
#'
#' @description
#' Internal helper that calculates TAFGS score for validation purposes (pre_ranking
#' checkpoint). This is a preview calculation - final TAFGS is computed by
#' Ranking Agent.
#'
#' @param scores Score set containing moat_score, margin_score, growth_forecast,
#'   risk_discount (may be nested lists)
#'
#' @return Numeric TAFGS value
#'
#' @details
#' **Purpose:**
#' Enables pre_ranking validation to check for extreme TAFGS values (>100 or <5)
#' that might indicate score inflation/deflation.
#'
#' **Formula:**
#' ```
#' TAFGS = (Moat × Margin) × Growth × (1 - Risk)
#' ```
#'
#' **Score Extraction:**
#' Handles both simple numeric scores and nested list structures by extracting
#' the relevant sub-fields (overall_score, margin_score, base_cagr, total_discount).
#'
#' **Typical TAFGS Ranges:**
#' - 10-30: Average company
#' - 30-60: Strong company
#' - 60-100: Exceptional company
#' - >100: Likely score inflation (flagged)
#' - <5: Likely score deflation (flagged)
#'
#' **Assumptions:**
#' - Scores are on correct scales (Moat 0-5, Margin 0-5, Growth %, Risk 0-0.50)
#' - Formula matches final TAFGS calculation in Ranking Agent
#'
#' @keywords internal
calculate_tafgs_preview <- function(scores) {
  # Unwrap list columns from 1-row tibble (list of length 1 wrapping actual list)
  unwrap <- function(x) {
    if (is.list(x) && length(x) == 1 && is.list(x[[1]])) x[[1]] else x
  }

  moat_data <- unwrap(scores$moat_score)
  margin_data <- unwrap(scores$margin_score)
  growth_data <- unwrap(scores$growth_forecast)
  risk_data <- unwrap(scores$risk_discount)

  # Extract scores with fallback field names (agents may use variant keys)
  extract_field <- function(data, ...) {
    if (!is.list(data)) return(data)
    for (field in c(...)) {
      val <- data[[field]]
      if (!is.null(val)) return(val)
    }
    NA_real_
  }

  moat <- extract_field(moat_data, "overall_score")
  margin <- extract_field(margin_data, "margin_score")
  growth <- extract_field(growth_data, "base_cagr", "base_case_3y_cagr_forecast",
                          "base_cagr_forecast", "base_case_cagr")
  risk <- extract_field(risk_data, "total_discount", "total_risk_discount")

  # Handle risk as percentage (0-50) vs decimal (0-0.50)
  if (!is.null(risk) && !is.na(risk) && risk > 1) risk <- risk / 100

  (moat * margin) * growth * (1 - risk)
}