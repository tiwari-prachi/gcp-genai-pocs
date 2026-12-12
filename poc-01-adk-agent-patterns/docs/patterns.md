# ADK orchestration patterns: how and why

All agents use `gemini-flash-lite-latest` and the same travel-planning domain, so the only thing that changes between folders is how the work is orchestrated. This page explains each pattern, the ADK mechanism behind it, and when to choose it.

## Core building blocks

| Concept | What it is | Where it is used |
|---------|------------|------------------|
| `Agent` / `LlmAgent` | An LLM with an instruction, an optional set of tools and optional sub-agents | every folder |
| `root_agent` | The entry point ADK looks for in each package `__init__.py` | every `adk web` folder |
| Session state | A key/value dict attached to a session and shared by all agents in one invocation | b1, b2, b3, c, f |
| `output_key="x"` | Saves the agent's final text response into `state["x"]` | b1, b2, b3, c |
| `{x}` in an instruction | ADK fills it from `state["x"]` before calling the model | b1, b2, b3 |
| Workflow agents | `SequentialAgent`, `ParallelAgent`, `LoopAgent`: deterministic control flow, no LLM of their own | b1, b2, b3, d |
| `BaseAgent` | Write the control flow yourself in `_run_async_impl` | c |
| `AgentTool` | Wraps an agent so another agent can call it like a function | e, f |
| `ToolContext` | Gives a function tool access to `state` and `actions` (for example `escalate`) | b3, f |

## a. Single agent

```mermaid
flowchart LR
  U[User] --> A[planner_agent] --> S[(google_search)]
```

One `Agent` with a long, structured instruction (placeholders, constraints, fallback rule, output format) and the `google_search` tool for current events. Choose this when one prompt plus grounding is enough. Everything else in this POC exists because one prompt stops being enough.

## b1. Sequential agent

```mermaid
flowchart LR
  U[User] --> F[foodie_agent<br/>output_key=destination] --> T[transportation_agent<br/>reads destination]
```

`foodie_agent` is told to output only the restaurant name, and `output_key="destination"` stores it in state. `transportation_agent` has `{destination}` in its instruction, so ADK injects the value. The hand-off is data in state, not text parsing. Choose this for fixed, ordered steps.

## b2. Parallel agent

```mermaid
flowchart LR
  U[User] --> P{{ParallelAgent}}
  P --> M[museum_finder<br/>museum_result]
  P --> C[concert_finder<br/>concert_result]
  P --> R[restaurant_finder<br/>restaurant_result]
  M & C & R --> S[synthesis_agent]
```

Three independent searches run concurrently, each writing to its own `output_key`. Unique keys matter: parallel branches share one state, so two branches with the same key would overwrite each other. A `SequentialAgent` wraps the parallel step and a synthesis agent that reads all three keys. Choose this when sub-tasks do not depend on each other and latency matters.

## b3. Loop agent

```mermaid
flowchart LR
  U[User] --> PL[planner_agent<br/>current_plan]
  PL --> L{{LoopAgent max 3}}
  L --> CR[critic_agent<br/>criticism] --> RF[refiner_agent<br/>current_plan] --> EX[exit_agent]
  EX -- escalate --> Done[Final plan]
  EX -- no --> CR
```

The critic checks the travel-time constraint and either critiques or returns a fixed completion phrase. The refiner rewrites `current_plan` (same key, so each pass overwrites the last). The exit agent calls `exit_loop`, a function tool that sets `tool_context.actions.escalate = True`, which stops the `LoopAgent`. `max_iterations=3` is the safety net so a model that never agrees cannot loop forever. Choose this for generate-critique-refine with a measurable stop condition.

## b4. Manual orchestration

```mermaid
flowchart LR
  U[User] --> R[router_agent] -->|route name| Code[Python main.py]
  Code -->|single| W[worker agent]
  Code -->|combo| F[foodie_agent] -->|regex on **name**| T[transportation_agent]
```

The router only returns a route name; Python decides what runs next and passes data between agents by parsing text. It works, but it is fragile (regex on markdown) and every agent gets a new session. b1 and d show the ADK-native versions of the same idea. Useful as a baseline and for cases where you need full control in application code.

## c. Custom agent (`BaseAgent`)

