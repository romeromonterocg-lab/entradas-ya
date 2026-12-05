# =====================================================================
#  EntradasYa - versión OPTIMIZADA para PRODUCCIÓN  (imágenes :prod)
#  Ejecutar paso por paso en PowerShell, parado en la carpeta del repo
#  (la que tiene auth, events, tickets, orders, checkin, payments,
#  notifications y web). Las imágenes :v1 NO se tocan.
#
#  Antes de empezar: copiar a cada servicio su Dockerfile.prod y su
#  .dockerignore (y web\nginx.prod.conf) desde este paquete.
# =====================================================================

$servicios = "auth","events","tickets","orders","checkin","payments","notifications","web"

# ---------------------------------------------------------------------
# 1) CONSTRUIR las 8 imágenes de producción (etiqueta :prod)
#    -f indica qué Dockerfile usar; el último argumento es la carpeta
# ---------------------------------------------------------------------
foreach ($s in $servicios) {
  docker build -f ".\$s\Dockerfile.prod" -t "entradasya-${s}:prod" ".\$s"
}

# ---------------------------------------------------------------------
# 2) COMPARAR TAMAÑOS: v1 (antes) vs prod (después)
#    Para mostrar en la defensa. Cifra oficial: docker images
# ---------------------------------------------------------------------
function Tam($img) {
  $b = docker image inspect $img --format "{{.Size}}" 2>$null
  if ($b) { [math]::Round([double]$b / 1MB, 1) } else { $null }
}
$tabla = foreach ($s in $servicios) {
  $antes   = Tam "entradasya-${s}:v1"
  $despues = Tam "entradasya-${s}:prod"
  $pct = $null
  if ($antes -and $despues) { $pct = [math]::Round(100 * (1 - $despues / $antes), 0) }
  [pscustomobject]@{ Servicio = $s; "v1 (MB)" = $antes; "prod (MB)" = $despues; "Reduccion %" = $pct }
}
$tabla | Format-Table -AutoSize
docker images --filter "reference=entradasya-*"

# Qué pesa cada capa (para explicar de dónde sale el tamaño)
docker history entradasya-orders:prod
docker history entradasya-tickets:prod

# ---------------------------------------------------------------------
# 3) CORRER las versiones :prod con opciones de seguridad
#    Se reemplazan los contenedores de la app; postgres y mailpit siguen.
#    Los datos (volumen pgdata) se conservan: el usuario Admin sigue.
#
#    Opciones comunes ($SEG):
#      --init                      proceso init: cierra bien con docker stop
#      --read-only --tmpfs /tmp    sistema de archivos de solo lectura
#      --cap-drop ALL              sin capacidades especiales del kernel
#      --security-opt no-new-privileges   sin escalada de privilegios
#      --pids-limit 200 --cpus 1   límites de procesos y CPU
#    Aparte, --memory limita la RAM de cada servicio.
# ---------------------------------------------------------------------
$JWT   = "secreto_jwt_de_prueba_cambiar_123456"
$TOKEN = "clave_interna_de_prueba_123456"
$SEG   = @("--init","--read-only","--tmpfs","/tmp","--cap-drop","ALL",
           "--security-opt","no-new-privileges:true","--pids-limit","200","--cpus","1")

docker rm -f web checkin orders notifications tickets payments events auth

docker run -d --name auth --network entradasya -p 3001:3001 @SEG --memory 256m `
  -e DB_HOST=postgres -e DB_NAME=auth_db -e DB_USER=auth_user -e DB_PASSWORD=auth_pass_dev `
  -e JWT_SECRET=$JWT `
  entradasya-auth:prod

docker run -d --name events --network entradasya -p 3002:3002 @SEG --memory 256m `
  -e DB_HOST=postgres -e DB_NAME=events_db -e DB_USER=events_user -e DB_PASSWORD=events_pass_dev `
  -e JWT_SECRET=$JWT `
  entradasya-events:prod

docker run -d --name payments --network entradasya -p 3003:3003 @SEG --memory 128m `
  -e DB_HOST=postgres -e DB_NAME=payments_db -e DB_USER=payments_user -e DB_PASSWORD=payments_pass_dev `
  -e INTERNAL_TOKEN=$TOKEN `
  entradasya-payments:prod

# Volumen NUEVO para los PDF: el usuario de la imagen :prod es distinto al de :v1
docker run -d --name tickets --network entradasya -p 3004:3004 @SEG --memory 384m `
  -e DB_HOST=postgres -e DB_NAME=tickets_db -e DB_USER=tickets_user -e DB_PASSWORD=tickets_pass_dev `
  -e JWT_SECRET=$JWT -e INTERNAL_TOKEN=$TOKEN `
  -v tickets-pdf-prod:/app/storage `
  entradasya-tickets:prod

docker run -d --name notifications --network entradasya -p 3005:3005 @SEG --memory 256m `
  -e SMTP_HOST=mailpit -e SMTP_PORT=1025 `
  -e "MAIL_FROM=EntradasYa <no-reply@entradasya.local>" `
  -e WEB_URL=http://localhost:8080 `
  -e INTERNAL_TOKEN=$TOKEN `
  entradasya-notifications:prod

docker run -d --name orders --network entradasya -p 3006:3006 @SEG --memory 384m `
  -e DB_HOST=postgres -e DB_NAME=orders_db -e DB_USER=orders_user -e DB_PASSWORD=orders_pass_dev `
  -e JWT_SECRET=$JWT -e INTERNAL_TOKEN=$TOKEN `
  -e EVENTS_URL=http://events:3002 -e PAYMENTS_URL=http://payments:3003 `
  -e TICKETS_URL=http://tickets:3004 -e NOTIFICATIONS_URL=http://notifications:3005 `
  entradasya-orders:prod

