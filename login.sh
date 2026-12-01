#!/usr/bin/env bash
set -euo pipefail

if [[ ! -f ".env" || ! -f ".registry.env" ]]; then
    printf 'Missing .env or .registry.env\n' >&2
    exit 1
fi

source ".registry.env"

REGISTRY_URL=$(grep '^REGISTRY_URL=' .env | cut -d '=' -f2-)

: "${REGISTRY_URL:?REGISTRY_URL is required in .env}"
: "${REGISTRY_USER:?REGISTRY_USER is required in .registry.env}"
: "${REGISTRY_PASSWORD:?REGISTRY_PASSWORD is required in .registry.env}"

printf '%s' "$REGISTRY_PASSWORD" |
    docker login --username "$REGISTRY_USER" --password-stdin "$REGISTRY_URL"