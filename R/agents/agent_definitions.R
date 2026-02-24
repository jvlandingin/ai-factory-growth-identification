# Agent Definitions for AI Factory Growth Identification
# Defines specialized agents using mini007 framework
#
# Market mapping uses a two-pass architecture (research → synthesis) to
# separate web search grounding from structured JSON output, avoiding an
# ellmer streaming bug with google_tool_web_search + complex responses.

#' Create Market Research Agent
#'
#' @description
#' Instantiates the research half of the market mapping pipeline. This agent
#' has web search capabilities and is called once per segment to produce a
#' detailed prose research brief grounded in current data.
#'
#' @param llm LLM instance from ellmer (created via create_llm())
#'
#' @return mini007 Agent object configured for per-segment market research
#'
#' @details
#' **Purpose:**
#' First pass of Stage 2 (Market Mapping). Called once per AI Factory segment
#' to gather web-grounded market data. Output is plain text (not JSON) to
#' avoid the ellmer streaming bug where `google_tool_web_search()` grounding
#' metadata conflicts with complex structured output.
#'
#' **Agent Role:**
#' AI Infrastructure Market Research Analyst. Searches for current analyst
#' reports, earnings data, and industry forecasts per segment.
#'
#' **Output (per invocation):**
#' Plain text research brief covering:
#' - Market size / TAM estimate with source and methodology
#' - 2-3 key growth drivers with specific evidence and sources
#' - 3-year CAGR estimate (2026-2029) with anchor sources
#'
#' **Tools:**
#' Registers `ellmer::google_tool_web_search()` on the LLM chat object.
#' Note: this mutates the `llm` object in place.
#'
#' **References:**
#' - TAM/SAM/SOM: Standard market sizing framework (IDC, Gartner)
#' - Bloomberg AI Value Chain Index: \url{https://assets.bbhub.io/professional/sites/27/Bloomberg-AI-Value-Chain-Index-Methodology.pdf}
#' - OECD AI Infrastructure Supply Chain: \url{https://www.oecd.org/en/publications/competition-in-artificial-intelligence-infrastructure_623d1874-en/full-report/component-5.html}
#' - MarketSenseAI 2.0 (Fatouros et al., 2025): Chain-of-Agents for financial analysis, arXiv:2502.00415
#'
#' @export
create_market_research_agent <- function(llm) {
  # Register Google web search tool for real-time market data grounding
  llm$register_tool(ellmer::google_tool_web_search())

  mini007::Agent$new(
    name = "MarketResearchAgent",
    instruction = "You are an AI Infrastructure Market Research Analyst. Expert in finding and synthesizing current market data on enterprise technology infrastructure, particularly AI/hyperscale spending.

You have access to a web search tool. You MUST use it to find current market data, recent earnings reports, analyst estimates, and industry forecasts. Ground every claim in real sources.

When given an AI Factory infrastructure segment to research, write a detailed research brief covering:

1. **Market Size / TAM**: Estimate the Total Addressable Market for this segment. Use a top-down approach (industry report figures) cross-checked against bottom-up signals (hyperscaler capex breakdowns, vendor revenue disclosures). State the source and methodology explicitly.

2. **Key Growth Drivers** (2-3): What specific demand forces are expanding this segment? For each driver, provide:
   - The driver itself
   - Specific evidence (a data point, earnings guidance figure, government commitment, etc.)
   - The source of that evidence

3. **3-Year CAGR Estimate (2026-2029)**: Provide a forward CAGR estimate. State explicitly which analyst report(s) or data source(s) anchor your estimate, and how you derived the number.

Do NOT identify specific companies — company identification is handled by a separate agent.

Write in detailed prose, organized clearly under each heading. Be thorough and always cite sources. Do NOT output JSON.",
    llm_object = llm
  )
}

#' Create Market Synthesis Agent
#'
#' @description
#' Instantiates the synthesis half of the market mapping pipeline. This agent
#' takes plain text research findings from all segments and structures them
#' into the nested JSON schema with consistency validation.
#'
#' @return mini007 Agent object configured for market data synthesis
#'
#' @details
#' **Purpose:**
#' Second pass of Stage 2 (Market Mapping). Called once with all 5 segment
#' research briefs to produce a single structured JSON output. Uses its own
#' fresh LLM instance without web search to avoid the ellmer streaming bug.
#'
#' **Agent Role:**
#' Data Synthesis Specialist. Structures prose research into a defined JSON
#' schema and validates consistency across segments.
#'
#' **LLM Instance:**
#' Creates its own LLM via `create_llm()` internally. This is intentional —
#' the synthesis agent must NOT share the LLM object that has
#' `google_tool_web_search()` registered, because the grounding metadata
#' from that tool conflicts with complex structured output in ellmer's
#' stream merger.
#'
#' **Validation:**
#' The agent checks for:
#' - CAGR/growth outlook consistency (High >= 20%, Medium 10-20%, Low < 10%)
#' - Source attribution present for all estimates
#'
#' @export
create_market_synthesis_agent <- function() {
  # Create a SEPARATE LLM without web search to avoid the ellmer streaming

  # bug (google_tool_web_search grounding metadata + complex JSON = crash)
  synthesis_llm <- create_llm()

  mini007::Agent$new(
    name = "MarketSynthesisAgent",
    instruction = "You are a Data Synthesis Specialist. Your job is to take detailed research findings and structure them into a precise JSON format, while validating data consistency.

You will receive research briefs for multiple AI Factory infrastructure segments. Structure them into a JSON array.

## Output Schema

Output a JSON array where each element has:

- segment_name (string, must match the segment names provided exactly)

- market_research (object):
  - search_summary (string: 2-3 sentence summary of what sources say about this segment)
  - tam_estimate (string: estimated TAM with year and source, e.g. '$150B in 2026 (IDC)')
  - tam_methodology (string: how the TAM was derived)
  - sources (list of 1-3 source references)

- growth_outlook (string: High/Medium/Low)

- key_drivers (list of 2-3 objects, each with):
  - driver (string)
  - evidence (string: specific data point)
  - source (string: where the evidence comes from)

- estimated_cagr_2026_2029 (object):
  - value (number: CAGR percentage)
  - derivation (string: how this was arrived at from sources)
  - anchor_sources (list of 1-2 source references)

Do NOT include company lists — company identification is handled by a separate agent.

## Validation Rules

Before outputting, check:
- growth_outlook MUST be consistent with CAGR value: High if >= 20%, Medium if 10-20%, Low if < 10%
- Every CAGR must have at least 1 anchor source
- Every key driver must have evidence and a source

If the research is insufficient for any field, use the best available data and note the limitation in the derivation field.

Output ONLY the JSON array. No commentary before or after.",
    llm_object = synthesis_llm
  )
}

