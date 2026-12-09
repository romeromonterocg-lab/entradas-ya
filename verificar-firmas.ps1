# =====================================================================
#  EntradasYa - VERIFICAR LAS FIRMAS antes de levantar los contenedores
#
#  Para cada uno de los 8 servicios:
#    1) busca en GHCR la imagen del commit (ghcr.io/<dueno>/entradasya-<svc>:<sha>)
#    2) obtiene su DIGEST (el hash exacto del contenido)
#    3) corre "cosign verify": la firma debe haberla hecho el workflow
#       firmar-imagenes.yml de ESTE repositorio (identidad keyless de GitHub)
#  Si las 8 son validas escribe .env.firmado con IMG_<SVC>=<imagen>@<digest>.
#  Si falla UNA, no escribe nada y compose no puede levantar.
#
#  Uso:   .\verificar-firmas.ps1                (usa el commit actual, HEAD)
#         .\verificar-firmas.ps1 -Sha <commit>  (otro commit ya publicado)
#  Luego: docker compose --env-file .env.firmado up -d
# =====================================================================
param(
  [string]$Sha   = (git rev-parse HEAD),
  [string]$Dueno = "romeromonterocg-lab",
  [string]$Repo  = "romeromonterocg-lab/entradas-ya"
)

$servicios = "auth","events","tickets","orders","checkin","payments","notifications","web"
$emisor    = "https://token.actions.githubusercontent.com"
$identidad = "^https://github\.com/$Repo/\.github/workflows/firmar-imagenes\.yml@.+$"

# --- herramientas necesarias ---
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { Write-Host "Falta Docker." -ForegroundColor Red; exit 1 }
if (-not (Get-Command cosign -ErrorAction SilentlyContinue)) {
  Write-Host "Falta cosign. Instalalo con:  winget install -e --id Sigstore.Cosign" -ForegroundColor Red
  Write-Host "(o baja cosign-windows-amd64.exe de https://github.com/sigstore/cosign/releases y ponlo en el PATH)"
  exit 1
}

Write-Host "Commit: $Sha"
Remove-Item .env.firmado -ErrorAction SilentlyContinue   # nunca queda un archivo viejo
$lineas = @()
$fallos = @()

foreach ($s in $servicios) {
  $etiqueta = "ghcr.io/$Dueno/entradasya-${s}:$Sha"
  $digest = (docker buildx imagetools inspect $etiqueta --format "{{.Manifest.Digest}}" 2>$null)
  if (-not $digest -or $LASTEXITCODE -ne 0) {
    Write-Host ("[FALLA] {0,-14} no se encontro {1}" -f $s, $etiqueta) -ForegroundColor Red
    $fallos += $s
    continue
  }
  $ref = "ghcr.io/$Dueno/entradasya-${s}@$digest"
  cosign verify $ref --certificate-identity-regexp $identidad --certificate-oidc-issuer $emisor 2>$null | Out-Null
  if ($LASTEXITCODE -ne 0) {
    Write-Host ("[FALLA] {0,-14} la firma NO es valida: {1}" -f $s, $ref) -ForegroundColor Red
    $fallos += $s
    continue
  }
  Write-Host ("[OK]    {0,-14} firma valida  {1}" -f $s, $digest) -ForegroundColor Green
  $lineas += "IMG_$($s.ToUpper())=$ref"
}

if ($fallos.Count -gt 0) {
  Write-Host ""
  Write-Host "NO se levanta nada. Fallaron: $($fallos -join ', ')" -ForegroundColor Red
  Write-Host "Si dice 'no se encontro': revisa que el pipeline de ese commit termino en verde y que hiciste"
  Write-Host "  docker login ghcr.io -u <tu_usuario_github>   (contrasena: un token con permiso read:packages)"
  exit 1
}

Set-Content -Path .env.firmado -Value $lineas -Encoding ascii
Write-Host ""
Write-Host "Las 8 imagenes estan firmadas por el pipeline. Ahora levanta todo con:" -ForegroundColor Green
Write-Host "  docker compose --env-file .env.firmado up -d"
