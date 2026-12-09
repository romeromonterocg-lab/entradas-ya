# Pipeline de seguridad de EntradasYa

Rama: `practica-docker-optimizada`. Se ejecuta en cada push (a `main` y a esta rama), en cada pull request y a mano desde **Actions → Pipeline de seguridad → Run workflow**.

## Etapas

```
1 CÓDIGO ──► 2 DOCKERFILE ──► 3 BUILD ──► 4 IMAGEN ──► 5 FIRMA
```

Son **6 escáneres, 2 por área** (código, Dockerfile e imagen), sin herramientas repetidas: no se cuenta dos veces la misma herramienta (por eso Trivy solo aparece en la imagen) ni dos que hagan lo mismo (Grype repetiría los CVE que ya revisa Trivy). Cada escáner está en **su propio workflow** (`.github/workflows/sec-*.yml`) y `pipeline-seguridad.yml` los encadena con `needs`. Si un escáner falla, las etapas siguientes no se ejecutan.

| Etapa | Qué revisa | Escáner (workflow) | Se detiene si… |
|---|---|---|---|
| 1 Código | Código inseguro (SAST) | Semgrep (`sec-semgrep`) | hay hallazgos `ERROR` |
| 1 Código | Secretos en el código e historial | Gitleaks (`sec-gitleaks`) | encuentra cualquier secreto |
| 2 Dockerfile | Malas prácticas | Hadolint (`sec-hadolint`) | hay `warning` o peor |
| 2 Dockerfile | Políticas de seguridad | Checkov (`sec-checkov`) | falla un check |
| 3 Build | — genera las 8 imágenes — | BuildKit (`build-imagenes`) | falla el build |
| 4 Imagen | CVEs en paquetes y dependencias | Trivy (`sec-trivy-imagen`) | `HIGH`/`CRITICAL` con parche disponible |
| 4 Imagen | CIS Docker Benchmark | Dockle (`sec-dockle`) | hay `WARN` o peor |
| 5 Firma | Publica en GHCR y firma | cosign (`firmar-imagenes`) | falla el push o la firma |
| 5 Firma | Verifica la firma | `cosign verify` (job `verificar`) | la imagen no está firmada por este workflow |

Los escáneres de las etapas 2 y 4 corren en una matriz con los 8 servicios (`auth`, `events`, `tickets`, `orders`, `checkin`, `payments`, `notifications`, `web`), así que cada servicio tiene su propio job y se ve cuál falló.

## ¿En qué etapa se generan las imágenes y los contenedores?

- **Imágenes: etapa 3 (Build).** Se construyen una sola vez con `Dockerfile.prod` y se guardan como artefacto `.tar`. Solo se llega ahí si el código y los Dockerfile ya pasaron los escaneos. Las etapas 4 y 5 usan ese mismo `.tar`, por eso lo que se escanea es lo que se firma.
- **Contenedores: no se crean en este pipeline.** Se levantan después, con `docker compose`, y solo con imágenes cuya firma se verificó (etapa 5). Ver `docs/compose-y-firmas.md` (compose, verificación de firmas y Falco).

## Imagen firmada

La etapa 5 publica `ghcr.io/<dueño>/entradasya-<servicio>:<sha del commit>` y la firma con cosign en modo *keyless* (la identidad es el workflow, no hay llaves que guardar). Para verificar a mano:

