#!/usr/bin/env bash
# =====================================================================
#  EntradasYa - VERIFICAR LAS FIRMAS antes de levantar los contenedores
#  (versión Linux de verificar-firmas.ps1; hace exactamente lo mismo)
#
#  Uso:   ./verificar-firmas.sh               (usa el commit actual, HEAD)
#         ./verificar-firmas.sh <commit>      (otro commit ya publicado)
#  Luego: docker compose --env-file .env.firmado up -d
# =====================================================================
set -u
SHA="${1:-$(git rev-parse HEAD)}"
DUENO="${DUENO:-romeromonterocg-lab}"
REPO="${REPO:-romeromonterocg-lab/entradas-ya}"
SERVICIOS="auth events tickets orders checkin payments notifications web"
EMISOR="https://token.actions.githubusercontent.com"
IDENTIDAD="^https://github\.com/${REPO}/\.github/workflows/firmar-imagenes\.yml@.+$"

command -v docker >/dev/null || { echo "Falta Docker." >&2; exit 1; }
command -v cosign >/dev/null || {
  echo "Falta cosign. Instalalo desde https://github.com/sigstore/cosign/releases" >&2
  echo "  (Ubuntu: baja el .deb de la ultima version y 'sudo dpkg -i cosign_*.deb')" >&2
  exit 1
}

echo "Commit: ${SHA}"
rm -f .env.firmado          # nunca queda un archivo viejo
LINEAS=""; FALLOS=""

for s in ${SERVICIOS}; do
  etiqueta="ghcr.io/${DUENO}/entradasya-${s}:${SHA}"
  digest="$(docker buildx imagetools inspect "${etiqueta}" --format '{{.Manifest.Digest}}' 2>/dev/null)"
  if [ -z "${digest}" ]; then
    printf '[FALLA] %-14s no se encontro %s\n' "${s}" "${etiqueta}"; FALLOS="${FALLOS} ${s}"; continue
  fi
  ref="ghcr.io/${DUENO}/entradasya-${s}@${digest}"
  if cosign verify "${ref}" --certificate-identity-regexp "${IDENTIDAD}" \
       --certificate-oidc-issuer "${EMISOR}" >/dev/null 2>&1; then
    printf '[OK]    %-14s firma valida  %s\n' "${s}" "${digest}"
    LINEAS="${LINEAS}IMG_$(echo "${s}" | tr '[:lower:]' '[:upper:]')=${ref}"$'\n'
  else
    printf '[FALLA] %-14s la firma NO es valida: %s\n' "${s}" "${ref}"; FALLOS="${FALLOS} ${s}"
  fi
done

if [ -n "${FALLOS}" ]; then
  echo; echo "NO se levanta nada. Fallaron:${FALLOS}"
  echo "Si dice 'no se encontro': revisa que el pipeline de ese commit termino en verde y que hiciste"
  echo "  docker login ghcr.io -u <tu_usuario_github>   (contrasena: un token con permiso read:packages)"
  exit 1
fi

printf '%s' "${LINEAS}" > .env.firmado
echo; echo "Las 8 imagenes estan firmadas por el pipeline. Ahora levanta todo con:"
echo "  docker compose --env-file .env.firmado up -d"
