# Imagen base: Python 3.12 slim
FROM python:3.12-slim

# Logs en tiempo real en "docker logs"
ENV PYTHONUNBUFFERED=1

WORKDIR /app

# 1) Dependencias primero (capa en caché)
COPY requirements.txt ./
RUN pip install --no-cache-dir -r requirements.txt

# 2) Código
COPY . .

# Usuario sin privilegios; "storage" es donde el servicio escribe archivos
RUN useradd --system --no-create-home app \
    && mkdir -p /app/storage \
    && chown -R app:app /app

ENV PORT=3004
EXPOSE 3004

USER app
CMD ["python", "run.py"]
