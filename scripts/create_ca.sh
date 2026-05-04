#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ROOT_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd)

CA_KEY=${CA_KEY:-"$ROOT_DIR/ca/rootCA.key"}
CA_CERT=${CA_CERT:-"$ROOT_DIR/ca/rootCA.crt"}
CA_DAYS=${CA_DAYS:-3650}
CA_CONFIG=${CA_CONFIG:-"$ROOT_DIR/config/root-ca.cnf"}

if [[ -e "$CA_KEY" || -e "$CA_CERT" ]]; then
  echo "[ERRO] CA ja existe. Remova os arquivos manualmente ou use um novo caminho via CA_KEY/CA_CERT." >&2
  exit 1
fi

mkdir -p -- "$(dirname -- "$CA_KEY")"

openssl genrsa -out "$CA_KEY" 4096
chmod 600 "$CA_KEY"

openssl req \
  -x509 \
  -new \
  -key "$CA_KEY" \
  -sha256 \
  -days "$CA_DAYS" \
  -out "$CA_CERT" \
  -config "$CA_CONFIG" \
  -extensions v3_ca

chmod 644 "$CA_CERT"

echo "[OK] CA criada em $CA_CERT"