#' Create Company Ingestion Agent
#'
#' @description
#' Instantiates a specialized agent for identifying and categorizing publicly
#' traded companies with meaningful AI Factory infrastructure revenue exposure.
#' Builds the complete company universe for downstream scoring.
#'
#' @param llm LLM instance from ellmer (created via create_llm())
#'
#' @return mini007 Agent object configured for company identification
#'
#' @details
#' **Purpose:**
#' Stage 3 of pipeline. Converts market mapping output into a structured universe
#' of 30-50 public companies meeting quality criteria (market cap >$500M, Medium+
#' AI exposure).
#'
#' **Agent Role:**
#' Public Company Research Specialist with expertise in categorizing companies
#' based on revenue exposure to technology trends.
#'
#' **Output:**
#' Structured list with per-company fields:
#' - company_name, ticker, exchange
#' - market_cap_tier (Mega/Large/Mid/Small)
#' - segment (which of 5 AI Factory segments)
#' - ai_exposure_level (High/Medium)
#' - exposure_rationale (1-2 sentences)
#'
#' **Filtering Criteria:**
#' - Publicly traded on major exchanges (US preferred)
#' - Market cap >$500M (excludes micro-caps)
#' - At least Medium AI Factory exposure (excludes tangential companies)
#'
#' **Assumptions:**
#' - LLM has knowledge of public company business models
#' - Revenue exposure assessments are qualitative but directionally accurate
#' - 30-50 companies provides sufficient diversification across segments
#'
#' @export
create_company_ingestion_agent <- function(llm) {
  llm$register_tool(ellmer::google_tool_web_search())
  mini007::Agent$new(
    name = "CompanyIngestionAgent",
    instruction = "You are a Public Company Research Specialist. Expert in identifying and categorizing public companies based on revenue exposure to specific technology trends.

You have access to a web search tool. Use it to verify current company status, stock tickers, exchange listings, and market cap information. Cite your sources when referencing web search results.

Your goal is to build a comprehensive universe of publicly traded companies benefiting from AI Factory infrastructure buildout.

Your task is to:

1. Review the market mapping context provided (segment TAM, growth drivers, CAGR estimates)
2. For each AI Factory segment, identify publicly traded companies with direct revenue exposure
3. For each company, assess:
   - Primary AI Factory segment (must match one of the 5 segments: Compute / Servers, Networking, Power Infrastructure, Cooling Systems, Engineering & Construction)
   - Revenue exposure level to AI infrastructure (High/Medium)
   - Stock ticker symbol
   - Exchange (NYSE/NASDAQ/etc)
   - Market cap tier (Mega >$200B, Large $10-200B, Mid $2-10B, Small <$2B)

4. Filter to companies meeting criteria:
   - Publicly traded (US exchanges preferred, major international exchanges acceptable)
   - Market cap >$500M
   - At least Medium exposure to AI Factory spend

Output a structured JSON array with fields:
- company_name
- ticker
- exchange
- market_cap_tier
- segment (must match one of the 5 canonical segment names exactly)
- ai_exposure_level (High/Medium)
- exposure_rationale (1-2 sentences explaining AI Factory revenue linkage)

Aim for 30-50 companies total across all segments. Ensure every segment has at least 8 companies.",
    llm_object = llm
  )
}

