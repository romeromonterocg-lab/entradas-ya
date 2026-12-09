# Compose, imágenes firmadas y Falco

Los 8 servicios corren en un solo `docker compose`, con imágenes que el pipeline firmó, y Falco vigila los contenedores en ejecución.

| Archivo | Para qué |
|---|---|
| `compose.yaml` | los 8 servicios + Postgres + Mailpit |
| `verificar-firmas.ps1` / `.sh` | verifica las firmas y escribe `.env.firmado` |
| `compose.falco.yaml` + `falco/reglas-entradasya.yaml` | Falco y las reglas propias |
| `compose.debug.yaml` | solo en tu equipo: abre Mailpit (8025) y Postgres (5432) en `localhost` |

## 1. Levantar todo (con imágenes firmadas)

Requisitos: Docker, [cosign](https://github.com/sigstore/cosign/releases) (`winget install -e --id Sigstore.Cosign`) y que el pipeline del commit haya terminado en verde (publica las imágenes). Si los paquetes de GHCR son privados: `docker login ghcr.io -u <usuario>` con un token `read:packages`.

```powershell
.\verificar-firmas.ps1                                  # Linux: ./verificar-firmas.sh
docker compose --env-file .env.firmado up -d
docker compose ps                                       # los 10 en "healthy"
```

Web: <http://localhost:8080>. Es lo único que se publica.

**Por qué no se puede saltar la verificación:** `compose.yaml` pide `IMG_<SERVICIO>` con `${IMG_AUTH:?...}`. Esas variables solo las escribe el script, y solo si las 8 firmas son válidas. Además las imágenes se piden por **digest** (`@sha256:...`), así que lo que se verificó es exactamente lo que se ejecuta. Si falla una sola, no se escribe `.env.firmado` y compose se detiene.

Qué se verifica: que la firma la hizo el workflow `firmar-imagenes.yml` de este repositorio (identidad keyless de GitHub, igual que el job *Verificar firma* del pipeline). Una imagen firmada por otro repo, o sin firma, no pasa.

Postgres y Mailpit son imágenes públicas que no firmamos nosotros (se podrían fijar por digest).

### Probar que la puerta funciona

```powershell
.\verificar-firmas.ps1 -Sha 0000000000000000000000000000000000000000   # un commit que no existe
docker compose up -d      # error: "Falta la imagen verificada, ejecuta primero verificar-firmas"
```

## 2. Qué trae el compose

- **Healthchecks** como en el compose de clase (`interval 5s`, `timeout 3s`, `retries 5`) y `depends_on: condition: service_healthy`: Postgres → auth/events/payments/tickets → orders/checkin → web.
- **Una sola puerta:** solo `web` publica puerto (8080). La red `backend` es `internal`: sin salida a internet.
- **Mismas protecciones que `comandos-optimizado.ps1`:** `read_only`, `cap_drop: ALL`, `no-new-privileges`, `pids_limit`, `cpus` y memoria por servicio.
- **Healthcheck sin curl ni wget** (las imágenes no los tienen): auth y notifications usan el propio `node`; events y tickets, `python`; **payments y checkin** (scratch) y **orders** (chiseled) se consultan a sí mismos con `-health` / `--health`, un modo que se agregó a su código; web usa el `wget` de BusyBox.

## 3. Falco

```powershell
docker compose --env-file .env.firmado -f compose.yaml -f compose.falco.yaml up -d
docker compose logs -f falco
```

Falco observa los syscalls del kernel (driver *modern eBPF*, incluido en el binario). Necesita un kernel Linux con BTF (el de WSL2 de Docker Desktop sirve). Se usa la versión 0.45.2: con Falco 0.44.1 el driver falla en kernels recientes (WSL2 6.18, Ubuntu 6.8.0-151) con el error `signal_deliver ... invalid mem access 'scalar'`, porque el kernel cambió cómo expone `siginfo` (falcosecurity/libs#3118, corregido en #3119). Además de las reglas que trae, `falco/reglas-entradasya.yaml` avisa cuando dentro de un contenedor de la app alguien abre una shell, ejecuta curl/wget/nc o instala paquetes.

Para provocar alertas (en otra terminal):

```powershell
docker exec web sh -c "echo hola"                      # regla: shell en contenedor de la app
docker exec web wget -q -O /dev/null http://example.com  # regla: herramienta de red
docker exec events apt-get --version                   # regla: instalador de paquetes
docker exec -u root events cat /etc/shadow             # regla por defecto: lectura de archivo sensible
```

Cada una debe aparecer en `docker compose logs falco` con el nombre del contenedor.

## 4. Apagar

```powershell
docker compose --env-file .env.firmado -f compose.yaml -f compose.falco.yaml down      # conserva los datos
docker compose --env-file .env.firmado -f compose.yaml -f compose.falco.yaml down -v   # borra también los volúmenes
```
