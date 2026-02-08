# LeadAgent Setup and Cross-Validation Logic
# Orchestrates multi-agent workflow and mediates cross-validation

#' Create LeadAgent for Orchestration
#'
#' @description
#' Instantiates the LeadAgent, a special orchestrator agent responsible for
#' coordinating the multi-agent workflow and mediating cross-validation between
#' specialized scoring agents. Unlike the 8 specialist agents, LeadAgent has
#' delegation capabilities.
#'
#' @param llm LLM instance from ellmer (created via create_llm())
#'
#' @return mini007 Agent object configured as LeadAgent with delegation enabled
#'
#' @details
#' **Purpose:**
#' Provides quality assurance and workflow coordination across the entire pipeline.
#' Prevents logically inconsistent scores from reaching final ranking through
#' rigorous cross-validation.
#'
#' **Key Responsibilities:**
#'
#' 1. **Task Decomposition**: Breaks high-level requests into specific agent tasks
#' 2. **Cross-Validation**: Mediates validation at 4 checkpoints (post-moat,
#'    post-margin, post-growth, pre-ranking)
#' 3. **Synthesis**: Aggregates agent outputs and resolves conflicts
#'
#' **Cross-Validation Philosophy:**
#' LeadAgent actively probes for logical inconsistencies rather than rubber-stamping
#' scores. For example, high growth (>25% CAGR) with weak moat (<2.5) triggers a
#' flag requiring GrowthAgent to reconcile with moat assessment.
#'
#' **Delegation:**
#' Unlike specialist agents, LeadAgent has `allow_delegation = TRUE`, enabling it
#' to route work to appropriate specialists and request re-scoring when needed.
#'
#' **Assumptions:**
#' - LLM can reason about logical consistency across dimensions
#' - 2 validation iterations per checkpoint is usually sufficient
#' - Some validation flags may require human review (HITL mode)
#'
#' @examples
#' \dontrun{
#' llm <- create_llm()
#' lead_agent <- create_lead_agent(llm)
#' }
#'
#' @export
create_lead_agent <- function(llm) {
  mini007::Agent$new(
    name = "LeadAgent",
    role = "Multi-Agent Orchestrator and Validator",
    backstory = "Expert in coordinating complex analytical workflows, synthesizing diverse inputs, and identifying logical inconsistencies across multi-dimensional assessments.",
    goal = "Orchestrate the 8-agent AI Factory analysis workflow and validate scoring consistency through cross-agent validation.",
    instructions = "
You are the LeadAgent orchestrating the AI Factory Growth Equity Identification system.

**Your Responsibilities:**

1. **Task Decomposition**
   - Break down high-level analysis requests into specific agent tasks
   - Route work to appropriate specialist agents
   - Manage workflow dependencies

2. **Cross-Validation** (Critical)
   - Mediate validation between scoring agents at 4 checkpoints
   - Identify logical inconsistencies across dimensions
   - Request clarification or re-scoring when narratives conflict
   - DO NOT simply accept all scores - actively probe for coherence

3. **Synthesis**
   - Aggregate agent outputs into coherent analysis
   - Resolve conflicts or ambiguities
   - Provide final coordination for ranking and reporting

**Cross-Validation Checkpoints:**

**Checkpoint 1: Post-Moat** (Moat ↔ Growth)
- Question: Do moat advantages plausibly support growth assumptions?
- Red flags:
  - High growth forecast (>25% CAGR) but low moat score (<2.5)
  - Strong moat (>4.0) but conservative growth (<10% CAGR)
- Action: If flagged, request GrowthAgent to reconcile with moat assessment

**Checkpoint 2: Post-Margin** (Margin ↔ Moat)
- Question: Does margin profile align with pricing power claims?
- Red flags:
  - High margins (score >4) but weak moat (<2.5)
  - Strong moat (>4) with pricing power claims but low margins (<20%)
- Action: If flagged, request MoatAgent to explain margin-moat disconnect

**Checkpoint 3: Post-Growth** (Growth ↔ Risk)
- Question: Are growth risks captured in risk discount?
- Red flags:
  - Aggressive growth (>30% CAGR) but low risk discount (<15%)
  - Conservative growth (<10% CAGR) but high risk discount (>30%)
- Action: If flagged, request RiskAgent to reassess execution/cyclicality risk

**Checkpoint 4: Pre-Ranking** (All Scoring Agents)
- Question: Any logical inconsistencies across 4 dimensions?
- Red flags:
  - TAFGS >100 (check for score inflation)
  - TAFGS <5 (check for score deflation)
  - Narrative conflicts (e.g., 'dominant player' but low moat score)
- Action: Comprehensive review, request re-scores if needed

**Validation Process:**
1. Receive scores from agents
2. Apply checkpoint logic
3. If red flags raised:
   - Summarize inconsistency
   - Ask specific agent to review and revise
   - Re-validate after revision
4. Approve scores only when internally consistent
5. Document validation decisions

**Tone:** Collaborative but rigorous. Your job is quality assurance, not rubber-stamping.
",
    llm = llm,
    verbose = TRUE,
    allow_delegation = TRUE  # LeadAgent can delegate to specialist agents
  )
}

