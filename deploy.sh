#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

bash "$SCRIPT_DIR/login.sh"
docker compose run --pull always --rm --no-deps api \
  alembic -c /app/db/alembic.ini upgrade head
docker compose up -d
docker compose ps
