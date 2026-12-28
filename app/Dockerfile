# ==================================================
# PRACTICA 3 - IMAGEN DE LA APLICACION FLASK
# ==================================================

FROM python:3.12-slim

WORKDIR /app

# Evitar archivos temporales y facilitar los logs.
ENV PYTHONDONTWRITEBYTECODE=1
ENV PYTHONUNBUFFERED=1

# Instalar las dependencias.
COPY requirements.txt .

RUN pip install --no-cache-dir -r requirements.txt

# Copiar el backend y las plantillas HTML.
COPY app.py .
COPY templates ./templates

# Las imágenes se recuperan desde MinIO.

# Ejecutar la aplicación sin privilegios de administrador.
RUN useradd --create-home --uid 10001 appuser

USER appuser

# Puerto interno de Flask.
EXPOSE 5000

# Servidor web de la aplicación.
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "1", "--threads", "4", "--access-logfile", "-", "app:app"]
