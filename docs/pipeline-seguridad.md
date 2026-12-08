# Pipeline de seguridad de EntradasYa

Rama: `practica-docker-optimizada`. Se ejecuta en cada push (a `main` y a esta rama), en cada pull request y a mano desde **Actions → Pipeline de seguridad → Run workflow**.

## Etapas

```
1 CÓDIGO ──► 2 DOCKERFILE ──► 3 BUILD ──► 4 IMAGEN ──► 5 FIRMA
```

Cada escáner está en **su propio workflow** (`.github/workflows/sec-*.yml`) y `pipeline-seguridad.yml` los encadena con `needs`. Si un escáner falla, las etapas siguientes no se ejecutan.

| Etapa | Qué revisa | Escáner (workflow) | Se detiene si… |
|---|---|---|---|
| 1 Código | Secretos en el código e historial | Gitleaks (`sec-gitleaks`) | encuentra cualquier secreto |
| 1 Código | Código inseguro (SAST) | Semgrep (`sec-semgrep`) | hay hallazgos `ERROR` |
| 1 Código | Dependencias vulnerables | **OSV-Scanner** · extra (`sec-osv`) | hay una vulnerabilidad conocida |
| 2 Dockerfile | Malas prácticas | Hadolint (`sec-hadolint`) | hay `warning` o peor |
| 2 Dockerfile | Errores de configuración | Trivy config (`sec-trivy-config`) | hay `HIGH`/`CRITICAL` |
| 2 Dockerfile | Políticas de seguridad | **Checkov** · extra (`sec-checkov`) | falla un check |
| 3 Build | — genera las 8 imágenes — | BuildKit (`build-imagenes`) | falla el build |
| 4 Imagen | CVEs en paquetes | Trivy (`sec-trivy-imagen`) | `HIGH`/`CRITICAL` con parche disponible |
| 4 Imagen | CVEs, otra base de datos | Grype (`sec-grype`) | `high` o más, con parche |
| 4 Imagen | CIS Docker Benchmark | Dockle (`sec-dockle`) | hay `WARN` o peor |
| 4 Imagen | Escaneo en la nube de Tenable | **Tenable** · extra (`sec-tenable`) | `high` o más (requiere token) |
| 5 Firma | Publica en GHCR y firma | cosign (`firmar-imagenes`) | falla el push o la firma |
| 5 Firma | Verifica la firma | `cosign verify` (job `verificar`) | la imagen no está firmada por este workflow |

Los escáneres de las etapas 2 y 4 corren en una matriz con los 8 servicios (`auth`, `events`, `tickets`, `orders`, `checkin`, `payments`, `notifications`, `web`), así que cada servicio tiene su propio job y se ve cuál falló.

## ¿En qué etapa se generan las imágenes y los contenedores?

- **Imágenes: etapa 3 (Build).** Se construyen una sola vez con `Dockerfile.prod` y se guardan como artefacto `.tar`. Solo se llega ahí si el código y los Dockerfile ya pasaron los escaneos. Las etapas 4 y 5 usan ese mismo `.tar`, por eso lo que se escanea es lo que se firma.
- **Contenedores: no se crean en este pipeline.** Se levantan después, con `docker compose`, y solo con imágenes cuya firma se verificó (etapa 5). Ese paso va en la tarea de compose + Falco.

## Imagen firmada

La etapa 5 publica `ghcr.io/<dueño>/entradasya-<servicio>:<sha del commit>` y la firma con cosign en modo *keyless* (la identidad es el workflow, no hay llaves que guardar). Para verificar a mano:

```bash
cosign verify ghcr.io/<dueño>/entradasya-auth:<sha> \
  --certificate-identity-regexp '^https://github\.com/<dueño>/entradas-ya/\.github/workflows/firmar-imagenes\.yml@.+$' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

No corre en pull requests (ahí el token es de solo lectura).

## Secretos necesarios

| Secreto | Para qué | Si falta |
|---|---|---|
| `TENABLE_API_TOKEN` | Escaneo con Tenable (se genera en la consola de Tenable: Settings → Integrations → GitHub Actions) | el job avisa con un warning y **no escanea**. Con `exigir-token: true` en `sec-tenable.yml`, falla |

El resto no necesita secretos (`GITHUB_TOKEN` lo pone GitHub).

## Decisiones que conviene conocer

- **CyberLens:** [cyberlens.com](https://cyberlens.com/) es una consultora de ciberseguridad; no publica CLI, GitHub Action ni API para correr en un pipeline. Por eso no hay un workflow de CyberLens. Los tres escáneres extra son Tenable, OSV-Scanner y Checkov. Si el docente se refería a otra herramienta, se agrega como otro `sec-*.yml` y una línea en `pipeline-seguridad.yml`.
- **Healthcheck:** Checkov (`CKV_DOCKER_2`) y Dockle (`CIS-DI-0006`) piden `HEALTHCHECK` en el Dockerfile. Se ignoran porque las imágenes finales son distroless/scratch (sin shell ni curl); el healthcheck va en `docker-compose.yml`.
- **CVEs sin parche:** Trivy y Grype bloquean solo vulnerabilidades `HIGH`+ que ya tienen versión corregida (`ignore-unfixed` / `only-fixed`). Quitar esas dos opciones lo hace más estricto.
- **Gitleaks:** `.gitleaks.toml` usa las reglas por defecto y solo permite los dos valores de prueba de `comandos*.ps1`.
- **`web/Dockerfile.prod`:** se agregó `USER 101`. La imagen `nginx-unprivileged` ya corría sin root; la línea hace que Trivy y Checkov lo detecten.

## Cómo demostrar que el pipeline se detiene

1. En una rama de prueba, agregar a cualquier archivo (por ejemplo `auth/src/config.js`) una línea con una llave falsa con formato de AWS: `const awsKey = "AKIA<16 caracteres al azar entre A-Z y 2-7>";` y hacer push. (No usar `AKIAIOSFODNN7EXAMPLE`: Gitleaks ignora las llaves que terminan en `EXAMPLE`.)
2. La etapa 1 (Gitleaks) falla en rojo y las etapas 2 a 5 aparecen como *skipped*.
3. Revertir el commit y el pipeline vuelve a avanzar.

Para probar la etapa 2, quitar `USER` de un `Dockerfile.prod`: Trivy config y Checkov fallan.
