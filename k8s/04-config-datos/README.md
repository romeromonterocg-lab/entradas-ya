# Parte 4: configuración y datos

Lo que usan todos los servicios: claves, variables, base de datos y correo de pruebas.

| Archivo | Crea | ¿Va a Git? |
|---|---|---|
| `crear-secretos.sh` | Secret `entradasya-secrets` con 9 claves aleatorias | Sí (no contiene claves) |
| `secret.yaml.ejemplo` | Solo ejemplo con valores falsos, no se aplica | Sí |
| `configmap.yaml` | ConfigMap `entradasya-config` (variables no secretas) | Sí |
| `postgres.yaml` | Script de inicio, StatefulSet `postgres` con disco de 2Gi y su Service | Sí |
| `mailpit.yaml` | Deployment y Service `mailpit` (1025 SMTP, 8025 interfaz) | Sí |

Las imágenes de GHCR son públicas, así que no hace falta el Secret `ghcr-pull`.

## Orden de aplicación

    # 1. Una sola vez y ANTES de Postgres (requiere bash, kubectl y openssl)
    bash k8s/04-config-datos/crear-secretos.sh

    # 2. ConfigMap, Postgres y Mailpit
    kubectl apply -f k8s/04-config-datos/
    kubectl -n entradasya rollout status statefulset/postgres

## Comprobar (sin mostrar valores)

    kubectl -n entradasya get secret,configmap
    kubectl -n entradasya describe secret entradasya-secrets   # solo nombres y tamaños
    kubectl -n entradasya get statefulset,pod,pvc -l app=postgres
    kubectl -n entradasya exec postgres-0 -- psql -U postgres -c '\l'
    kubectl -n entradasya get deployment,pod -l app=mailpit
    kubectl -n entradasya port-forward svc/mailpit 8025:8025   # http://localhost:8025

## Decisiones

- **Secret fuera de Git.** Se crea directo en el clúster. `.gitignore` bloquea cualquier `secret.yaml` real.
- **Un Secret está codificado (base64), no cifrado.** Cualquiera con permiso de lectura en el namespace
  puede decodificarlo. Alternativas: cifrado de Secrets con AWS KMS en EKS, o AWS Secrets Manager
  con el CSI driver o External Secrets.
- **Postgres es StatefulSet**: nombre fijo (`postgres-0`) y su propio disco, que vuelve a montarse
  al reiniciar. Un Deployment trata los pods como intercambiables.
- **Sin contraseñas en el código**: el script de inicio crea los 6 usuarios y bases leyendo las
  contraseñas del Secret. Corre una sola vez, con el disco vacío.
- **Listo solo al terminar la inicialización**: `pg_isready -h 127.0.0.1` usa TCP, y Postgres solo
  escucha por TCP cuando ya terminó de crear las bases.
- **`PGDATA` en una subcarpeta**: el disco nuevo trae `lost+found`, que Postgres rechaza.

## Ojo

- Si el Secret se recrea después de que Postgres arrancó, las contraseñas ya no coinciden.
  Solución: borrar el StatefulSet y el PVC `datos-postgres-0` (se pierden los datos) y volver a aplicar.
- Hasta que Postgres esté listo, es normal que los pods de las partes 1 y 2 se reinicien.