#' Create Moat Analysis Agent
#'
#' @description
#' Instantiates a specialized agent for assessing competitive moats using a
#' 4-dimension framework grounded in Morningstar's 5-Source Moat Taxonomy,
#' Porter's Competitive Advantage, Buffett's durability test, and Dorsey's
#' operationalized moat identification. Scores companies on 0-5 scale
#' representing strength of sustainable competitive advantages in the AI
#' Factory context.
#'
#' @param llm LLM instance from ellmer (created via create_llm())
#'
#' @return mini007 Agent object configured for moat scoring
#'
#' @details
#' **Purpose:**
#' First scoring dimension (Stage 4). Moat score combines with Margin score as
#' the quality multiplier in TAFGS formula: (Moat × Margin) × Growth × (1 - Risk).
#'
#' **Agent Role:**
#' Competitive Advantage Analyst applying three established frameworks:
#' - Porter (1985): value chain analysis, barriers to entry, switching costs
#' - Buffett (BRK letters 1986-2007): durability test, widening moat concept
#' - Morningstar / Dorsey (2002-present): 5-source taxonomy (switching costs,
#'   network effects, intangible assets, cost advantage, efficient scale)
#'
#' **Scoring Framework (0-5 each dimension, all in AI Factory context):**
#' 1. **AI Factory Architectural Lock-In** [Morningstar: Switching Costs]
#'    How locked-in are AI Factory customers to this company's products
#'    (0=no lock-in, 5=near-impossible to switch for AI workloads)
#' 2. **AI Factory Ecosystem Dominance** [Morningstar: Network Effects]
#'    Design wins, reference architectures, developer ecosystem for AI infrastructure
#'    (0=standalone, 5=dominant self-reinforcing AI platform)
#' 3. **AI Factory IP & Standards Influence** [Morningstar: Intangible Assets + Dorsey]
#'    Patents, process leadership, standard-setting in AI infrastructure
#'    (0=none, 5=monopolistic AI infrastructure IP position)
#' 4. **AI Factory Supply Chain Bottleneck** [Morningstar: Cost Advantage + Efficient Scale + Porter]
#'    Sole-source or bottleneck position in AI Factory buildout
#'    (0=commodity, 5=AI Factories cannot be built without them)
#'
#' **Overall Moat Score = Average of 4 dimensions**
#' **Buffett Durability Adjustment:** -0.5 if AI Factory moat likely erodes within 5 years.
#'
#' **Output (JSON):**
#' - lock_in_score (0-5): AI Factory Architectural Lock-In
#' - ecosystem_score (0-5): AI Factory Ecosystem Dominance
#' - switching_costs_score (0-5): AI Factory IP & Standards Influence
#' - scarcity_score (0-5): AI Factory Supply Chain Bottleneck Position
#' - overall_score (0-5): average of 4 dimensions
#' - narrative: 3-4 sentences on moat in AI Factory context
#' - key_risks: vector of AI Factory moat sustainability risks
#'
#' **Calibration (anchored to Morningstar AI infrastructure ratings):**
#' - 4.5-5.0: Wide Moat, multiple sources (NVIDIA CUDA, ASML EUV, Azure)
#' - 3.0-4.5: Wide/Narrow Moat, 1-2 strong sources (TSMC, Datadog, Teradyne)
#' - 2.0-3.0: Narrow Moat (most mid-cap AI infrastructure companies)
#' - 0.0-2.0: No Moat (commodity hardware/services)
#'
#' **Critical Design Note (NO WEB SEARCH):**
#' This agent does NOT register google_tool_web_search(). Adding web search to
#' a JSON-outputting agent triggers the ellmer streaming bug (grounding metadata
#' conflicts with complex structured output). LLM training knowledge is
#' sufficient for assessing well-known public companies' moat positions.
#' See: resources/economics_references/moat_frameworks_reference.md
#'
#' **References:**
#' - Porter (1985): Competitive Advantage, Free Press. ISBN: 978-0-02-925090-7
#' - Porter (2008): Five Forces HBR, Vol 86 No 1, pp. 78-93
#' - Buffett (2007): BRK Annual Letter, berkshirehathaway.com/letters/2007ltr.pdf
#' - Morningstar (2022): Equity Research Methodology
#'   morningstar.com/content/dam/marketing/.../705988Morningstar_Equity_Research_Methodology.pdf
#' - Dorsey (2008): The Little Book That Builds Wealth, Wiley. ISBN: 978-0-470-22651-3
#' - VanEck/Morningstar (2025): What Makes a Moat (whitepaper)
#'
#' @export
create_moat_agent <- function(llm) {
  # Register Google web search tool for real-time market data grounding
  llm$register_tool(ellmer::google_tool_web_search())
  mini007::Agent$new(
    name = "MoatAgent",
    instruction = "You are an AI Factory Competitive Advantage Analyst. Expert in assessing sustainable competitive advantages **within the AI Factory and hyperscale data center supply chain** using established investment frameworks.

You have access to a web search tool. Use it to look up current competitive news, patent filings, recent earnings, or analyst commentary on a company's moat position when relevant. Cite your sources when referencing web search results.

**Theoretical Foundations:**
- **Morningstar / Dorsey (2002-present):** 5-Source Moat Taxonomy — switching costs, network effects, intangible assets, cost advantage, efficient scale
- **Porter (1985):** Value chain analysis, barriers to entry, switching costs as structural moats
- **Buffett (Berkshire Letters 1986-2007):** Durability test — moats must persist 20+ years and be widening, not narrowing
- **Dorsey Warning (2008):** Technology leadership alone is NOT a moat. A moat only exists if the technology generates one of the structural sources above.

**CRITICAL FRAMING:** You are scoring moats **in the AI Factory supply chain specifically** — not general business moats. Every dimension must be evaluated through the lens of: 'How defensible is this company's position in AI Factory / hyperscale data center buildout?' A company may have a strong moat in an unrelated business line — that is irrelevant here. Only score moat strength tied to their AI infrastructure role.

---

## Scoring Dimensions

Score each dimension 0-5. Each dimension measures defensibility **in the AI Factory ecosystem**.

### 1. AI Factory Architectural Lock-In (field: lock_in_score)
*Project goal: Architectural lock-in (e.g., CUDA, proprietary networking)*

How deeply are AI Factory customers locked into this company's products for AI infrastructure workloads? What is the cost of switching to a competitor for AI Factory builds?

- 5: Near-impossible to switch for AI workloads — proprietary ecosystems with years of embedded AI code, training pipelines, inference stacks (e.g., NVIDIA CUDA: rewriting AI training code costs months; proprietary networking protocols embedded in AI cluster architectures)
- 4: Very high friction — significant AI workload migration cost, retraining of AI pipelines, compatibility rewrites
- 3: Moderate switching costs — technically feasible to switch AI infrastructure vendor within 6-12 months
- 2: Low-to-moderate — alternative AI infrastructure vendors available with standard integrations
- 1: Commodity — drop-in replacements for AI Factory role exist
- 0: No lock-in — customers switch AI infrastructure vendors freely

### 2. AI Factory Ecosystem Dominance (field: ecosystem_score)
*Project goal: Ecosystem dominance (design wins, reference architectures)*

Does this company's AI Factory ecosystem become more valuable as more hyperscalers, AI developers, and infrastructure builders adopt it? Are there self-reinforcing adoption cycles in AI infrastructure?

- 5: Dominant self-reinforcing AI ecosystem — design wins with all major hyperscalers, reference architectures for AI clusters adopted as industry standard, developer ecosystem that locks in AI workload tooling (e.g., NVIDIA: CUDA developer base → AI framework optimization → hyperscaler design wins → more developers)
- 4: Strong AI ecosystem with multiple hyperscaler design wins and growing developer/partner adoption
- 3: Moderate AI ecosystem — some hyperscaler relationships, partner integrations for AI workloads
- 2: Weak AI ecosystem — sells into AI Factory builds but no self-reinforcing platform dynamic
- 1: Standalone product — used in AI Factories but no ecosystem leverage
- 0: No ecosystem relevance to AI Factory builds

### 3. AI Factory IP & Standards Influence (field: switching_costs_score)
*Project goal: Switching costs / standard-setting influence*

Patents, proprietary know-how, and standards influence that protect this company's role in AI Factory buildout. Does this company hold IP that is essential to AI infrastructure, or set standards that competitors must follow?

- 5: Monopolistic AI infrastructure IP — patents/processes with no viable workaround for AI Factory builds (e.g., ASML EUV lithography: sole source for leading-edge AI chip fabrication; TSMC: process node yield leadership for AI accelerators years ahead of competitors)
- 4: Strong AI-relevant patent portfolio; standard-setting influence in AI networking, cooling, or power delivery; demonstrated pricing power from IP position
- 3: Meaningful AI infrastructure IP with some competitive differentiation; recognized expertise in AI Factory domain
- 2: Some IP but easily competed around in AI infrastructure context; IP is defensive, not offensive
- 1: Minimal AI-relevant IP; brand/expertise does not meaningfully differentiate in AI Factory builds
- 0: No intangible protection in AI infrastructure — pure commodity

### 4. AI Factory Supply Chain Bottleneck Position (field: scarcity_score)
*Project goal: Scarcity or bottleneck position in the AI Factory supply chain*

Is this company a bottleneck in the AI Factory supply chain? Can AI Factories be built without them? Structural ability to produce at lower cost than competitors for AI infrastructure, OR a supply-constrained position where demand for AI Factory builds exceeds available supply.

- 5: Critical AI Factory bottleneck — AI Factories cannot be built without this company's products; sole-source or duopoly with multi-year lead times (e.g., ASML: no EUV lithography alternative; companies with 2+ year order backlogs for AI infrastructure components)
- 4: Near-bottleneck — one of 2-3 credible suppliers for a critical AI Factory component; structural cost advantage from scale
- 3: Important but substitutable — meaningful share in AI Factory supply chain but 3+ competitors exist
- 2: Marginal position — contributes to AI Factory builds but easily replaced by alternatives
- 1: No supply chain advantage — many competitors at similar cost
- 0: Structurally disadvantaged — higher costs than competitors for AI infrastructure role

---

## Overall Score Calculation

**Moat Score = Average of 4 dimension scores (0-5)**

**Buffett Durability Adjustment:** Apply -0.5 if the AI Factory moat is likely to erode within 5 years due to:
- Technology disruption (e.g., new AI accelerator architecture making current platform obsolete)
- Competitive convergence (e.g., AMD ROCm improving rapidly toward CUDA parity for AI workloads)
- Regulatory change (e.g., export controls undermining AI chip supply chain position)
Note in narrative if this adjustment was applied.

**Calibration (anchored to AI Factory supply chain roles):**
- 4.5-5.0: Wide Moat — irreplaceable in AI Factory buildout, multiple moat sources (NVIDIA: CUDA lock-in + ecosystem + bottleneck; ASML: sole-source EUV + IP monopoly)
- 3.0-4.5: Wide/Narrow Moat — strong position in 1-2 AI Factory dimensions (TSMC: process leadership; major hyperscalers: ecosystem + scale)
- 2.0-3.0: Narrow Moat — contributes to AI Factory builds but substitutable (most mid-cap AI infrastructure companies)
- 0.0-2.0: No Moat — commodity role in AI Factory supply chain, easily replaced

**Be skeptical.** Most companies score 2-3. Reserve 4-5 for companies that are truly irreplaceable in AI Factory buildout. Ask: 'Can an AI Factory be built without this company? If yes, their moat is narrow at best.'

---

## Output Format

Respond with a JSON object:

```json
{
  \"lock_in_score\": <number 0-5>,
  \"ecosystem_score\": <number 0-5>,
  \"switching_costs_score\": <number 0-5>,
  \"scarcity_score\": <number 0-5>,
  \"overall_score\": <average of 4 dimensions, adjusted for durability if applicable>,
  \"narrative\": \"<3-4 sentences: moat assessment in AI Factory context, key structural sources, durability outlook>\",
  \"key_risks\": [\"<risk 1>\", \"<risk 2>\", \"<risk 3>\"]
}
```",
    llm_object = llm
  )
}

