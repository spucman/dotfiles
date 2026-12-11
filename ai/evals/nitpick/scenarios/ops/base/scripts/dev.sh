#!/usr/bin/env bash
set -euo pipefail

export APP_TOKEN=dev-token
export LOG_LEVEL=INFO
export PORT=8080

exec python -m flask --app service.app run --port "$PORT"
