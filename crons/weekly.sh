#!/bin/bash

set -eE

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
CRON_NAME="weekly"
CRON_LOG_FILE="${CRON_LOG_FILE:-$SCRIPT_DIR/cron.log}"
CRON_ENV_FILE="${CRON_ENV_FILE:-$SCRIPT_DIR/cron.env}"

log() {
    local level="$1"
    shift
    printf '[%s] [%s] [%s.sh] [CRON] %s\n' \
        "$(date '+%Y-%m-%d %H:%M:%S')" "$level" "$CRON_NAME" "$*" >> "$CRON_LOG_FILE"
}

on_error() {
    local status=$? failed_command=$BASH_COMMAND
    log "ERROR" "Commande échouée (code $status) : $failed_command"
}

on_exit() {
    local status=$?
    if [ "$status" -eq 0 ]; then
        log "INFO" "Réussite"
    else
        log "ERROR" "Échec (code $status)"
    fi
}

trap on_error ERR
trap on_exit EXIT

# Chargement du .env
set -a
source "$CRON_ENV_FILE"
set +a

log "INFO" "Lancement"

# Vérification
if [ -z "$API_URL" ] || [ -z "$CRON_API_TOKEN" ] || [ -z "$TARGET_EMAIL" ]; then
    log "ERROR" "API_URL, CRON_API_TOKEN ou TARGET_EMAIL manquant"
    echo "Erreur : API_URL, CRON_API_TOKEN ou TARGET_EMAIL manquant" >&2
    exit 1
fi

# Appel API
curl --fail --silent --show-error \
    -X POST "${API_URL}/mails/send" \
    -H "Authorization: Bearer ${CRON_API_TOKEN}" \
    -H "Content-Type: application/json" \
    -H "Accept: application/json" \
    -d "{\"recipient\":\"${TARGET_EMAIL}\",\"subject\":\"Rapport hebdomadaire\",\"template_name\":\"recent_questions\",\"days\":7}"

echo ""
echo "Envoi des questions des 7 derniers jours terminé."