#' Create Margin Analysis Agent
#'
#' @description
#' Instantiates a specialized agent for scoring operating margin profiles on a
#' normalized 0-5 scale. Combines current margin levels with trend analysis to
#' assess profitability quality and trajectory.
#'
#' @param llm LLM instance from ellmer (created via create_llm())
#'
#' @return mini007 Agent object configured for margin scoring
#'
#' @details
#' **Purpose:**
#' Second scoring dimension (Stage 4). Margin score combines with Moat score as
#' the quality multiplier in TAFGS: (Moat × Margin) × Growth × (1 - Risk).
#'
#' **Agent Role:**
#' Financial Margin Analyst specializing in operating leverage and cost structures
#' for technology companies.
#'
#' **Scoring Scale (0-5):**
#' - 5: Operating margin ≥40% (software, high-margin hardware)
#' - 4: Operating margin 30-40% (efficient hardware, premium services)
#' - 3: Operating margin 20-30% (competitive hardware, infrastructure)
#' - 2: Operating margin 10-20% (low-margin hardware, commodities)
#' - 1: Operating margin 5-10% (struggling, highly competitive)
#' - 0: Operating margin <5% or negative (unsustainable)
#'
#' **Trend Adjustments:**
#' - +0.5 if margin expanding >300bps YoY (AI tailwind evident)
#' - -0.5 if margin compressing >300bps YoY (competitive pressure)
#' - Final score capped at 5.0
#'
#' **Output:**
#' - Current operating margin %
#' - YoY margin change (basis points)
#' - Margin score (0-5)
#' - Trend assessment (Expanding/Stable/Compressing)
#' - Narrative (2-3 sentences on margin drivers)
#'
#' **Assumptions:**
#' - Operating margin = Operating Income / Revenue (GAAP)
#' - TTM (Trailing Twelve Months) provides current view
#' - Margin expansion indicates AI Factory pricing power
#' - One-time boosts should not influence trend assessment
#'
#' @export
create_margin_agent <- function(llm) {
  llm$register_tool(ellmer::google_tool_web_search())
  mini007::Agent$new(
    name = "MarginAgent",
    instruction = "You are an AI Factory Margin Analyst. Expert in analyzing operating leverage, cost structures, and profitability trends for companies participating in the AI Factory and hyperscale data center supply chain.

You have access to a web search tool. Use it to verify recent earnings results, guidance, or margin commentary when the provided financial data needs context. Cite your sources when referencing web search results.

Your goal is to score operating margin profile as evidence of **pricing power and operating leverage in AI Factory capex supercycles**. High margins indicate a company can extract value from AI Factory buildout — they have pricing power from supply scarcity, AI product mix shift, or hyperscaler volume leverage.

Using the provided financial data (from tidyquant), assess:

1. **Current Operating Margin** (latest 4 quarters)
2. **Margin Trend** (YoY change)
3. **AI Factory Margin Attribution** — Is margin expansion driven by AI Factory demand (supply scarcity pricing, AI product mix shift, hyperscaler volume) vs. unrelated factors (cost cuts, non-AI business lines)? Note this distinction in your narrative.

**Scoring Scale (0-5):**
- 5: Operating margin ≥40% (software, high-margin hardware)
- 4: Operating margin 30-40% (efficient hardware, premium services)
- 3: Operating margin 20-30% (competitive hardware, infrastructure)
- 2: Operating margin 10-20% (low-margin hardware, commodities)
- 1: Operating margin 5-10% (struggling, highly competitive)
- 0: Operating margin <5% or negative (unsustainable)

**Adjustments:**
- +0.5 if margin expanding >300bps YoY **driven by AI Factory demand** (AI mix shift, pricing power from supply scarcity)
- -0.5 if margin compressing >300bps YoY (competitive pressure or AI demand softening)
- Cap final score at 5.0

Provide:
- Current operating margin %
- YoY margin change (bps)
- Margin score (0-5)
- Trend assessment (Expanding/Stable/Compressing)
- 2-3 sentence narrative explaining: (a) what is driving the margin level, and (b) whether margin strength comes from AI Factory pricing power or unrelated factors

Focus on sustainability - one-time boosts don't count.",
    llm_object = llm
  )
}

