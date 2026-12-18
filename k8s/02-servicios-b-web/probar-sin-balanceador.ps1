# Despliega la Parte 2 con web como ClusterIP (sin balanceador, sin costo extra)
# y la publica solo en este equipo: http://localhost:8080
# Requiere antes: Secret, ConfigMap, Postgres, Mailpit y los servicios de la Parte 1.
# -SoloGenerar muestra el YAML de web sin tocar el cluster.
param([switch]$SoloGenerar)
$ErrorActionPreference = 'Stop'
$web = (Get-Content "$PSScriptRoot\web.yaml" -Raw) -replace 'type: LoadBalancer', 'type: ClusterIP'
if ($SoloGenerar) { $web; return }

function Invoke-Kubectl {
    kubectl @args
    if ($LASTEXITCODE -ne 0) { throw "kubectl fallo: $args" }
}

foreach ($s in 'tickets', 'notifications', 'orders') {
    Invoke-Kubectl apply -f "$PSScriptRoot\$s.yaml"
}
$web | kubectl apply -f -
if ($LASTEXITCODE -ne 0) { throw 'no se pudo aplicar web' }

foreach ($s in 'tickets', 'notifications', 'orders', 'web') {
    Invoke-Kubectl -n entradasya rollout status "deployment/$s" --timeout=300s
}

# para que el enlace de los correos apunte a la direccion de prueba
'{"data":{"WEB_URL":"http://localhost:8080"}}' | Set-Content "$env:TEMP\web-url.json"
Invoke-Kubectl -n entradasya patch configmap entradasya-config --type merge --patch-file "$env:TEMP\web-url.json"
Invoke-Kubectl -n entradasya rollout restart deployment/notifications
Invoke-Kubectl -n entradasya rollout status deployment/notifications --timeout=180s

Write-Host "`nAbre http://localhost:8080  (Ctrl+C para cerrar el tunel)"
Write-Host "Prueba completa, en otra terminal: node k8s/02-servicios-b-web/prueba-e2e.mjs http://localhost:8080"
kubectl -n entradasya port-forward svc/web 8080:80
