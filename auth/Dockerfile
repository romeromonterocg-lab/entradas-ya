# Imagen base: Node 22 sobre Alpine (liviana)
FROM node:22-alpine

# Carpeta de trabajo dentro del contenedor
WORKDIR /app

# 1) Solo los package*.json: así la capa de dependencias queda en caché
COPY package*.json ./
RUN npm ci --omit=dev

# 2) Recién ahora el código (cambia seguido; no invalida la capa anterior)
COPY . .

# Configuración de ejecución (los secretos NO van aquí: se pasan con docker run -e)
ENV PORT=3001
EXPOSE 3001

# No correr como root
USER node
CMD ["node", "src/index.js"]