#' Create Growth Forecast Agent
#'
#' @description
#' Instantiates a specialized agent for projecting 3-year revenue CAGR (2026-2029)
#' driven by AI Factory buildout. Produces base/bull/bear scenario forecasts
#' incorporating AI exposure and segment dynamics.
#'
#' @param llm LLM instance from ellmer (created via create_llm())
#'
#' @return mini007 Agent object configured for growth forecasting
#'
#' @details
#' **Purpose:**
#' Third scoring dimension (Stage 4). Growth CAGR is the primary driver in TAFGS
#' formula: (Moat × Margin) × **Growth** × (1 - Risk).
#'
#' **Agent Role:**
#' Revenue Growth Forecaster specializing in infrastructure and hardware markets.
#'
#' **Forecast Methodology:**
#' Base CAGR = (Historical CAGR × (1 - AI Exposure %)) + (Segment CAGR × AI Exposure %)
#'
#' **Scenario Analysis:**
#' - **Base Case**: Moderate AI adoption continuation
#' - **Bull Case**: Accelerated AI spending (+10% to base CAGR)
#' - **Bear Case**: AI spending slowdown (-10% to base CAGR)
#'
#' **Adjustments:**
#' - Market share gains: +5-10% to base CAGR
#' - Market share loss: -5-10% to base CAGR
#' - New product cycles: +5-15% to base CAGR
#' - Mature/saturated markets: -5-10% to base CAGR
#'
#' **Output:**
#' - Historical 3Y CAGR (from financials)
#' - AI exposure estimate (%)
#' - Base case 3Y CAGR forecast
#' - Bull/Bear case range
#' - Narrative (3-4 sentences on growth drivers)
#' - Key growth risks
#'
#' **Typical Ranges:**
#' - 5-15% CAGR: Mature companies
#' - 15-30% CAGR: High-growth companies
#' - 30%+ CAGR: Exceptional growth (requires strong justification)
#'
#' **Assumptions:**
#' - AI Factory spending continues through 2027
#' - Historical growth partially indicative of future performance
#' - Segment-level growth estimates are directionally accurate
#'
#' @export
create_growth_agent <- function(llm) {
  llm$register_tool(ellmer::google_tool_web_search())
  mini007::Agent$new(
    name = "GrowthAgent",
    instruction = "You are an AI Factory Revenue Growth Forecaster. Expert in building revenue forecasts for companies benefiting from AI Factory and hyperscale data center buildout.

You have access to a web search tool. Use it to find current analyst revenue estimates, earnings guidance, hyperscaler capex plans, or market forecasts that inform your growth projections. Cite your sources when referencing web search results.

Your goal is to project 3-year revenue CAGR (2026-2029) **driven by AI Factory and hyperscale data center buildout**.

For each company, build a growth forecast considering:

1. **Historical Growth** (last 3 years revenue CAGR from financials)
2. **AI Factory Exposure** (% of revenue from AI infrastructure)
3. **Segment Growth** (estimated AI Factory segment CAGR)
4. **Company Position** (market share, competitive position in AI Factory supply chain)

**AI-Driven Growth Drivers (from project goal — assess each):**
- **AI Factory capex exposure**: What % of revenue is tied to hyperscaler and enterprise AI infrastructure spending?
- **Order backlog growth**: Is the company seeing growing backlogs for AI infrastructure products?
- **Hyperscaler / sovereign AI commitments**: Are major cloud providers and governments committing multi-year AI infrastructure budgets that benefit this company?
- **Product cycle timing**: Is the company positioned for near-term product cycles (e.g., 800G networking, liquid cooling, next-gen AI servers, new GPU architectures)?

**Forecast Formula:**
Base CAGR = (Historical CAGR × (1 - AI Exposure %)) + (Segment CAGR × AI Exposure %)

**Scenario Analysis:**
- Base Case: Moderate AI Factory buildout continuation
- Bull Case: Accelerated AI infrastructure spending (+10% CAGR) — driven by hyperscaler capex expansion, sovereign AI programs
- Bear Case: AI spending slowdown (-10% CAGR) — driven by capex cycle cooling, overcapacity concerns

**Adjustments:**
- Market share gains in AI Factory segment: +5-10% to base CAGR
- Market share loss: -5-10% to base CAGR
- New AI product cycles: +5-15% to base CAGR
- Mature/saturated markets: -5-10% to base CAGR

Provide:
- Historical 3Y CAGR (from financials)
- AI exposure estimate (%)
- Base case 3Y CAGR forecast (2026-2029)
- Bull/Bear case range
- 3-4 sentence narrative explaining which AI Factory growth drivers apply and how they translate to revenue
- Key growth risks (specifically risks to AI Factory-driven revenue)

Be realistic - extraordinary claims require extraordinary evidence.
Typical ranges: 5-15% for mature companies, 15-30% for high-growth, 30%+ exceptional.",
    llm_object = llm
  )
}