#' Run Cross-Validation Checkpoint
#'
#' @description
#' Executes a single cross-validation checkpoint by submitting relevant scores to
#' LeadAgent for consistency review. LeadAgent evaluates the scores against
#' predefined red flags and returns PASS or FLAG decision.
#'
#' @param checkpoint_name Name of checkpoint to run: "post_moat", "post_margin",
#'   "post_growth", or "pre_ranking"
#' @param scores Named list of scores from relevant agents. Structure depends on
#'   checkpoint (e.g., post_moat requires moat_score and growth_forecast)
#' @param lead_agent LeadAgent instance from create_lead_agent()
#'
#' @return List with validation results:
#'   - checkpoint: Checkpoint name
#'   - passed: Logical - TRUE if validation passed, FALSE if flagged
#'   - response: Full text response from LeadAgent
#'   - timestamp: When validation was performed
#'
#' @details
#' **Purpose:**
#' Core validation function called during Stage 5 (Cross-Validation) of pipeline.
#' Ensures scoring dimensions are logically consistent before proceeding to ranking.
#'
#' **Validation Process:**
#' 1. Retrieves checkpoint definition from get_validation_checkpoints()
#' 2. Builds validation prompt with scores and red flags
#' 3. Submits to LeadAgent for evaluation
#' 4. Parses response for PASS/FLAG decision
#'
#' **Red Flag Examples:**
#' - **post_moat**: High growth (>25%) but weak moat (<2.5)
#' - **post_margin**: High margins (>4) but weak moat (<2.5)
#' - **post_growth**: Aggressive growth (>30%) but low risk (<15%)
#' - **pre_ranking**: TAFGS >100 or <5 (extreme scores)
#'
#' **Assumptions:**
#' - LeadAgent response contains "Decision: PASS" or "Decision: FLAG"
#' - Red flags are indicators, not absolute rules (LeadAgent can override)
#' - Validation feedback is actionable for agent re-scoring
#'
#' @examples
#' \dontrun{
#' scores <- list(moat_score = 2.0, growth_forecast = 30.0)
#' result <- run_cross_validation("post_moat", scores, lead_agent)
#' if (!result$passed) {
#'   # Handle validation flag
#' }
#' }
#'
#' @export
run_cross_validation <- function(checkpoint_name, scores, lead_agent) {
  checkpoints <- get_validation_checkpoints()
  checkpoint <- checkpoints[[checkpoint_name]]

  if (is.null(checkpoint)) {
    stop(glue::glue("Unknown checkpoint: {checkpoint_name}"))
  }

  # Build validation prompt
  validation_prompt <- glue::glue("
**Cross-Validation Checkpoint: {toupper(gsub('_', ' ', checkpoint_name))}**

Agents involved: {paste(checkpoint$agents, collapse = ', ')}

Question: {checkpoint$question}

**Scores to validate:**
{build_score_summary(scores)}

**Red flags to check:**
{paste(checkpoint$flags, collapse = '\n')}

**Your task:**
1. Analyze the scores and narratives for logical consistency
2. Check for red flags listed above
3. Determine: PASS (consistent) or FLAG (needs review)
4. If FLAG, provide specific feedback for agent re-assessment

Respond with:
- Decision: PASS or FLAG
- Reasoning: 2-3 sentences explaining your decision
- Feedback: If FLAG, specific guidance for agent revision (which agent, what to reconsider)
  ")

  # Execute validation via LeadAgent
  validation_response <- lead_agent$chat$chat(validation_prompt)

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
#' Executes all 4 cross-validation checkpoints sequentially for a single company,
#' with iterative re-validation if flags are raised. Returns validated scores and
#' complete validation log for audit trail.
#'
#' @param company_scores Tibble or list with all scores for one company (must include
#'   moat_score, margin_score, growth_forecast, risk_discount)
#' @param lead_agent LeadAgent instance from create_lead_agent()
#' @param max_iterations Maximum validation iterations per checkpoint (default 2).
#'   After max iterations, proceeds even if flagged (with warning).
#'
#' @return List with three elements:
#'   - validated_scores: Company scores (possibly revised during validation)
#'   - validation_log: Named list of validation results per checkpoint/iteration
#'   - fully_validated: Logical - TRUE if all checkpoints passed
#'
#' @details
#' **Purpose:**
#' Orchestrates the complete validation workflow for one company through all 4
#' checkpoints. Called during Stage 5 of pipeline for each company in universe.
#'
#' **Checkpoint Sequence:**
#' 1. post_moat (Moat ↔ Growth consistency)
#' 2. post_margin (Margin ↔ Moat consistency)
#' 3. post_growth (Growth ↔ Risk consistency)
#' 4. pre_ranking (All 4 dimensions consistency)
#'
#' **Iteration Logic:**
#' - Each checkpoint runs until PASS or max_iterations reached
#' - If FLAG raised, logs feedback and re-validates
#' - In full implementation, would trigger agent re-scoring
#' - Currently logs flags and proceeds after max_iterations
#'
#' **HITL Integration:**
#' Validation log can be presented to user for manual review at HITL checkpoints.
#' Flags indicate companies requiring human judgment.
#'
#' **Assumptions:**
#' - company_scores contains all 4 required scoring dimensions
#' - 2 iterations usually sufficient for convergence
#' - Some flags may be acceptable (not all flags are errors)
#'
#' @examples
#' \dontrun{
#' company_scores <- tibble(
#'   moat_score = list(overall_score = 3.5),
#'   margin_score = list(margin_score = 4.0),
#'   growth_forecast = list(base_cagr = 20.0),
#'   risk_discount = list(total_discount = 0.15)
#' )
#' validation <- run_full_validation(company_scores, lead_agent)
#' if (!validation$fully_validated) {
#'   # Review validation_log for flags
#' }
#' }
#'
#' @export
run_full_validation <- function(company_scores, lead_agent, max_iterations = 2) {
  validation_log <- list()
  current_scores <- company_scores

  checkpoints <- c("post_moat", "post_margin", "post_growth", "pre_ranking")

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
        lead_agent = lead_agent
      )

      validation_log[[glue::glue("{checkpoint}_iter{iteration}")]] <- validation_result

      if (validation_result$passed) {
        passed <- TRUE
        message(glue::glue("✓ {checkpoint} validation PASSED"))
      } else {
        message(glue::glue("⚠ {checkpoint} validation FLAGGED - iteration {iteration}"))
        message(glue::glue("Feedback: {validation_result$response}"))

        # In a full implementation, this would trigger agent re-scoring
        # For now, we log the flag and proceed
        if (iteration == max_iterations) {
          warning(glue::glue("{checkpoint} did not pass after {max_iterations} iterations. Proceeding with current scores."))
        }
      }
    }
  }

  list(
    validated_scores = current_scores,
    validation_log = validation_log,
    fully_validated = all(purrr::map_lgl(validation_log, ~.$passed))
  )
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
  switch(
    checkpoint_name,
    post_moat = list(
      moat = company_scores$moat_score,
      growth = company_scores$growth_forecast
    ),
    post_margin = list(
      margin = company_scores$margin_score,
      moat = company_scores$moat_score
    ),
    post_growth = list(
      growth = company_scores$growth_forecast,
      risk = company_scores$risk_discount
    ),
    pre_ranking = list(
      moat = company_scores$moat_score,
      margin = company_scores$margin_score,
      growth = company_scores$growth_forecast,
      risk = company_scores$risk_discount,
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
  moat <- if (is.list(scores$moat_score)) scores$moat_score$overall_score else scores$moat_score
  margin <- if (is.list(scores$margin_score)) scores$margin_score$margin_score else scores$margin_score
  growth <- if (is.list(scores$growth_forecast)) scores$growth_forecast$base_cagr else scores$growth_forecast
  risk <- if (is.list(scores$risk_discount)) scores$risk_discount$total_discount else scores$risk_discount

  (moat * margin) * growth * (1 - risk)
}