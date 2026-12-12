# gcp-genai-pocs

Hands-on generative AI proofs of concept on Google Cloud, built while learning Vertex AI, Gemini and the Agent Development Kit (ADK). Each POC is small and runs locally against Gemini (through Vertex AI or a Gemini API key). Each one has its own README with setup steps and an explanation of how it works.

## POCs in this repository

| # | POC | What it covers | Google Cloud / Google AI |
|---|-----|----------------|--------------------------|
| 01 | [ADK agent patterns](poc-01-adk-agent-patterns/) | Single agent with Google Search, Sequential / Parallel / Loop workflow agents, a custom `BaseAgent` with Python decision gates, LLM routing with sub-agents, agent-as-tool, session-state memory persisted to SQLite, and database tools served through MCP Toolbox | Gemini (`gemini-flash-lite-latest`) on Vertex AI or the Gemini API, Google ADK, Google Search grounding, MCP Toolbox for Databases |

More POCs will be added here as they are built.

## Architecture at a glance

```
                ┌─────────────────────────── poc-01-adk-agent-patterns ───────────────────────────┐
 adk web  ───►  │  root_agent ──► workflow agents (Sequential / Parallel / Loop / custom BaseAgent) │
 python main.py │       │                     │                                                    │
                │       │                     └──► sub-agents ──► google_search                    │
                │       ├──► AgentTool(specialist agent)                                           │
                │       ├──► function tools ──► session state (SQLite via DatabaseSessionService)  │
                │       └──► MCP Toolbox (port 7001) ──► SQLite destinations.db                    │
                └───────────────────────────────────────┬─────────────────────────────────────────┘
                                                        ▼
                                      Gemini on Vertex AI  /  Gemini API
```

## Repository layout

```
.
├── poc-01-adk-agent-patterns/
│   ├── app/                     # ADK agents (one folder per pattern), MCP Toolbox config, DB seed script
│   │   ├── a_single_agent/      # one LlmAgent + google_search
│   │   ├── b1_sequential_agent/ # SequentialAgent, state passed through output_key
│   │   ├── b2_parallel_agent/   # ParallelAgent fan-out + synthesis
│   │   ├── b3_loop_agent/       # LoopAgent critique/refine with escalate-to-exit tool
│   │   ├── b4_manual_sequential_flow/  # router + Python orchestration (no workflow agent)
│   │   ├── c_custom_agent/      # custom BaseAgent with a budget decision gate in code
│   │   ├── d_routing_agent/     # LLM router that delegates to sub-agents / workflows
│   │   ├── e_agent_as_tool/     # AgentTool: specialists called as tools
│   │   ├── f_agent_with_memory/ # tool-based memory in session state, SQLite persistence
│   │   ├── g_agents_mcp/        # agent using MCP Toolbox database tools
│   │   └── mcp_tool_box/        # trip_tools.yaml for MCP Toolbox for Databases
│   ├── docs/                    # pattern deep-dive, deployment notes
│   └── .env.example
├── scripts/setup_venv.sh        # creates the virtualenv and the .env file
└── .github/workflows/ci.yml     # syntax checks + secret scan on every push and PR
```

## Getting started

Prerequisites: Python 3.9 or newer, the Google Cloud CLI, and either a Google Cloud project with the Vertex AI API enabled or a Gemini API key.

```bash
git clone https://github.com/tiwari-prachi/gcp-genai-pocs.git
cd gcp-genai-pocs
./scripts/setup_venv.sh            # asks for your project ID and writes poc-01-adk-agent-patterns/app/.env
source poc-01-adk-agent-patterns/app/.adk_env/bin/activate
cd poc-01-adk-agent-patterns/app
adk web                            # opens the ADK dev UI on http://localhost:8000
```

Pick an agent from the dropdown in the ADK web UI. See [poc-01 README](poc-01-adk-agent-patterns/README.md) for the CLI runners and the MCP Toolbox setup.

## CI

| Workflow | Trigger | What it does |
|----------|---------|--------------|
| `ci` | every push and PR | `python -m compileall`, flake8 for syntax errors and undefined names, gitleaks secret scan |

Secrets never go into the repository: `.env` files are ignored by `.gitignore`, and gitleaks fails the build if a key slips through.

## Cost

Everything runs locally; the only paid calls are Gemini requests. `gemini-flash-lite-latest` is the lowest-cost Gemini tier, and a full run through all patterns is a few thousand tokens. Google Search grounding is billed separately on Vertex AI, so check the current Vertex AI pricing page before running large tests.

## Credits and license

POC 01 is adapted from the Google Codelabs course **"ADK Agentic Pattern with Memory & MCP"** ([codelab](https://codelabs.developers.google.com/adkcourse/instructions), source [cuppibla/adk_tutorial](https://github.com/cuppibla/adk_tutorial)). The agent code is Google sample code under the Apache License 2.0; the repository structure, documentation, setup script and CI are my additions. See [NOTICE](NOTICE) and [LICENSE](LICENSE).

## Disclaimer

These are learning POCs, not production systems. The destination data is sample data. Review IAM permissions and API key handling before using any of this in a real project.
