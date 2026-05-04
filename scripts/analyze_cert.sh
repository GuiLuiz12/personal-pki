#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
ROOT_DIR=$(cd -- "$SCRIPT_DIR/.." && pwd)

CERT=${1:-"$ROOT_DIR/certs/server.crt"}

if [[ ! -f "$CERT" ]]; then
  echo "[ERRO] Certificado nao encontrado: $CERT" >&2
  exit 1
fi

end_date=$(openssl x509 -in "$CERT" -noout -enddate | cut -d= -f2-)
end_seconds=$(date -d "$end_date" +%s)
now_seconds=$(date +%s)
days_remaining=$(( (end_seconds - now_seconds) / 86400 ))

echo "Arquivo: $CERT"
echo
echo "== Identidade =="
openssl x509 -in "$CERT" -noout -issuer -subject -serial
echo
echo "== Validade =="
openssl x509 -in "$CERT" -noout -startdate -enddate
echo "daysRemaining=$days_remaining"
echo
echo "== Algoritmo =="
openssl x509 -in "$CERT" -noout -text | awk '/Signature Algorithm:/{sub(/^[[:space:]]*/, ""); print; exit}'
openssl x509 -in "$CERT" -noout -fingerprint -sha256
echo
echo "== Extensoes relevantes =="
openssl x509 -in "$CERT" -noout -text | awk '
  /^[[:space:]]*X509v3/ {show=0}
  /X509v3 Basic Constraints/ {show=1; print; next}
  /X509v3 Key Usage/ {show=1; print; next}
  /X509v3 Extended Key Usage/ {show=1; print; next}
  /X509v3 Subject Alternative Name/ {show=1; print; next}
  show && /^[[:space:]]{16}/ {print; next}
  show {show=0}
'
