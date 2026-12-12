# POC 01: ADK agent patterns (Gemini + Google ADK)

One travel-planning domain, ten ways to structure it with the Google Agent Development Kit. Each folder under `app/` is a self-contained agent that shows one orchestration pattern, from a single LLM call to a router that delegates to whole workflows, plus session memory and database tools over MCP.

> Adapted from the Google Codelabs course "ADK Agentic Pattern with Memory & MCP" (Apache 2.0). See [NOTICE](../NOTICE).

## What you learn

| Folder | Pattern | Key ADK API | Run with |
|--------|---------|-------------|----------|
| `a_single_agent` | One agent, one built-in tool | `Agent(tools=[google_search])` | `adk web` |
| `b1_sequential_agent` | Fixed pipeline: find a place, then get directions | `SequentialAgent`, `output_key`, `{state}` templating | `adk web` |
| `b2_parallel_agent` | Fan-out three searches, then synthesize | `ParallelAgent` inside a `SequentialAgent` | `adk web` |
| `b3_loop_agent` | Plan, critique, refine until a constraint holds | `LoopAgent(max_iterations=3)`, `tool_context.actions.escalate` | `adk web` |
| `b4_manual_sequential_flow` | Router decides, Python code orchestrates | `Runner`, `InMemorySessionService`, regex hand-off | `python main.py` |
| `c_custom_agent` | Deterministic budget check between LLM steps | subclass `BaseAgent`, `_run_async_impl` | `adk web` |
| `d_routing_agent` | LLM router delegates to agents and workflows | `Agent(sub_agents=[...])` (LLM-driven transfer) | `adk web` |
| `e_agent_as_tool` | Orchestrator calls specialists as tools and self-corrects | `AgentTool(agent=...)` | `adk web` |
| `f_agent_with_memory` | Remember user preferences across runs | function tools on `tool_context.state`, `DatabaseSessionService` (SQLite) | `./run.sh` or `python main.py` |
| `g_agents_mcp` | Query a database through MCP tools | `toolbox_core.ToolboxSyncClient`, MCP Toolbox for Databases | `python main.py` |

The design choices behind each pattern (why `output_key`, why the loop needs an exit tool, why the budget check lives in Python) are in [docs/patterns.md](docs/patterns.md).

## Architecture

```
User ──► adk web / CLI runner
            │
            ▼
        root_agent ───────────────► Gemini (gemini-flash-lite-latest)
            │                          ▲
            ├── workflow agents ───────┤  (Sequential / Parallel / Loop / BaseAgent)
            │      └── sub-agents ─────┤──► google_search (grounding)
            ├── AgentTool(specialist) ─┘
            ├── function tools ──► session.state ──► SQLite (~/.adk/sessions/*.db)
            └── ToolboxSyncClient ──► MCP Toolbox :7001 ──► destinations.db (SQLite)
```

## Setup

### 1. Python environment

From the repository root:

```bash
./scripts/setup_venv.sh
source poc-01-adk-agent-patterns/app/.adk_env/bin/activate   # Windows: app\.adk_env\Scripts\activate
```

Or manually:

```bash
cd poc-01-adk-agent-patterns/app
python3 -m venv .adk_env && source .adk_env/bin/activate
pip install -r requirements.txt
cp ../.env.example .env        # then edit .env
```

### 2. Model access

Option A, Vertex AI (recommended on Google Cloud):

```bash
gcloud auth application-default login
gcloud config set project YOUR_PROJECT_ID
gcloud services enable aiplatform.googleapis.com
```

Set `GOOGLE_GENAI_USE_VERTEXAI=TRUE`, `GOOGLE_CLOUD_PROJECT` and `GOOGLE_CLOUD_LOCATION` in `app/.env`.

Option B, Gemini API key: set `GOOGLE_GENAI_USE_VERTEXAI=FALSE` and `GOOGLE_API_KEY` in `app/.env`.

### 3. Run the agents

```bash
cd poc-01-adk-agent-patterns/app

# ADK dev UI: lists every folder that has an __init__.py exporting root_agent
adk web

# Memory pattern with persistent sessions (SQLite under ~/.adk/sessions)
./run.sh                                   # adk web with --session_service_uri
cd f_agent_with_memory && python main.py   # CLI version

# Router + manual orchestration
cd b4_manual_sequential_flow && python main.py
```

### 4. MCP Toolbox pattern (`g_agents_mcp`)

```bash
cd poc-01-adk-agent-patterns/app
python setup_trip_database.py              # creates destinations.db with 11 sample places

# Download the MCP Toolbox for Databases binary for your OS from
# https://github.com/googleapis/genai-toolbox/releases into mcp_tool_box/, then:
cd mcp_tool_box
chmod +x toolbox
./toolbox --tools-file trip_tools.yaml --port 7001

# In a second terminal
cd poc-01-adk-agent-patterns/app/g_agents_mcp
python main.py
```

`trip_tools.yaml` defines three parameterised SQL tools (`find_destinations_by_type`, `find_top_rated_in_city`, `find_affordable_options`) grouped into the `trip-planner-tools` toolset. The agent loads the whole toolset at start-up, so the LLM only ever runs these fixed statements, never free-form SQL.

## Sample prompts

| Agent | Prompt |
|-------|--------|
| `a_single_agent` | Plan something fun in Pune for this Saturday, I like food and live music |
| `b1_sequential_agent` | Find the best sushi in Palo Alto and tell me how to get there from the Caltrain station |
| `b2_parallel_agent` | Find me a museum, a jazz concert and a ramen place in San Francisco |
| `b3_loop_agent` | Plan an activity and dinner in SF with less than 45 minutes of travel between them |
| `c_custom_agent` | Plan a day in Sunnyvale for under $60 |
| `d_routing_agent` | Plan a day in Sunnyvale for me for under $75 |
| `e_agent_as_tool` | I want an art museum and a cheap taco place close to each other |
| `f_agent_with_memory` | I'm vegetarian and I love modern art. Plan my Saturday. (then restart and ask again) |
| `g_agents_mcp` | What are the top-rated places in Rome? Anything free in Tokyo? |

## Deployment

Notes for running these agents on Cloud Run or Vertex AI Agent Engine are in [docs/deployment.md](docs/deployment.md).

## Known limitations

- `google_search` is a Gemini built-in tool. In ADK it cannot share an agent with other tools, which is why the specialists that search are separate agents (wrapped with `AgentTool` or used as sub-agents).
- `b4_manual_sequential_flow` extracts the restaurant name with a regex on `**bold**` text. Structured output (`output_schema`) would be more robust.
- `c_custom_agent` uses fixed fallbacks ($25 per activity if the price cannot be parsed, $35 per meal).
- The MCP Toolbox server runs locally on `127.0.0.1:7001` without authentication. Do not expose it publicly as is.
