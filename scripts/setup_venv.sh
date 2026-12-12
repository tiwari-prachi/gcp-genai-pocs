#!/usr/bin/env bash
# Creates the Python virtualenv for POC 01 and writes app/.env for Vertex AI.
set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")/.." && pwd)/poc-01-adk-agent-patterns/app"
cd "$APP_DIR"

PYTHON="${PYTHON:-python3}"
if ! "$PYTHON" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 9) else 1)'; then
  echo "Python 3.9 or newer is required" >&2
  exit 1
fi

"$PYTHON" -m venv .adk_env
# shellcheck disable=SC1091
source .adk_env/bin/activate
pip install --upgrade pip
pip install -r requirements.txt

if [[ -f .env ]]; then
  echo ".env already exists in $APP_DIR, leaving it unchanged"
else
  read -r -p "Google Cloud project ID: " PROJECT_ID
  read -r -p "Region [us-central1]: " REGION
  REGION="${REGION:-us-central1}"
  cat > .env <<EOF
GOOGLE_GENAI_USE_VERTEXAI=TRUE
GOOGLE_CLOUD_PROJECT=${PROJECT_ID}
GOOGLE_CLOUD_LOCATION=${REGION}
EOF
  echo "Wrote $APP_DIR/.env"
fi

echo "Done. Next: source $APP_DIR/.adk_env/bin/activate && cd $APP_DIR && adk web"
