
git submodule update --init --recursive

docker network create entradasya

docker run -d --name postgres --network entradasya `
  -e POSTGRES_PASSWORD=postgres `
  -v pgdata:/var/lib/postgresql/data `
  -p 5432:5432 postgres:16-alpine

docker run -d --name mailpit --network entradasya `
  -p 8025:8025 -p 1025:1025 axllent/mailpit

docker exec postgres pg_isready -U postgres

# Crear usuario + base de cada servicio con los init.sql que ya trae cada repo
foreach ($s in "auth","events","tickets","orders","checkin","payments") {
  Get-Content "$s\db\init.sql" | docker exec -i postgres psql -U postgres
}

# ---------------------------------------------------------------------
# 3) CONSTRUIR LAS 8 IMÁGENES (una por servicio)
# ---------------------------------------------------------------------
docker build -t entradasya-auth:v1          .\auth
docker build -t entradasya-events:v1        .\events
docker build -t entradasya-tickets:v1       .\tickets
docker build -t entradasya-orders:v1        .\orders
docker build -t entradasya-checkin:v1       .\checkin
docker build -t entradasya-payments:v1      .\payments
docker build -t entradasya-notifications:v1 .\notifications
docker build -t entradasya-web:v1           .\web

# Ver las 8 imágenes
docker images --filter "reference=entradasya-*"

# ---------------------------------------------------------------------
# 4) CORRER LOS 8 CONTENEDORES
#    Los secretos se pasan con -e (NO están en la imagen ni en el repo).
#    JWT_SECRET e INTERNAL_TOKEN deben ser el MISMO en todos los servicios.
# ---------------------------------------------------------------------
$JWT   = "secreto_jwt_de_prueba_cambiar_123456"
$TOKEN = "clave_interna_de_prueba_123456"

docker run -d --name auth --network entradasya -p 3001:3001 `
  -e DB_HOST=postgres -e DB_NAME=auth_db -e DB_USER=auth_user -e DB_PASSWORD=auth_pass_dev `
  -e JWT_SECRET=$JWT `
  entradasya-auth:v1

docker run -d --name events --network entradasya -p 3002:3002 `
  -e DB_HOST=postgres -e DB_NAME=events_db -e DB_USER=events_user -e DB_PASSWORD=events_pass_dev `
  -e JWT_SECRET=$JWT `
  entradasya-events:v1

docker run -d --name payments --network entradasya -p 3003:3003 `
  -e DB_HOST=postgres -e DB_NAME=payments_db -e DB_USER=payments_user -e DB_PASSWORD=payments_pass_dev `
  -e INTERNAL_TOKEN=$TOKEN `
  entradasya-payments:v1

# (opcional) -v guarda los PDF de las entradas fuera del contenedor
docker run -d --name tickets --network entradasya -p 3004:3004 `
  -e DB_HOST=postgres -e DB_NAME=tickets_db -e DB_USER=tickets_user -e DB_PASSWORD=tickets_pass_dev `
  -e JWT_SECRET=$JWT -e INTERNAL_TOKEN=$TOKEN `
  -v tickets-pdf:/app/storage `
  entradasya-tickets:v1

docker run -d --name notifications --network entradasya -p 3005:3005 `
  -e SMTP_HOST=mailpit -e SMTP_PORT=1025 `
  -e "MAIL_FROM=EntradasYa <no-reply@entradasya.local>" `
  -e WEB_URL=http://localhost:8080 `
  -e INTERNAL_TOKEN=$TOKEN `
  entradasya-notifications:v1

docker run -d --name orders --network entradasya -p 3006:3006 `
  -e DB_HOST=postgres -e DB_NAME=orders_db -e DB_USER=orders_user -e DB_PASSWORD=orders_pass_dev `
  -e JWT_SECRET=$JWT -e INTERNAL_TOKEN=$TOKEN `
  -e EVENTS_URL=http://events:3002 -e PAYMENTS_URL=http://payments:3003 `
  -e TICKETS_URL=http://tickets:3004 -e NOTIFICATIONS_URL=http://notifications:3005 `
  entradasya-orders:v1

docker run -d --name checkin --network entradasya -p 3007:3007 `
  -e DB_HOST=postgres -e DB_NAME=checkin_db -e DB_USER=checkin_user -e DB_PASSWORD=checkin_pass_dev `
  -e JWT_SECRET=$JWT -e INTERNAL_TOKEN=$TOKEN `
  -e TICKETS_URL=http://tickets:3004 `
  entradasya-checkin:v1

# La web va ÚLTIMA: Nginx resuelve los nombres auth/events/... al arrancar
# y falla si esos contenedores todavía no existen.
docker run -d --name web --network entradasya -p 8080:80 entradasya-web:v1

# ---------------------------------------------------------------------
# 5) VERIFICAR
# ---------------------------------------------------------------------
docker ps

# Cada servicio expone /health (3001..3007)
foreach ($p in 3001..3007) { "$p -> " + (curl.exe -s http://localhost:$p/health) }

# Logs de un servicio (si alguno aparece como Exited)
docker logs auth
docker logs orders

# Crear el primer usuario (organizador) y abrir http://localhost:8080
docker exec -it auth npm run crear-usuario -- "Admin" admin@test.com 123456 organizador

#   Web:      http://localhost:8080
#   Correos:  http://localhost:8025   (Mailpit)

# ---------------------------------------------------------------------
# 6) LIMPIEZA (cuando termines)
# ---------------------------------------------------------------------
# docker rm -f web checkin orders notifications tickets payments events auth mailpit postgres
# docker network rm entradasya
# docker volume rm pgdata tickets-pdf