docker run -d --name checkin --network entradasya -p 3007:3007 @SEG --memory 128m `
  -e DB_HOST=postgres -e DB_NAME=checkin_db -e DB_USER=checkin_user -e DB_PASSWORD=checkin_pass_dev `
  -e JWT_SECRET=$JWT -e INTERNAL_TOKEN=$TOKEN `
  -e TICKETS_URL=http://tickets:3004 `
  entradasya-checkin:prod

# La web va ÚLTIMA (Nginx resuelve los nombres al arrancar).
# Ahora el contenedor escucha en 8080 (Nginx sin root): -p 8080:8080
docker run -d --name web --network entradasya -p 8080:8080 @SEG --memory 128m entradasya-web:prod

# ---------------------------------------------------------------------
# 4) VERIFICAR que todo responde
# ---------------------------------------------------------------------
docker ps
foreach ($p in 3001..3007) { "$p -> " + (curl.exe -s http://localhost:$p/health) }
curl.exe -s http://localhost:8080/health.json
#   Web: http://localhost:8080    Correos: http://localhost:8025

# ---------------------------------------------------------------------
# 5) MEDIR EL ARRANQUE: segundos desde que se reinicia hasta que /health responde
# ---------------------------------------------------------------------
function Medir-Arranque($nombre, $url) {
  docker restart $nombre | Out-Null
  $sw = [Diagnostics.Stopwatch]::StartNew()
  while ($sw.Elapsed.TotalSeconds -lt 60) {
    $codigo = curl.exe -s -o NUL -w "%{http_code}" $url
    if ($codigo -eq "200") { break }
    Start-Sleep -Milliseconds 100
  }
  "{0,-14} {1,6:N2} s" -f $nombre, $sw.Elapsed.TotalSeconds
}
Medir-Arranque auth          http://localhost:3001/health
Medir-Arranque events        http://localhost:3002/health
Medir-Arranque payments      http://localhost:3003/health
Medir-Arranque tickets       http://localhost:3004/health
Medir-Arranque notifications http://localhost:3005/health
Medir-Arranque orders        http://localhost:3006/health
Medir-Arranque checkin       http://localhost:3007/health
Medir-Arranque web           http://localhost:8080/health.json

# ---------------------------------------------------------------------
# 6) COMPROBAR LA SEGURIDAD (para mostrar en la defensa)
# ---------------------------------------------------------------------
# Usuario con el que corre la imagen (no debe ser root ni estar vacío)
docker image inspect entradasya-auth:prod    --format "auth    usuario: {{.Config.User}}"
docker image inspect entradasya-orders:prod  --format "orders  usuario: {{.Config.User}}"
docker image inspect entradasya-payments:prod --format "payments usuario: {{.Config.User}}"

# Opciones aplicadas al contenedor
docker inspect auth --format "solo-lectura: {{.HostConfig.ReadonlyRootfs}} | capacidades quitadas: {{.HostConfig.CapDrop}} | seguridad: {{.HostConfig.SecurityOpt}} | RAM: {{.HostConfig.Memory}}"

# Escribir dentro del contenedor debe FALLAR (read-only file system)
docker exec auth /nodejs/bin/node -e "require('fs').writeFileSync('/app/prueba.txt','x')"

# Revisar los Dockerfile.prod con Hadolint
foreach ($s in $servicios) {
  "--- $s"
  Get-Content ".\$s\Dockerfile.prod" | docker run --rm -i hadolint/hadolint
}

# Vulnerabilidades: comparar antes (v1) y después (prod)
docker scout quickview entradasya-auth:v1
docker scout quickview entradasya-auth:prod
docker scout quickview entradasya-orders:v1
docker scout quickview entradasya-orders:prod

# Lista de componentes (SBOM) con Syft
docker run --rm -v /var/run/docker.sock:/var/run/docker.sock anchore/syft entradasya-auth:prod

# ---------------------------------------------------------------------
# 7) NOTAS
# ---------------------------------------------------------------------
# - Las imágenes distroless/chiseled/scratch NO tienen shell:
#   "docker exec -it auth sh" ya no funciona. Para crear un usuario:
#   docker exec -it auth /nodejs/bin/node src/crear-usuario.js "Admin" admin@test.com 123456 organizador
# - Volver a la versión v1: borrar los contenedores y repetir el bloque 4
#   de comandos.ps1 (usa las imágenes :v1, que siguen intactas).
# - Limpiar lo de prod:
#   docker rm -f web checkin orders notifications tickets payments events auth
#   docker rmi (cada entradasya-<servicio>:prod)    docker volume rm tickets-pdf-prod
