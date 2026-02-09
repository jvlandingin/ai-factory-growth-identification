# LLM Configuration and AI Factory Segment Definitions
# This file defines the LLM setup and market segment structure for the AI Factory analysis

#' Create LLM Configuration for Gemini
#'
#' @description
#' Creates standardized LLM configuration settings for Google Gemini that will be
#' used across all agents in the pipeline. Uses consistent settings optimized for
#' analytical scoring tasks.
#'
#' @return List with LLM provider configuration containing:
#'   - provider: "google"
#'   - model: "gemini-2.5-flash"
#'   - api_key_env: Name of environment variable for API key
#'   - temperature: 0.2 (low for consistent, deterministic scoring)
#'   - max_tokens: 8192 (sufficient for detailed responses)
#'
#' @details
#' **Purpose:**
#' Centralizes LLM configuration to ensure all agents use identical settings,
#' promoting consistency in scoring and analysis across the pipeline.
#'
#' **Assumptions:**
#' - Gemini 1.5 Pro has sufficient context window for company analysis
#' - Temperature 0.2 balances consistency with reasonable variation
#' - User has valid GOOGLE_API_KEY environment variable
#'
#' @export
create_llm_config <- function() {
  list(
    provider = "google",
    model = "gemini-2.5-flash",
    api_key_env = "GOOGLE_API_KEY",
    temperature = 0.2, # Lower temperature for more consistent scoring
    max_tokens = 16384  # Increased for company ingestion (30-50 companies × ~200 tokens each)
  )
}

#' Create LLM Instance for Agents
#'
#' @description
#' Instantiates a configured LLM chat object using ellmer's Google backend.
#' Validates API key presence and applies standard configuration settings.
#'
#' @param system_prompt Character string with system prompt to initialize the LLM
#'   conversation context. Each agent will provide its own specialized prompt.
#'
#' @return ellmer chat_google object ready for agent use
#'
#' @details
#' **Purpose:**
#' Factory function for creating LLM instances with proper configuration and
#' error handling. Ensures all agents get properly configured LLM instances.
#'
#' **Assumptions:**
#' - GOOGLE_API_KEY environment variable is set before calling
#' - User has active Google AI API access with sufficient quota
#' - ellmer package is installed and loaded
#'
#' **Errors:**
#' Stops execution if GOOGLE_API_KEY is not found, preventing silent failures
#' downstream in the pipeline.
#'
#' @export
create_llm <- function(system_prompt = "") {
  # Check for API key
  api_key <- Sys.getenv("GOOGLE_API_KEY")
  if (api_key == "") {
    stop(
      "GOOGLE_API_KEY environment variable not set. Please set it before running the pipeline."
    )
  }

  config <- create_llm_config()

  ellmer::chat_google_gemini(
    system_prompt = system_prompt,
    model = config$model,
    params = list(
      temperature = config$temperature,
      max_tokens = config$max_tokens
    )
  )
}

#' Define AI Factory Value Chain Segments
#'
#' @description
#' Returns the 5 core segments of the AI Factory value chain with descriptions,
#' spend categories, and estimated TAM (Total Addressable Market) allocation.
#' This segmentation guides market mapping and company categorization.
#'
#' @return Tibble with 5 rows (one per segment) and columns:
#'   - segment_id: Unique identifier (1-5)
#'   - segment_name: Descriptive segment name
#'   - description: Detailed explanation of what's included in the segment
#'   - spend_category: CapEx vs OpEx classification
#'   - estimated_tam_share: Rough percentage of total AI infrastructure spend
#'
#' @details
#' **Purpose:**
#' Provides the foundational market structure for the entire analysis. All
#' companies are classified into one of these 5 segments, and segment-level
#' growth estimates inform company growth forecasts.
#'
#' **Segments:**
#' 1. Infrastructure & Facilities (20% TAM) - Data centers, real estate
#' 2. Compute Hardware (45% TAM) - GPUs, TPUs, AI accelerators
#' 3. Networking & Interconnects (15% TAM) - Switches, optical links
#' 4. Power & Cooling (12% TAM) - Cooling systems, power distribution
#' 5. Software & Platforms (8% TAM) - Orchestration, MLOps tools
#'
#' **Assumptions:**
#' - TAM shares are rough estimates based on 2024 AI infrastructure spending
#' - Compute hardware dominates spending due to GPU/accelerator costs
#' - Software is smallest segment but often highest margin
#'
#' @export
get_ai_factory_segments <- function() {
  tibble::tibble(
    segment_id = 1:5,
    segment_name = c(
      "Infrastructure & Facilities",
      "Compute Hardware (GPUs/TPUs/ASICs)",
      "Networking & Interconnects",
      "Power & Cooling Systems",
      "Software & Management Platforms"
    ),
    description = c(
      "Data center construction, real estate, modular facilities, specialized infrastructure for AI workloads",
      "High-performance GPUs (NVIDIA H100/B200), custom AI chips, accelerators, servers optimized for AI training and inference",
      "High-bandwidth switches, optical interconnects, InfiniBand, Ethernet fabric, network interface cards for GPU clusters",
      "Advanced cooling solutions (liquid cooling, immersion cooling), power distribution, UPS systems, energy-efficient designs",
      "Cluster management software, orchestration platforms, MLOps tools, monitoring and optimization software for AI infrastructure"
    ),
    spend_category = c(
      "CapEx - Facilities",
      "CapEx - Hardware",
      "CapEx - Hardware",
      "CapEx/OpEx - Systems",
      "OpEx - Software"
    ),
    estimated_tam_share = c(0.20, 0.45, 0.15, 0.12, 0.08) # Rough TAM allocation
  )
}

