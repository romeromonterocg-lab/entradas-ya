# ---------- Etapa 1: compilar (imagen grande con el compilador de Go) ----------
FROM golang:1.27 AS build
WORKDIR /src

# go.mod/go.sum primero: las dependencias quedan en caché
COPY go.mod go.sum ./
RUN go mod download

COPY . .
# CGO desactivado = binario estático (el driver pgx es Go puro)
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o /out/checkin .

# ---------- Etapa 2: ejecutar (solo el binario, imagen mínima) ----------
FROM alpine:3.20
COPY --from=build /out/checkin /usr/local/bin/checkin

ENV PORT=3007
EXPOSE 3007

USER nobody
CMD ["checkin"]
