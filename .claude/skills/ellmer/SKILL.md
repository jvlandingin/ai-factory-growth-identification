# ellmer - LLM Chat Interface for R

## Overview
ellmer provides a unified interface for interacting with LLM providers from R. This project uses `chat_google_gemini()` as the backend.

## Key Functions

### Chat Constructors
- `chat_google_gemini(system_prompt, model, params, ...)` - Google Gemini backend
- `chat_anthropic()`, `chat_openai()`, `chat_ollama()` - Other providers
- Params: `list(temperature = 0.2, max_tokens = 16384)`

### Chat Object Methods
- `chat$chat(prompt)` - Send a message, get text response
- `chat$register_tool(tool)` - Register a tool on the chat object (**mutates in place**)
- `chat$get_cost()` - Get cumulative cost
- `chat$get_turns()` - Get conversation turns

### Built-in Google Tools
- `google_tool_web_search()` - Returns `ToolBuiltIn` (NOT `ToolDef`). Enables Gemini to search the web and ground responses with citations. The model decides when to search.
- `google_tool_web_fetch()` - Fetches content from URLs.
- Usage: `chat$register_tool(google_tool_web_search())`
- These are **provider-specific** built-in tools, not regular `ToolDef` objects.

### Custom Tools
- `tool(fn, name, description, ...)` - Create a `ToolDef` from an R function
- `ToolDef` is an S7 class for user-defined tools
- `ToolBuiltIn` is a separate S7 class for provider built-in tools (does NOT inherit from `ToolDef`)

### Other Provider Tools
- `claude_tool_web_search()`, `claude_tool_web_fetch()` - For Anthropic
- `openai_tool_web_search()` - For OpenAI

### Structured Output
- `batch_chat_structured()`, `parallel_chat_structured()` - For structured responses
- Type system: `type_object()`, `type_string()`, `type_number()`, `type_array()`, `type_enum()`, `type_boolean()`, `type_integer()`

## Important Gotchas

1. **`register_tool()` mutates the chat object in place.** If a shared `llm` object is passed to multiple agents, registering a tool on it affects ALL agents using that object. Clone or create a separate LLM instance if only one agent needs a tool.

2. **`ToolBuiltIn` vs `ToolDef`** - Google's built-in tools (`google_tool_web_search()`) return `ToolBuiltIn`, not `ToolDef`. mini007's `register_tools()` checks for `ellmer::ToolDef` and will reject `ToolBuiltIn`. Register built-in tools directly on the `llm` chat object before passing to mini007.

3. **S7 class system** - ellmer uses S7, not R6 or S4. Use `is(obj, "ClassName")` or check `class(obj)` which returns `"ellmer::ClassName S7_object"`.

## Package Info
- Version in project: 0.4.0+
- CRAN: https://cran.r-project.org/package=ellmer
- Docs: https://ellmer.tidyverse.org/
