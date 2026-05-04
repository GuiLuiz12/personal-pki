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

if [[ ! -f "$CA_KEY" || ! -f "$CA_CERT" ]]; then
  echo "[ERRO] CA nao encontrada. Execute scripts/create_ca.sh primeiro." >&2
  exit 1
fi

mkdir -p -- "$(dirname -- "$SERVER_KEY")" "$BACKUP_DIR"

if [[ ! -f "$SERVER_KEY" ]]; then
  openssl genrsa -out "$SERVER_KEY" 2048
  chmod 600 "$SERVER_KEY"
else
  echo "[INFO] Reutilizando chave existente: $SERVER_KEY"
fi

if [[ -f "$SERVER_CERT" ]]; then
  timestamp=$(date -u +%Y%m%dT%H%M%SZ)
  cp -p -- "$SERVER_CERT" "$BACKUP_DIR/server-$timestamp.crt"
  echo "[INFO] Backup do certificado anterior criado em $BACKUP_DIR/server-$timestamp.crt"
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
  -out "$SERVER_CERT" \
  -days "$SERVER_DAYS" \
  -sha256 \
  -extfile "$SERVER_CONFIG" \
  -extensions server_cert

chmod 644 "$SERVER_CERT"

openssl verify -CAfile "$CA_CERT" "$SERVER_CERT"

echo "[OK] Certificado de servidor emitido em $SERVER_CERT"