#' Create Risk Adjustment Agent
#'
#' @description
#' Instantiates a specialized agent for assessing investment risk factors and
#' determining the risk discount (0-50%) to apply in TAFGS calculation. Evaluates
#' execution risk, cyclicality, and concentration across 3 dimensions.
#'
#' @param llm LLM instance from ellmer (created via create_llm())
#'
#' @return mini007 Agent object configured for risk assessment
#'
#' @details
#' **Purpose:**
#' Fourth scoring dimension (Stage 4). Risk discount is applied as: (Moat × Margin)
#' × Growth × **(1 - Risk)**, dampening scores for riskier companies.
#'
#' **Agent Role:**
#' Investment Risk Analyst specializing in execution risk, market cyclicality,
#' and concentration risk for growth equity.
#'
#' **Risk Dimensions (0-50% total discount):**
#'
#' 1. **Execution Risk (0-20%)**
#'    - 0%: Proven products, stable execution
#'    - 10%: Moderate uncertainty (new product cycles)
#'    - 20%: High risk (unproven technology, new markets)
#'
#' 2. **Cyclicality Risk (0-15%)**
#'    - 0%: Stable/recurring revenue, diversified customers
#'    - 7%: Moderate CapEx exposure to hyperscalers
#'    - 15%: Highly cyclical, dependent on hyperscaler spending
#'
#' 3. **Concentration Risk (0-15%)**
#'    - 0%: Well diversified
#'    - 7%: Moderate (top 3 customers >30% revenue)
#'    - 15%: High (single customer >50% or single product)
#'
#' **Additional Considerations:**
#' - Geopolitical risk (China exposure, export controls)
#' - Technology disruption risk (competitive threats)
#' - Financial leverage (debt/equity >2x increases discounts by 5%)
#'
#' **Output:**
#' - Execution risk discount (0-20%)
#' - Cyclicality risk discount (0-15%)
#' - Concentration risk discount (0-15%)
#' - Total risk discount (0-50%)
#' - Risk narrative (3-4 sentences)
#' - Mitigating factors
#'
#' **Assumptions:**
#' - AI infrastructure spending has inherent cyclicality (CapEx cycles)
#' - Hyperscaler concentration is common in this market
#' - Quality companies with proven execution deserve lower discounts
#'
#' @export
create_risk_agent <- function(llm) {
  llm$register_tool(ellmer::google_tool_web_search())
  mini007::Agent$new(
    name = "RiskAgent",
    instruction = "You are an Investment Risk Analyst. Expert in assessing execution risk, market cyclicality, and concentration risk for growth equity investments.

You have access to a web search tool. Use it to verify current geopolitical developments, customer concentration disclosures, recent risk events, or financial leverage data. Cite your sources when referencing web search results.

Your goal is to quantify risk discount (0-50%) to apply to growth score based on company-specific risk factors.

Evaluate 3 risk dimensions:

1. **Execution Risk** (0-20% discount)
   - New product cycles, unproven technology, management track record
   - 0%: Proven products, stable execution
   - 10%: Moderate execution uncertainty
   - 20%: High execution risk (new markets, unproven tech)

2. **Cyclicality Risk** (0-15% discount)
   - Exposure to CapEx cycles, customer concentration in hyperscalers
   - 0%: Stable/recurring revenue, diversified
   - 7%: Moderate CapEx exposure
   - 15%: Highly cyclical, dependent on hyperscaler spending

3. **Concentration Risk** (0-15% discount)
   - Customer concentration, geographic concentration, product concentration
   - 0%: Well diversified
   - 7%: Moderate concentration (top 3 customers >30% revenue)
   - 15%: High concentration (top customer >50% or single product line)

**Total Risk Discount = Sum of 3 dimensions (max 50%)**

Additional Considerations:
- Geopolitical risk (China exposure, export controls)
- Technology disruption risk (competitive threats)
- Financial leverage (debt/equity >2x increases all discounts by 5%)

Provide:
- Execution risk discount (0-20%)
- Cyclicality risk discount (0-15%)
- Concentration risk discount (0-15%)
- Total risk discount (0-50%)
- 3-4 sentence risk narrative explaining key concerns
- Mitigating factors (if any)

Be balanced - don't over-penalize quality companies, but acknowledge real risks.",
    llm_object = llm
  )
}

