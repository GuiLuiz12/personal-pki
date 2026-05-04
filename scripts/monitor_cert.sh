#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ROOT_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd)

THRESHOLD_DAYS=${THRESHOLD_DAYS:-30}
LOG_FILE=${LOG_FILE:-"$ROOT_DIR/logs/cert-monitor.log"}

json_escape() {
  local value=${1:-}
  value=${value//\\/\\\\}
  value=${value//\"/\\\"}
  value=${value//$'\n'/ }
  printf '%s' "$value"
}

if [[ $# -gt 0 ]]; then
  certificates=("$@")
else
  shopt -s nullglob
  certificates=("$ROOT_DIR"/certs/*.crt "$ROOT_DIR"/ca/*.crt)
  shopt -u nullglob
fi

mkdir -p -- "$(dirname -- "$LOG_FILE")"

if [[ ${#certificates[@]} -eq 0 ]]; then
  timestamp=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  printf '{"timestamp":"%s","level":"error","event":"certificate_expiry_check","message":"nenhum certificado encontrado"}\n' "$timestamp" >> "$LOG_FILE"
  echo "[ERRO] Nenhum certificado encontrado." >&2
  exit 2
fi

status=0
now_seconds=$(date +%s)

for cert in "${certificates[@]}"; do
  if [[ ! -f "$cert" ]]; then
    echo "[WARN] Ignorando caminho inexistente: $cert" >&2
    status=1
    continue
  fi

  if ! end_date_raw=$(openssl x509 -in "$cert" -noout -enddate 2>/dev/null); then
    timestamp=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    safe_cert=$(json_escape "$cert")
    printf '{"timestamp":"%s","level":"error","event":"certificate_expiry_check","certificate":"%s","message":"arquivo nao e um certificado X.509 valido"}\n' "$timestamp" "$safe_cert" >> "$LOG_FILE"
    echo "[ERRO] Certificado invalido: $cert" >&2
    status=2
    continue
  fi

  end_date=${end_date_raw#notAfter=}
  end_seconds=$(date -d "$end_date" +%s)
  seconds_remaining=$(( end_seconds - now_seconds ))
  days_remaining=$(( seconds_remaining / 86400 ))
  subject=$(openssl x509 -in "$cert" -noout -subject | sed 's/^subject=//')
  issuer=$(openssl x509 -in "$cert" -noout -issuer | sed 's/^issuer=//')
  timestamp=$(date -u +%Y-%m-%dT%H:%M:%SZ)

  level=info
  message="certificado valido"
  if (( seconds_remaining < 0 )); then
    level=critical
    message="certificado expirado"
    status=1
  elif (( days_remaining < THRESHOLD_DAYS )); then
    level=warning
    message="certificado perto de expirar"
    status=1
  fi

  safe_cert=$(json_escape "$cert")
  safe_subject=$(json_escape "$subject")
  safe_issuer=$(json_escape "$issuer")
  safe_end_date=$(json_escape "$end_date")
  safe_message=$(json_escape "$message")

  printf '{"timestamp":"%s","level":"%s","event":"certificate_expiry_check","certificate":"%s","subject":"%s","issuer":"%s","days_remaining":%d,"not_after":"%s","threshold_days":%d,"message":"%s"}\n' \
    "$timestamp" "$level" "$safe_cert" "$safe_subject" "$safe_issuer" "$days_remaining" "$safe_end_date" "$THRESHOLD_DAYS" "$safe_message" >> "$LOG_FILE"

  if [[ "$level" == "info" ]]; then
    echo "[OK] $cert expira em $days_remaining dias"
  else
    echo "[ALERTA] $cert: $message em $days_remaining dias"
  fi
done

exit "$status"
