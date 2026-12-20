#!/usr/bin/env bash
# Crea entradasya-secrets con valores aleatorios. No escribe nada en disco.
# Se ejecuta UNA vez, ANTES de arrancar Postgres. Requiere kubectl y openssl.
set -euo pipefail
if kubectl -n entradasya get secret entradasya-secrets >/dev/null 2>&1; then
  echo "El Secret ya existe: no se cambia (Postgres ya usa esas contraseñas)." >&2
  exit 1
fi
args=()
for k in JWT_SECRET INTERNAL_TOKEN POSTGRES_PASSWORD AUTH_DB_PASSWORD EVENTS_DB_PASSWORD \
         PAYMENTS_DB_PASSWORD TICKETS_DB_PASSWORD ORDERS_DB_PASSWORD CHECKIN_DB_PASSWORD; do
  args+=("--from-literal=$k=$(openssl rand -hex 24)")
done
kubectl -n entradasya create secret generic entradasya-secrets "${args[@]}"
