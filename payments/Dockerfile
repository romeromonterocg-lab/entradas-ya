# ---------- Etapa 1: compilar (imagen grande con el compilador de Go) ----------
FROM golang:1.25 AS build
WORKDIR /src

# go.mod/go.sum primero: las dependencias quedan en caché
COPY go.mod go.sum ./
RUN go mod download

COPY . .
# CGO desactivado = binario estático (el driver pgx es Go puro)
RUN CGO_ENABLED=0 go build -ldflags="-s -w" -o /out/payments .

# ---------- Etapa 2: ejecutar (solo el binario, imagen mínima) ----------
FROM alpine:3.20
COPY --from=build /out/payments /usr/local/bin/payments

ENV PORT=3003
EXPOSE 3003

USER nobody
CMD ["payments"]