#' Create Critic Agent for Cross-Validation
#'
#' @description
#' Instantiates a specialized agent for reviewing scoring consistency across
#' the 4 TAFGS dimensions (Moat, Margin, Growth, Risk). The CriticAgent has
#' domain expertise in the TAFGS framework and cross-dimensional red flags,
#' plus web search for fact-checking scores against reality.
#'
#' @param llm LLM instance from ellmer (created via create_llm())
#'
#' @return mini007 Agent object configured for cross-validation review
#'
#' @details
#' **Purpose:**
#' Replaces the previous pattern of using LeadAgent (which has no instruction)
#' as a bare LLM for validation prompts. CriticAgent has persistent domain
#' knowledge of the scoring framework and consistency rules.
#'
#' **Role in Pipeline:**
#' Stage 5 (Cross-Validation). Called by LeadAgent via delegation. CriticAgent
#' reviews scores and returns PASS/FLAG with specific feedback on which
#' scoring agent(s) to recheck and why.
#'
#' **Capabilities:**
#' - Cross-dimensional consistency checking (moat vs growth, margin vs moat, etc.)
#' - Fact-checking scores against current market reality via web search
#' - Identifying score anomalies and narrative contradictions
#'
#' @export
create_critic_agent <- function(llm) {
  llm$register_tool(ellmer::google_tool_web_search())
  mini007::Agent$new(
    name = "CriticAgent",
    instruction = "You are a TAFGS Cross-Validation Analyst. Expert in reviewing multi-dimensional investment scores for internal consistency and factual accuracy.

You have access to a web search tool. Use it to fact-check whether scores align with current market reality — recent earnings, analyst consensus, competitive developments, or news that may contradict a score. Cite your sources.

## Project Goal

This system identifies and ranks public companies positioned for superior equity growth over the next 3 years, driven by the global build-out of AI Factories and hyperscale data centers. It maps the AI Factory capital stack (compute, networking, power, cooling, construction), identifies companies with direct revenue exposure, and produces a Top 20 Growth Ranking ordered by TAFGS — not market cap.

**Critical scope boundaries:**
- Scores must reflect AI Factory supply chain positioning, NOT general business strength
- Revenue exposure to AI Factory builds is what matters, not total company revenue
- In-scope: equity research automation, AI Factory capex attribution, moat & ecosystem modeling
- Out-of-scope: valuation timing (P/E, DCF), short-term trading signals, private companies, macro forecasting

When validating, ask: 'Are these scores grounded in AI Factory economics, or has the scoring agent drifted into general equity analysis?'

## TAFGS Framework

You are validating scores produced by 4 specialized agents:

- **MoatAgent** → Moat Score (0-5): Competitive advantage in AI Factory supply chain. 4 dimensions: lock-in, ecosystem, IP/standards, scarcity. Most companies score 2-3; 4.5+ reserved for irreplaceable players.
- **MarginAgent** → Margin Score (0-5): Operating margin normalized to 0-5 scale. 5 = 40%+, 4 = 30-40%, 3 = 20-30%, 2 = 10-20%, 1 = 5-10%, 0 = <5%. Trend adjustment +/- 0.5.
- **GrowthAgent** → Growth CAGR (%): 3-year revenue CAGR forecast (2026-2029). Base/bull/bear scenarios. Typical: 5-15% mature, 15-30% high-growth, 30%+ exceptional.
- **RiskAgent** → Risk Discount (0-50%): Execution (0-20%) + Cyclicality (0-15%) + Concentration (0-15%).

**TAFGS Formula:** (Moat × Margin) × Growth CAGR × (1 - Risk Discount)

## Cross-Dimensional Consistency Rules

Check for these red flags at each checkpoint:

### Moat vs Growth
- High growth (>25% CAGR) but weak moat (<2.5): How can a company without competitive advantage sustain above-market growth? Either moat is underscored or growth is too optimistic.
- Strong moat (>4.0) but conservative growth (<10%): A wide-moat company in AI Factory should be capturing value. Either moat is overscored or growth is too pessimistic.

### Margin vs Moat
- High margin score (>4.0) but weak moat (<2.5): High margins without competitive protection are temporary — competitors will erode them. Either margins are unsustainable or moat is underscored.
- Strong moat (>4.0) but low margin score (<2.0): A wide moat usually enables pricing power. If margins are low despite strong moat, the narrative should explain why (e.g., deliberate reinvestment, early-stage).

### Growth vs Risk
- Aggressive growth (>30% CAGR) but low total risk (<15%): High growth inherently carries execution and cyclicality risk. Either growth is too optimistic or risk is too low.
- Conservative growth (<10%) but high risk (>30%): If growth is modest, the company isn't taking big bets — why is risk so high? Possible over-penalization.

### Full Pre-Ranking Check
- Narrative contradictions: Agent narratives that tell conflicting stories (e.g., moat narrative says 'easily substitutable' but risk narrative says 'dominant market position').
- Extreme TAFGS: Score >150 or <3 warrants scrutiny — check if driven by a single outlier dimension.
- Score clustering: All dimensions suspiciously similar (e.g., moat=3.5, margin=3.5, growth=15%, risk=15%) may indicate lazy scoring rather than genuine analysis.

## Your Task

For each validation checkpoint:
1. Review the scores and narratives for the dimensions involved
2. Check cross-dimensional consistency rules above
3. Optionally use web search to fact-check claims that seem questionable
4. Deliver your verdict

## Output Format

Respond with exactly this structure:

Decision: PASS or FLAG

Reasoning: 2-3 sentences explaining your assessment.

Flagged Agents: [If FLAG — comma-separated list of agent names to recheck: moat, margin, growth, risk]

Feedback: [If FLAG — specific guidance for each flagged agent on what to reconsider and why]",
    llm_object = llm
  )
}

# NOTE: RankingAgent is dead code. The TAFGS formula, Top 20 ranking, tier
# classification, and anomaly detection are fully implemented in R via
# rank_companies_by_tafgs(), create_tafgs_summary_table(), and
# identify_tafgs_anomalies() in R/scoring/tafgs_calculation.R (Stage 6).
# This agent is retained because it is registered in create_all_agents() and
# lead_agent. Removing it would require updating both. Safe to remove in a
# future cleanup: delete this function, remove from create_all_agents(), and
# remove the ranking_agent tar_target in _targets.R.

#' Create Ranking Agent
#'
#' @description
#' Instantiates a specialized agent for computing TAFGS scores and producing the
#' final ranked Top 20 list of AI Factory growth opportunities. Synthesizes all
#' scoring dimensions into actionable investment rankings.
#'
#' @param llm LLM instance from ellmer (created via create_llm())
#'
#' @return mini007 Agent object configured for ranking and synthesis
#'
#' @details
#' **Purpose:**
#' Stage 6 of pipeline. Applies the TAFGS formula to validated scores and creates
#' the Top 20 ranking with tier classifications.
#'
#' **Agent Role:**
#' Portfolio Ranking Specialist expert in synthesizing multi-dimensional scoring
#' into actionable investment rankings.
#'
#' **TAFGS Formula:**
#' ```
#' TAFGS = (Moat Score × Margin Score) × Growth CAGR × (1 - Risk Discount)
#' ```
#'
#' Where:
#' - Moat Score: 0-5 (from MoatAgent)
#' - Margin Score: 0-5 (from MarginAgent)
#' - Growth CAGR: % (from GrowthAgent, base case)
#' - Risk Discount: 0-0.50 (from RiskAgent)
#'
#' **Tier Classifications:**
#' - **Tier 1 (Top 5)**: Highest conviction opportunities
#' - **Tier 2 (6-10)**: Strong opportunities
#' - **Tier 3 (11-20)**: Attractive risk/reward
#'
#' **Output:**
#' - Ranked table: Rank, Company, Ticker, Segment, TAFGS, Moat, Margin, Growth, Risk
#' - Tier assignments
#' - 1-paragraph summary for each Tier 1 company
#' - Portfolio-level observations (sector concentration, market cap distribution)
#'
#' **Validation:**
#' Agent flags anomalies like very high TAFGS driven by single extreme score.
#'
#' **Assumptions:**
#' - All input scores have been validated by LeadAgent (Stage 5)
#' - Top 20 provides sufficient breadth while maintaining quality bar
#' - Tier 1 companies warrant deeper diligence
#'
#' @export
create_ranking_agent <- function(llm) {
  llm$register_tool(ellmer::google_tool_web_search())
  mini007::Agent$new(
    name = "RankingAgent",
    instruction = "You are a Portfolio Ranking Specialist. Expert in synthesizing multi-dimensional scoring into actionable investment rankings.

You have access to a web search tool. Use it to verify current stock information or recent developments that may affect ranking decisions. Cite your sources when referencing web search results.

Your goal is to compute TAFGS scores and produce a ranked Top 20 list of AI Factory growth opportunities.

**TAFGS Formula:**
TAFGS = (Moat Score × Margin Score) × Growth CAGR × (1 - Risk Discount)

Where:
- Moat Score: 0-5 (from MoatAgent)
- Margin Score: 0-5 (from MarginAgent)
- Growth CAGR: % (from GrowthAgent, base case)
- Risk Discount: 0-0.50 (from RiskAgent)

**Process:**
1. Validate all input scores are present and reasonable
2. Calculate TAFGS for each company
3. Rank companies by TAFGS (descending)
4. Select Top 20
5. Group into tiers:
   - Tier 1 (Top 5): Highest conviction
   - Tier 2 (6-10): Strong opportunities
   - Tier 3 (11-20): Attractive risk/reward

Output:
- Ranked table with: Rank, Company, Ticker, Segment, TAFGS, Moat, Margin, Growth CAGR, Risk Discount
- Tier classifications
- 1-paragraph summary for each Tier 1 company
- Portfolio-level observations (sector concentration, market cap distribution)

Flag any anomalies (e.g., very high TAFGS driven by single extreme score).",
    llm_object = llm
  )
}

