# mini007 - Multi-Agent Orchestration Framework for R

## Overview
Lightweight framework for orchestrating multi-agent LLM systems. Uses R6 classes and builds on ellmer for LLM access. Two core classes: `Agent` and `LeadAgent`.

## Agent Class (R6)

### Constructor
```r
Agent$new(name, instruction, llm_object)
```
- `name`: String identifier (e.g., "MarketMappingAgent")
- `instruction`: System prompt / agent role description
- `llm_object`: Must be an ellmer chat object (validates with `inherits()`)

### Public Fields
- `name`, `instruction`, `llm_object` - Core config
- `agent_id` - Auto-generated UUID
- `model_provider`, `model_name` - Extracted from llm_object
- `broadcast_history` - Message history
- `budget`, `budget_policy`, `budget_warned`, `cost` - Budget tracking
- `tools` - Named list of registered tools

### Key Methods
- `invoke(prompt)` - Send prompt, get text response. Calls `llm_object$chat(prompt)` internally. Tracks cost and updates message history.
- `register_tools(tools)` - Register ellmer `ToolDef` objects. Accepts list or single tool. **Only accepts `ellmer::ToolDef`, NOT `ToolBuiltIn`**. Calls `private$.update_llm_tools()` to sync with LLM.
- `list_tools()` - List registered tool names
- `remove_tools(names)` / `clear_tools()` - Remove tools
- `generate_and_register_tool(description)` - Auto-generate tool from natural language
- `export_messages_history()` - Exports conversation to JSON file, **returns file path** (not the conversation content)
- `load_messages_history(path)` - Load conversation from JSON
- `set_budget(amount)` / `set_budget_policy(policy)` - Budget management
- `keep_last_n_messages(n)` - Trim conversation history
- `add_message(role, content)` - Manually add to history
- `clear_and_summarise_messages()` - Compress history via summarization
- `update_instruction(new_instruction)` - Change system prompt
- `get_usage_stats()` - Get token/cost stats
- `reset_conversation_history()` - Clear all history
- `validate_response(response, schema)` - Validate against schema
- `clone_agent()` / `clone()` - Deep copy

### LeadAgent Class (extends Agent)
- Orchestrates multiple sub-agents
- `register_agents(agents)` - Register agents for delegation
- Can delegate tasks to sub-agents and aggregate results

## Important Gotchas

1. **`export_messages_history()` returns a file path**, not conversation content. To get the actual conversation, use `agent$llm_object` to access the underlying ellmer chat object and its turns.

2. **`register_tools()` only accepts `ToolDef`** objects. For provider built-in tools like `google_tool_web_search()` (which returns `ToolBuiltIn`), register them directly on the `llm_object` BEFORE passing it to `Agent$new()`.

3. **`invoke()` returns a string** (the text response from the LLM). It calls `llm_object$chat()` under the hood and also tracks cost via `llm_object$get_cost()`.

4. **Shared LLM mutation** - If the same `llm` object is passed to multiple agents, any tool registration or state changes on one agent's `llm_object` affect all agents sharing that object. Create separate LLM instances or clone if agents need different tool sets.

5. **Budget tracking** - `set_budget()` sets a dollar limit. `set_budget_policy("warn"|"stop")` controls behavior when exceeded.

## Package Info
- Version in project: 0.3.0
- Author: Mohamed El Fodil Ihaddaden
- CRAN: https://cran.r-project.org/package=mini007
- Depends on: ellmer (>= 0.4.0), R6, checkmate, cli, glue, uuid, DiagrammeR