#' Get AI Factory Market Mapping Context
#'
#' @description
#' Returns a formatted text block providing market context about the AI Factory
#' buildout trend. This context is passed to the Market Mapping Agent to inform
#' its analysis and company identification.
#'
#' @return Character string (multi-line) with market overview including:
#'   - Definition of AI Factory buildout
#'   - Key market drivers (GenAI, Sovereign AI, Enterprise AI, Edge AI)
#'   - Market size estimates ($200B+ by 2026, 35-40% CAGR)
#'   - Focus areas for company identification
#'
#' @details
#' **Purpose:**
#' Provides LLM agents with current (2024-2026) market context to ground their
#' analysis in realistic assumptions. Prevents agents from making outdated or
#' incorrect market assessments.
#'
#' **Assumptions:**
#' - Market estimates are based on public research and earnings call data
#' - AI infrastructure spending continues strong growth through 2027
#' - Hyperscalers (MSFT, GOOGL, AMZN, META, ORCL) are primary drivers
#'
#' **Usage:**
#' Typically passed to Market Mapping Agent during Stage 2 of the pipeline.
#'
#' @export
get_market_context <- function() {
  "AI Factory buildout refers to the infrastructure investments by hyperscalers
(Microsoft, Google, Amazon, Meta, Oracle) and enterprises to deploy large-scale
AI training and inference capabilities. Key drivers include:

1. **Generative AI Boom**: ChatGPT and similar models driving massive compute demand
2. **Sovereign AI**: Countries building national AI infrastructure
3. **Enterprise AI Adoption**: On-premise and hybrid AI deployments
4. **Edge AI**: Distributed inference infrastructure

Estimated market size: $200B+ annual spend by 2026, growing at 35-40% CAGR.

Focus on public companies with direct exposure to this buildout through:
- Hardware sales (GPUs, networking, servers)
- Infrastructure services (data center REITs, power/cooling)
- Software platforms (orchestration, MLOps, monitoring)
- Component suppliers (optical interconnects, power systems, cooling)"
}

#' Get Cross-Validation Guidelines
#'
#' @description
#' Defines the 4 cross-validation checkpoints used by LeadAgent to ensure
#' logical consistency across scoring dimensions. Each checkpoint specifies
#' which agents are involved, what question to ask, and common red flags.
#'
#' @return Named list with 4 checkpoints (post_moat, post_margin, post_growth, pre_ranking).
#'   Each checkpoint contains:
#'   - agents: Vector of agent names involved in validation
#'   - question: The consistency question LeadAgent asks
#'   - flags: Common red flags indicating potential inconsistencies
#'
#' @details
#' **Purpose:**
#' Provides structured validation logic to LeadAgent for quality assurance.
#' Prevents logically inconsistent scores (e.g., high growth with weak moat)
#' from reaching the final ranking.
#'
#' **Checkpoints:**
#' 1. **post_moat**: Do moat advantages support growth assumptions? (Moat ↔ Growth)
#' 2. **post_margin**: Do margins align with pricing power claims? (Margin ↔ Moat)
#' 3. **post_growth**: Are growth risks captured in risk discount? (Growth ↔ Risk)
#' 4. **pre_ranking**: Any logical inconsistencies across all 4 dimensions?
#'
#' **Assumptions:**
#' - Strong moats typically enable both pricing power (high margins) and sustained growth
#' - High growth forecasts require corresponding execution risk in risk discount
#' - Conflicting narratives indicate agent misalignment requiring re-scoring
#'
#' **Usage:**
#' Used by run_cross_validation() in lead_agent_setup.R during Stage 5 of pipeline.
#'
#' @export
get_validation_checkpoints <- function() {
  list(
    post_moat = list(
      agents = c("moat", "growth"),
      question = "Do the identified moat advantages (lock-in, ecosystem, switching costs, scarcity) plausibly support the growth forecast assumptions?",
      flags = c(
        "High growth forecast but weak moat",
        "Strong moat but conservative growth"
      )
    ),
    post_margin = list(
      agents = c("margin", "moat"),
      question = "Does the operating margin profile align with the pricing power and competitive advantage claims?",
      flags = c("High margins but weak moat", "Strong moat but low margins")
    ),
    post_growth = list(
      agents = c("growth", "risk"),
      question = "Are the growth risks (execution, cyclicality, concentration) adequately captured in the risk discount?",
      flags = c(
        "Aggressive growth but low risk discount",
        "Conservative growth but high risk discount"
      )
    ),
    pre_ranking = list(
      agents = c("moat", "margin", "growth", "risk"),
      question = "Are there any logical inconsistencies across the four scoring dimensions?",
      flags = c(
        "Conflicting narratives",
        "Score misalignment with qualitative assessment"
      )
    )
  )
}
