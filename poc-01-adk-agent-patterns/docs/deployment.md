# Deploying the agents on Google Cloud

The POC is built and tested locally with `adk web`. This page lists the ADK CLI paths for running an agent on Google Cloud. Flags change between ADK releases, so confirm them with `adk deploy cloud_run --help` and `adk deploy agent_engine --help` for the version in `requirements.txt` before running.

## Common setup

```bash
export PROJECT_ID=your-project-id
export REGION=us-central1

gcloud config set project $PROJECT_ID
gcloud services enable aiplatform.googleapis.com run.googleapis.com \
  cloudbuild.googleapis.com artifactregistry.googleapis.com
```

Use Vertex AI (`GOOGLE_GENAI_USE_VERTEXAI=TRUE`) in deployed environments, so the service authenticates with its service account instead of an API key.

## Option 1: Cloud Run

Good for the `adk web` packages (a, b1, b2, b3, c, d, e, f). Cloud Run scales to zero, so an idle deployment costs nothing.

```bash
cd poc-01-adk-agent-patterns/app
adk deploy cloud_run \
  --project $PROJECT_ID \
  --region $REGION \
  --service_name adk-patterns-b2 \
  --with_ui \
  ./b2_parallel_agent
```

`d_routing_agent` imports b2, b3 and c from the parent folder, so it must be deployed with those packages available (for example by restructuring them into one package) or it will fail at import time.

Clean up:

```bash
gcloud run services delete adk-patterns-b2 --region $REGION
```

## Option 2: Vertex AI Agent Engine

Agent Engine is the managed runtime for ADK agents, with managed Sessions and Memory Bank, which would replace the SQLite session store used in `f_agent_with_memory`.

```bash
gcloud storage buckets create gs://$PROJECT_ID-agent-staging --location=$REGION

cd poc-01-adk-agent-patterns/app
adk deploy agent_engine \
  --project $PROJECT_ID \
  --region $REGION \
  --staging_bucket gs://$PROJECT_ID-agent-staging \
  --display_name "adk-patterns-e" \
  ./e_agent_as_tool
```

Delete the reasoning engine from the Vertex AI console (Agent Engine page) or with the Vertex AI SDK when finished, and remove the staging bucket.

## MCP Toolbox pattern on Google Cloud

`g_agents_mcp` expects a Toolbox server on `127.0.0.1:7001`. In the cloud, run MCP Toolbox for Databases as its own Cloud Run service (the project publishes a container image), point its source at a managed database such as Cloud SQL instead of the local SQLite file, require authentication on the service, and change the URL in `trip_agent.py` to the Toolbox service URL.

## Security checklist

- No API keys in code or images; use Vertex AI with a dedicated service account that has only `roles/aiplatform.user`.
- Do not use `--allow-unauthenticated` on Cloud Run for anything beyond a short demo.
- Keep `.env` out of git (already in `.gitignore`).
