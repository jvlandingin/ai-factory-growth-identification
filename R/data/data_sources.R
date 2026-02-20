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
#' Returns the 6 core segments of the AI Factory value chain with descriptions,
#' spend categories, and estimated TAM (Total Addressable Market) allocation.
#' This segmentation guides market mapping and company categorization.
#'
#' Segment definitions are aligned with the NVIDIA Enterprise AI Factory
#' architecture and informed by McKinsey's AI infrastructure cost breakdown.
#'
#' @return Tibble with 6 rows (one per segment) and columns:
#'   - segment_id: Unique identifier (1-6)
#'   - segment_name: Descriptive segment name
#'   - description: Detailed explanation of what's included in the segment
#'   - spend_category: CapEx vs OpEx classification
#'   - estimated_tam_share: Percentage of total AI Factory infrastructure spend
#'
#' @details
#' **Purpose:**
#' Provides the foundational market structure for the entire analysis. All
#' companies are classified into one of these 6 segments, and segment-level
#' growth estimates inform company growth forecasts.
#'
#' **Segments:**
#' 1. Accelerated Computing (50% TAM) - GPUs, CPUs, DPUs, custom ASICs, AI servers
#' 2. Networking & Interconnects (15% TAM) - NVLink, InfiniBand, Spectrum-X Ethernet, optical interconnects
#' 3. AI-Optimized Storage (8% TAM) - High-performance storage for training data, checkpointing
#' 4. Power & Cooling Systems (12% TAM) - Liquid cooling, power distribution, electrical infrastructure
#' 5. Infrastructure & Facilities (10% TAM) - Data center construction, site development, rack design
#' 6. AI Software & Platforms (5% TAM) - Orchestration (Run:ai), MLOps, CUDA/TensorRT, NIM/NeMo
#'
#' **TAM share sources:**
#' - McKinsey "The cost of compute" (2025): 60% technology (compute+networking),
#'   25% power/cooling/electrical, 15% facilities/construction
#' - Industry consensus: GPUs/accelerators alone represent 35-45% of total CapEx
#' - Dell'Oro Group: Accelerated servers could represent ~50% of DC infrastructure
#'   spending by 2029
#'
#' **References:**
#' - NVIDIA Enterprise AI Factory Validated Design White Paper:
#'   \url{https://docs.nvidia.com/ai-enterprise/planning-resource/ai-factory-white-paper/latest/ecosystem-architecture.html}
#' - McKinsey "The cost of compute: A $7 trillion race to scale data centers":
#'   \url{https://www.mckinsey.com/industries/technology-media-and-telecommunications/our-insights/the-cost-of-compute-a-7-trillion-dollar-race-to-scale-data-centers}
#' - Dell'Oro Group Data Center Infrastructure forecasts:
#'   \url{https://www.delloro.com/market-research/data-center-infrastructure/}
#'
#' @export
get_ai_factory_segments <- function() {
  tibble::tibble(
    segment_id = 1:6,
    segment_name = c(
      "Accelerated Computing",
      "Networking & Interconnects",
      "AI-Optimized Storage",
      "Power & Cooling Systems",
      "Infrastructure & Facilities",
      "AI Software & Platforms"
    ),
    description = c(
      "GPUs (NVIDIA HGX B200, AMD MI300X), CPUs, DPUs (BlueField), custom AI ASICs (Google TPU, AWS Trainium), AI-optimized servers for training and inference",
      "NVLink for GPU-to-GPU communication, InfiniBand (NVIDIA Quantum), Spectrum-X Ethernet, optical interconnects, high-speed NICs for AI cluster fabrics",
      "High-performance parallel file systems (DDN, Weka, Vast), AI training data lakes, checkpointing storage, NVMe/NVMe-oF, GPU-direct storage",
      "Direct-to-chip liquid cooling, immersion cooling, power distribution units, UPS systems, transformers, energy-efficient electrical architectures for high-density racks (50-100kW+)",
      "AI-specialized data center construction, site development, modular facilities, rack-scale design (NVIDIA Omniverse DSX), power generation and grid infrastructure",
      "GPU orchestration (Run:ai), CUDA/TensorRT/Triton inference stack, NIM microservices, NeMo training platform, MLOps tools, cluster management, observability (Weights & Biases)"
    ),
    spend_category = c(
      "CapEx - Hardware",
      "CapEx - Hardware",
      "CapEx - Hardware/Software",
      "CapEx/OpEx - Systems",
      "CapEx - Facilities",
      "OpEx - Software"
    ),
    estimated_tam_share = c(0.50, 0.15, 0.08, 0.12, 0.10, 0.05)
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
#'   - Key demand drivers with source references
#'   - Baseline market sizing from tier-1 analyst reports
#'   - Focus areas for company identification
#'   - Instruction to use web search for updated data
#'
#' @details
#' **Purpose:**
#' Provides LLM agents with referenced market context about the AI Factory
#' buildout trend. Includes baseline market sizing from tier-1 sources so the
#' agent has an anchor, but instructs it to verify and update via web search.
#'
#' **Demand Driver References:**
#' - GenAI boom: Menlo Ventures 2025 State of GenAI; Deloitte TMT Predictions 2026
#' - Sovereign AI: McKinsey "Accelerating Europe's AI adoption"; IISS "Sovereign AI"
#' - Enterprise AI: Deloitte "Growing demand for AI computing"; HPE/NVIDIA AI Factories
#' - Agentic AI: IDC Agentic AI forecast (>26% of IT spend by 2029)
#' - Training-to-Inference shift: Deloitte TMT Predictions 2026 (inference = 2/3 of compute)
#'
#' **Market Sizing References:**
#' - McKinsey: $6.7T cumulative global DC investment by 2030 ($5.2T AI-specific)
#' - Dell'Oro Group: DC capex at 21% CAGR through 2029, surpassing $1T
#' - Goldman Sachs: Hyperscaler capex >$600B in 2026 (~75% AI-tied)
#' - IDC: AI infrastructure spending reaching $758B by 2029
#'
#' **Assumptions:**
#' - Agent has access to web search for current/updated market data
#' - Hyperscalers (MSFT, GOOGL, AMZN, META, ORCL) are primary demand drivers
#'
#' **Usage:**
#' Typically passed to Market Mapping Agent during Stage 2 of the pipeline.
#'
#' @export
get_market_context <- function() {
  "AI Factory buildout refers to the infrastructure investments by hyperscalers
(Microsoft, Google, Amazon, Meta, Oracle) and enterprises to deploy large-scale
AI training and inference capabilities.

## Key Demand Drivers

1. **Generative AI Boom**: Foundation models driving massive compute demand.
   Enterprise GenAI spending grew from $1.7B (2023) to $37B (2025) (Menlo Ventures).
   Inference workloads projected to account for ~2/3 of all compute by 2026 (Deloitte).

2. **Sovereign AI**: Countries building national AI infrastructure. Saudi Arabia
   ($100B Project Transcendence), Canada ($2B Sovereign AI Compute Strategy),
   South Korea (260K+ GPUs), EU sovereign cloud spending up 83% YoY (McKinsey, IISS).

3. **Enterprise AI Adoption**: On-premise and hybrid AI deployments. A single
   72-GPU rack costs $3-5M. HPE and NVIDIA co-developing 'secure AI factories'
   for enterprise (Deloitte, HPE).

4. **Agentic AI / Post-Training Compute**: IDC forecasts agentic AI will exceed
   26% of worldwide IT spending by 2029 ($1.3T). Requires persistent compute,
   fundamentally different from interactive inference.

5. **Training-to-Inference Shift**: The field is pivoting from training toward
   mass-scale inference, shifting demand toward different chip types, networking
   topologies, and cooling profiles (Deloitte TMT Predictions 2026).

## Market Sizing Anchors (use web search to verify/update)

- McKinsey: $6.7T cumulative global data center investment by 2030 ($5.2T AI-specific),
  AI-ready capacity growing at ~33%/yr
- Dell'Oro Group: Data center capex at 21% CAGR through 2029, surpassing $1T by 2029
- Goldman Sachs: Hyperscaler capex >$600B in 2026 (~75% AI-tied)
- IDC: AI infrastructure spending reaching $758B by 2029

These are baseline anchors. Use web search to find the latest estimates and
cross-check against recent earnings calls and analyst reports.

## Company Identification Focus

Focus on public companies with direct revenue exposure to AI Factory buildout:
- Hardware (GPUs, accelerators, networking, servers, storage)
- Infrastructure services (data center REITs, power/cooling, construction)
- Software platforms (orchestration, MLOps, inference serving, monitoring)
- Component suppliers (optical interconnects, power systems, cooling technology)"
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
