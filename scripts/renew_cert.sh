#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ROOT_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd)

CA_KEY=${CA_KEY:-"$ROOT_DIR/ca/rootCA.key"}
CA_CERT=${CA_CERT:-"$ROOT_DIR/ca/rootCA.crt"}
CA_SERIAL=${CA_SERIAL:-"$ROOT_DIR/ca/rootCA.srl"}
SERVER_KEY=${SERVER_KEY:-"$ROOT_DIR/certs/server.key"}
SERVER_CSR=${SERVER_CSR:-"$ROOT_DIR/certs/server.csr"}
SERVER_CERT=${SERVER_CERT:-"$ROOT_DIR/certs/server.crt"}
SERVER_CONFIG=${SERVER_CONFIG:-"$ROOT_DIR/config/server.cnf"}
SERVER_DAYS=${SERVER_DAYS:-365}
BACKUP_DIR=${BACKUP_DIR:-"$ROOT_DIR/certs/backups"}
LOG_FILE=${LOG_FILE:-"$ROOT_DIR/logs/cert-renewal.log"}
RELOAD_CMD=${RELOAD_CMD:-}

json_escape() {
  local value=${1:-}
  value=${value//\\/\\\\}
  value=${value//\"/\\\"}
  value=${value//$'\n'/ }
  printf '%s' "$value"
}

if [[ ! -f "$CA_KEY" || ! -f "$CA_CERT" ]]; then
  echo "[ERRO] CA nao encontrada. Execute scripts/create_ca.sh primeiro." >&2
  exit 1
fi

if [[ ! -f "$SERVER_KEY" ]]; then
  echo "[ERRO] Chave do servidor nao encontrada: $SERVER_KEY" >&2
  exit 1
fi

mkdir -p -- "$BACKUP_DIR" "$(dirname -- "$LOG_FILE")"

timestamp=$(date -u +%Y%m%dT%H%M%SZ)
tmp_cert="$SERVER_CERT.new"
backup_cert=""

if [[ -f "$SERVER_CERT" ]]; then
  backup_cert="$BACKUP_DIR/server-$timestamp.crt"
  cp -p -- "$SERVER_CERT" "$backup_cert"
  echo "[INFO] Backup criado em $backup_cert"
fi

openssl req \
  -new \
  -key "$SERVER_KEY" \
  -out "$SERVER_CSR" \
  -config "$SERVER_CONFIG"

openssl x509 \
  -req \
  -in "$SERVER_CSR" \
  -CA "$CA_CERT" \
  -CAkey "$CA_KEY" \
  -CAserial "$CA_SERIAL" \
  -CAcreateserial \
  -out "$tmp_cert" \
  -days "$SERVER_DAYS" \
  -sha256 \
  -extfile "$SERVER_CONFIG" \
  -extensions server_cert

openssl verify -CAfile "$CA_CERT" "$tmp_cert"

mv -- "$tmp_cert" "$SERVER_CERT"
chmod 644 "$SERVER_CERT"

reload_mode=simulado
reload_status=0
level=info
message="certificado renovado com sucesso"

if [[ -n "$RELOAD_CMD" ]]; then
  reload_mode=real
  set +e
  bash -c "$RELOAD_CMD"
  reload_status=$?
  set -e
  if (( reload_status != 0 )); then
    level=error
    message="certificado renovado, mas reload falhou"
  fi
else
  echo "[INFO] Reload de servico simulado. Defina RELOAD_CMD para executar um reload real."
fi

log_timestamp=$(date -u +%Y-%m-%dT%H:%M:%SZ)
safe_cert=$(json_escape "$SERVER_CERT")
safe_backup=$(json_escape "$backup_cert")
safe_reload=$(json_escape "$reload_mode")
safe_message=$(json_escape "$message")

printf '{"timestamp":"%s","level":"%s","event":"certificate_renewal","certificate":"%s","backup":"%s","reload_mode":"%s","reload_status":%d,"message":"%s"}\n' \
  "$log_timestamp" "$level" "$safe_cert" "$safe_backup" "$safe_reload" "$reload_status" "$safe_message" >> "$LOG_FILE"

if (( reload_status != 0 )); then
  echo "[ERRO] Certificado renovado, mas reload falhou: $RELOAD_CMD" >&2
  exit "$reload_status"
fi

echo "[OK] Certificado renovado com sucesso: $SERVER_CERT"
