#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ROOT_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd)

SERVER_CERT=${SERVER_CERT:-"$ROOT_DIR/certs/server.crt"}
THRESHOLD_DAYS=${THRESHOLD_DAYS:-30}
LOG_FILE=${LOG_FILE:-"$ROOT_DIR/logs/cert-renewal.log"}

json_escape() {
  local value=${1:-}
  value=${value//\\/\\\\}
  value=${value//\"/\\\"}
  value=${value//$'\n'/ }
  printf '%s' "$value"
}

mkdir -p -- "$(dirname -- "$LOG_FILE")"

if [[ ! -f "$SERVER_CERT" ]]; then
  echo "[ERRO] Certificado nao encontrado: $SERVER_CERT" >&2
  exit 1
fi

end_date=$(openssl x509 -in "$SERVER_CERT" -noout -enddate | cut -d= -f2-)
end_seconds=$(date -d "$end_date" +%s)
now_seconds=$(date +%s)
seconds_remaining=$(( end_seconds - now_seconds ))
days_remaining=$(( seconds_remaining / 86400 ))
threshold_seconds=$(( THRESHOLD_DAYS * 86400 ))

if (( seconds_remaining < threshold_seconds )); then
  echo "[INFO] Renovacao necessaria: $SERVER_CERT expira em $days_remaining dias"
  exec "$SCRIPT_DIR/renew_cert.sh"
fi

timestamp=$(date -u +%Y-%m-%dT%H:%M:%SZ)
safe_cert=$(json_escape "$SERVER_CERT")
safe_end_date=$(json_escape "$end_date")

printf '{"timestamp":"%s","level":"info","event":"certificate_renewal_skipped","certificate":"%s","days_remaining":%d,"not_after":"%s","threshold_days":%d,"message":"renovacao ainda nao necessaria"}\n' \
  "$timestamp" "$safe_cert" "$days_remaining" "$safe_end_date" "$THRESHOLD_DAYS" >> "$LOG_FILE"

echo "[OK] Renovacao ignorada: certificado expira em $days_remaining dias"