```mermaid
flowchart TD
  B[BudgetParser<br/>total_budget] --> G0{budget > 0?}
  G0 -- no --> Fail[FailureAgent]
  G0 -- yes --> A[ActivityFinder] --> CE[CostEstimator]
  CE --> G1{running + cost <= budget?}
  G1 -- yes --> Add1[add activity]
  G1 --> RF[RestaurantFinder] --> G2{running + 35 <= budget?}
  G2 -- yes --> Add2[add restaurant]
  G2 --> S[SummaryAgent<br/>fixed template]
```

`BudgetAwarePlannerAgent` subclasses `BaseAgent` and implements `_run_async_impl`. LLM agents do the fuzzy parts (extract a number, find a place, look up a price); Python does the arithmetic and the accept/reject decision. This is the key lesson of the POC: do not ask an LLM to enforce a hard constraint like money. The summary uses a fixed template so the totals the user sees are the ones the code computed.

## d. Routing agent (LLM delegation)

```mermaid
flowchart LR
  U[User] --> R[router_agent]
  R --> BP[budget planner c]
  R --> IT[iterative planner b3]
  R --> PA[parallel planner b2]
  R --> DT[day_trip_workflow]
  R --> WG[weekend_guide_workflow]
  R --> FN[find_and_navigate b1]
```

The router has the other agents as `sub_agents`, so ADK lets the model transfer control to one of them. The instruction gives an explicit priority order (budget first, then iteration constraints, then multiple requests, then general) with examples, which is what makes the routing predictable. It reuses the agents from b2, b3 and c by importing them.

## e. Agent as a tool

```mermaid
flowchart LR
  U[User] --> TA[TripArchitectAgent]
  TA -- tool call --> LS[LocationScoutAgent]
  TA -- tool call --> LV[LogisticsValidatorAgent]
  LV -- travel time > 20 min --> TA
```

Difference from d: with `sub_agents`, control transfers to the sub-agent and the user talks to it; with `AgentTool`, the orchestrator stays in charge, calls the specialist, gets the result back and keeps reasoning. That is what allows self-correction here: if the restaurant is too far, the architect searches again for one near the activity. It is also how `google_search` agents can be combined with other tools.

## f. Agent with memory

```mermaid
flowchart LR
  U[User] --> MC[MemoryCoordinatorAgent]
  MC -->|1 first| RC[recall_user_preferences]
  MC -->|2| PT[PlannerToolAgent via AgentTool]
  MC -->|3 last| SV[save_user_preferences]
  RC & SV <--> ST[(session.state user_preferences)]
  ST <--> DB[(SQLite DatabaseSessionService)]
```

Two plain Python functions read and merge a `user_preferences` dict in `tool_context.state`. Persistence comes from the session service, not from the tools: `run.sh` starts `adk web --session_service_uri=sqlite:///...` and `main.py` uses `DatabaseSessionService` with a fixed session ID, so preferences survive a restart. On Google Cloud the same code can use Vertex AI Agent Engine Sessions or Memory Bank instead of SQLite.

## g. MCP Toolbox for Databases

```mermaid
flowchart LR
  U[User] --> TP[trip_planner_agent]
  TP --> TB[ToolboxSyncClient :7001]
  TB --> MT[MCP Toolbox<br/>trip_tools.yaml]
  MT --> DB[(destinations.db)]
```

The database tools are declared in YAML, not Python: a `sqlite` source, three `sqlite-sql` tools with typed parameters and fixed statements, and a toolset. The agent loads the toolset with `toolbox.load_toolset("trip-planner-tools")`. Because the SQL is fixed and parameterised, the model can only choose a tool and fill parameters, which removes SQL-injection and destructive-query risk. Switching to Cloud SQL, AlloyDB, BigQuery or Spanner is a change of `kind` in the YAML source, not of agent code.

## Choosing a pattern

| Need | Pattern |
|------|---------|
| One question, current info | a |
| Steps always in the same order | b1 |
| Independent lookups, low latency | b2 |
| Must satisfy a checkable constraint | b3 |
| Hard business rules (money, limits, approvals) | c |
| Many request types, one entry point | d |
| Orchestrator must keep control and self-correct | e |
| Personalisation across sessions | f |
| Safe access to a database | g |