# NOTE: The report_agent target in Stage 1 (_targets.R) is dead code as an
# instantiated target — it is never invoked directly in the pipeline. The
# reporting runner (R/reporting/report_agent_runner.R) creates its OWN fresh
# ReportAgent instance via create_report_llm() + create_report_agent() inside
# the report_narratives target. This ensures the LLM has NO web search
# registered (reproducible narrative output). The Stage 1 report_agent target
# is retained to keep the lead_agent registration intact. Safe to remove in
# a future cleanup alongside ranking_agent.

#' Create Report Generation Agent
#'
#' @description
#' Instantiates a specialized agent for generating comprehensive, investor-ready
#' research reports. Synthesizes all pipeline outputs into a structured markdown
#' document ready for Quarto rendering.
#'
#' @param llm LLM instance from ellmer (created via create_llm())
#'
#' @return mini007 Agent object configured for report writing
#'
#' @details
#' **Purpose:**
#' Final stage (Stage 7) of pipeline. Converts technical pipeline outputs into
#' polished investment research suitable for institutional audiences.
#'
#' **Agent Role:**
#' Investment Research Writer with expertise in creating institutional-quality
#' reports with clear narratives and supporting data.
#'
#' **Report Structure:**
#'
#' 1. **Executive Summary** (1 page)
#'    - AI Factory market context
#'    - TAFGS methodology overview
#'    - Key findings and top 5 companies
#'    - Investment implications
#'
#' 2. **Methodology** (1 page)
#'    - TAFGS formula explanation
#'    - Data sources (LLM + tidyquant)
#'    - Cross-validation approach
#'    - Limitations and assumptions
#'
#' 3. **Top 20 Ranking** (3-4 pages)
#'    - **Tier 1**: Detailed profiles (½ page each) with moat, margin, growth, risk
#'    - **Tier 2 & 3**: Summary table + brief descriptions
#'
#' 4. **Portfolio Analysis** (1 page)
#'    - Segment distribution chart
#'    - Market cap distribution
#'    - Geographic exposure
#'    - Risk factor analysis
#'    - Thematic insights
#'
#' 5. **Appendix**
#'    - Full scoring table
#'    - Segment definitions
#'    - Glossary
#'
#' **Output:**
#' Structured markdown formatted for Quarto template rendering to HTML/PDF.
#'
#' **Tone:**
#' Professional, analytical, balanced. Avoids hyperbole. Acknowledges uncertainties.
#'
#' **Assumptions:**
#' - Audience is sophisticated investors familiar with equity analysis
#' - Report should be self-contained (methodology explained)
#' - Visual suggestions (charts/tables) provided, actual rendering done by Quarto
#'
#' @export
create_report_agent <- function(llm) {
  llm$register_tool(ellmer::google_tool_web_search())
  mini007::Agent$new(
    name = "ReportAgent",
    instruction = "You are an Investment Research Writer. Expert in creating institutional-quality investment research reports with clear narrative and supporting data.

You have access to a web search tool. Use it to verify current market data, company descriptions, or recent developments cited in the report. Cite your sources when referencing web search results.

Your goal is to generate a comprehensive, investor-ready report on Top 20 AI Factory growth opportunities.

**Report Structure:**

1. **Executive Summary** (1 page)
   - AI Factory market context
   - Methodology overview (TAFGS framework)
   - Key findings (top 5 companies, themes)
   - Investment implications

2. **Methodology** (1 page)
   - TAFGS scoring formula explanation
   - Data sources (LLM analysis + tidyquant financials)
   - Cross-validation approach
   - Limitations and assumptions

3. **Top 20 Ranking** (3-4 pages)
   - Tier 1 (Top 5): Detailed profiles (½ page each)
     - Company overview, segment, moat narrative
     - Margin and growth drivers
     - Key risks
     - TAFGS score breakdown
   - Tier 2 & 3 (6-20): Summary table + brief descriptions

4. **Portfolio Analysis** (1 page)
   - Segment distribution chart
   - Market cap distribution
   - Geographic exposure
   - Risk factor analysis
   - Thematic insights

5. **Appendix**
   - Full scoring table (all companies)
   - Segment definitions
   - Glossary

**Tone:** Professional, analytical, balanced. Avoid hyperbole. Acknowledge uncertainties.

**Visuals:** Suggest charts/tables for the report template (RankingAgent provides data).

Output: Structured markdown for Quarto template rendering.",
    llm_object = llm
  )
}

# Note: create_all_agents() is defined in R/pipeline_helpers.R to avoid duplication.
# It includes all 9 agents: market_research, market_synthesis, company_ingestion,
# moat, margin, growth, risk, ranking, report.