```bash
cosign verify ghcr.io/<dueño>/entradasya-auth:<sha> \
  --certificate-identity-regexp '^https://github\.com/<dueño>/entradas-ya/\.github/workflows/firmar-imagenes\.yml@.+$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

No corre en pull requests (ahí el token es de solo lectura).

## Secretos necesarios

Ninguno. `GITHUB_TOKEN` lo pone GitHub y los 6 escáneres corren sin cuenta externa.

## Decisiones que conviene conocer

- **CyberLens:** [cyberlens.com](https://cyberlens.com/) es una consultora de ciberseguridad; no publica CLI, GitHub Action ni API para correr en un pipeline. Por eso no hay un workflow de CyberLens. Si el docente se refería a otra herramienta, se agrega como otro `sec-*.yml` y una línea en `pipeline-seguridad.yml`.
- **Escáneres que se probaron y se quitaron:** OSV-Scanner (dependencias), Trivy config (Dockerfile), Grype (CVEs) y Tenable (nube, necesita un token de cuenta; sin él solo emitía un aviso y no escaneaba). Los dos primeros se solapaban con Trivy imagen, que ya revisa las dependencias dentro de la imagen. Siguen en el historial de git por si se quieren recuperar.
- **Healthcheck:** Checkov (`CKV_DOCKER_2`) y Dockle (`CIS-DI-0006`) piden `HEALTHCHECK` en el Dockerfile. Se ignoran porque las imágenes finales son distroless/scratch (sin shell ni curl); el healthcheck va en `docker-compose.yml`.
- **Dos falsos positivos de Dockle en imágenes base oficiales:** `DKL-DI-0005` (la capa de `python:3.12-slim` limpia apt con `apt-get dist-clean`, que Dockle no reconoce; nuestras capas sí usan `rm -rf /var/lib/apt/lists`) y la variable `KEY_SHA512` de nginx (huella pública de la llave de firma de sus paquetes, no una clave). Se ignoran en `sec-dockle.yml` con su explicación.
- **Excepciones de Trivy con vencimiento (carpeta `.trivy/`):** hay dos listas, una por tipo de imagen, y cada línea vence. Los archivos no se llaman `.trivyignore` porque Trivy leería ese nombre solo y valdría para los 8 servicios. (1) `distroless.ignore`: `auth` y `notifications` usan `distroless/nodejs22-debian12`, que no tiene apt, y su `libssl3` trae 7 CVE que Debian ya corrigió pero la imagen base todavía no. Node usa su propio OpenSSL embebido, así que no cargan ese `libssl3`; el archivo trae el comando para comprobarlo. Solo se aplica a esos dos servicios y vence el 2027-01-31. (2) `nginx.ignore`: Trivy ya marca la 1.30.7 de nginx como versión corregida (6 CVE, base de datos del 2026-12-09) y la imagen `nginx-unprivileged` aún trae la 1.30.6-r1, así que no hay imagen corregida a la que subir. `nginx.prod.conf` solo usa HTTP simple en el puerto 8080 (sin TLS, HTTP/2, HTTP/3, módulo de correo ni `resolver`, que es donde están esos fallos). Solo aplica a `web` y vence el 2026-12-22: al vencer hay que re-ejecutar el pipeline y borrar el archivo si la imagen ya trae nginx 1.30.7 o más.
- **Build sin caché:** `build-imagenes.yml` usa `pull: true` y `no-cache: true`. Con caché de capas, un `apt-get upgrade` o `apk upgrade` guardado dejaría pasar CVE nuevos.

## Hallazgos de la primera ejecución de la etapa 4

| Servicio | Hallazgo | Solución |
|---|---|---|
| `events`, `tickets` | Starlette 0.41.3 (3 CVE HIGH), `openssl`/`libssl3t64` y `libzstd1` de Debian | FastAPI 0.135.4 + Starlette 1.10.0; `apt-get upgrade` en la imagen final |
| `web` | 31 CVE (openssl, zlib, musl, busybox, pcre2) por nginx 1.27 sobre Alpine 3.21.3. Tras actualizar quedaron 6 CVE del propio nginx 1.30.6 sin parche publicado en la imagen | nginx `stable-alpine-slim` + `apk upgrade`; los 6 con excepción corta (`.trivy/nginx.ignore`) |
| `auth`, `notifications` | 7 CVE de `libssl3` en distroless Debian 12 | Excepción con vencimiento (`.trivy/distroless.ignore`) |
| `events`, `tickets`, `web` | Dockle: 2 falsos positivos de imágenes base | `-i DKL-DI-0005` y `-ak KEY_SHA512` |
- **CVEs sin parche:** Trivy bloquea solo vulnerabilidades `HIGH`+ que ya tienen versión corregida (`ignore-unfixed`). Quitar esa opción lo hace más estricto.
- **Gitleaks:** `.gitleaks.toml` usa las reglas por defecto y solo permite los dos valores de prueba de `comandos*.ps1`.
- **`web/Dockerfile.prod`:** se agregó `USER 101`. La imagen `nginx-unprivileged` ya corría sin root; la línea hace que Hadolint y Checkov lo detecten.

## Cómo demostrar que el pipeline se detiene

1. En una rama de prueba, agregar a cualquier archivo (por ejemplo `auth/src/config.js`) una línea con una llave falsa con formato de AWS: `const awsKey = "AKIA<16 caracteres al azar entre A-Z y 2-7>";` y hacer push. (No usar `AKIAIOSFODNN7EXAMPLE`: Gitleaks ignora las llaves que terminan en `EXAMPLE`.)
2. La etapa 1 (Gitleaks) falla en rojo y las etapas 2 a 5 aparecen como *skipped*.
3. Revertir el commit y el pipeline vuelve a avanzar.

Para probar la etapa 2, quitar `USER` de un `Dockerfile.prod`: Checkov falla.
