# EntradasYa en Kubernetes (AWS EKS)

| Carpeta | Parte | Contenido |
|---|---|---|
| `01-servicios-a` | 1 | auth, events, payments, checkin |
| `02-servicios-b-web` | 2 | tickets, orders, notifications, web y prueba final |
| `03-firmas` | 3 | digests y regla de verificación |
| `04-config-datos` | 4 | ConfigMap, Secret, Postgres, Mailpit |
| `06-cluster` | 6 | clúster, namespace, discos y accesos |
| `../.github/workflows/desplegar-k8s.yml` | 5 | pipeline |

## Orden de aplicación

    # 1. Clúster (parte 6; requiere aws y eksctl)
    eksctl create cluster -f k8s/06-cluster/cluster.yaml
    kubectl apply -f k8s/06-cluster/base.yaml
    bash k8s/06-cluster/dar-acceso.sh <ARN de cada integrante>
    bash k8s/06-cluster/crear-rol-pipeline.sh

    # 2. Secretos (parte 4), una sola vez y antes de Postgres
    bash k8s/04-config-datos/crear-secretos.sh

    # 3. Despliegue: lo hace el pipeline (Actions > Desplegar en Kubernetes)

Cada integrante se conecta con:

    aws eks update-kubeconfig --name entradasya --region us-east-1

Aplicar a mano (solo para pruebas o para grabar el video):

    kubectl apply -f k8s/04-config-datos/
    kubectl -n entradasya rollout status statefulset/postgres
    kubectl apply -f k8s/01-servicios-a/
    kubectl apply -f k8s/02-servicios-b-web/
    kubectl -n entradasya get all

`web` se reinicia hasta que existan los demás Services. Si se aplica a mano, hay que
poner el DNS en `WEB_URL` y reiniciar notifications:

    kubectl -n entradasya get service web
    kubectl -n entradasya patch configmap entradasya-config --type merge -p '{"data":{"WEB_URL":"http://<DNS>"}}'
    kubectl -n entradasya rollout restart deployment/notifications

## Probar sin balanceador (sin costo extra)

El balanceador se cobra aparte y hay que avisar al dueño de la cuenta antes de crearlo.
Para probar, `web` se despliega como ClusterIP y se abre con port-forward:

    pwsh k8s/02-servicios-b-web/probar-sin-balanceador.ps1

Ojo: `kubectl apply -f k8s/02-servicios-b-web/` y el pipeline sí crean el LoadBalancer.

## Prueba de punta a punta

    node k8s/02-servicios-b-web/prueba-e2e.mjs
    kubectl -n entradasya port-forward svc/mailpit 8025:8025   # ver el correo

## Problemas comunes

- Pod `Pending` con un PVC: falta el driver EBS o la StorageClass (`base.yaml`).
- `password authentication failed`: el Secret cambió después de crear Postgres.
  Borrar el StatefulSet y el PVC `datos-postgres-0` (se pierden los datos).
- Ver por qué falla un pod: `kubectl -n entradasya describe pod <pod>` y `kubectl -n entradasya logs <pod>`.

## Borrar todo

    kubectl delete namespace entradasya          # primero: elimina balanceador y discos
    eksctl delete cluster --name entradasya --region us-east-1

Revisar en la consola que no queden balanceadores, volúmenes EBS ni IP elásticas.
El rol `entradasya-pipeline` se borra aparte en IAM.
