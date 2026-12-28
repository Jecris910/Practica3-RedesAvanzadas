#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - CONEXION A MINIO
# ==================================================

set -euo pipefail

ENTORNO="${1:-}"

# Seleccionar el puerto temporal según el entorno.
case "$ENTORNO" in
    dev) PUERTO=9100 ;;
    pro) PUERTO=9200 ;;
    *)
        echo "Entorno incorrecto."
        exit 1
        ;;
esac

CONTEXTO="k3d-practica3-$ENTORNO"
NAMESPACE="practica3-$ENTORNO"

# Entorno virtual situado fuera de la carpeta VMware.
PYTHON="$HOME/.venvs/practica3/bin/python"

echo "Inicializando MinIO en $ENTORNO..."

# Abrir temporalmente el acceso a la API de MinIO.
kubectl --context "$CONTEXTO" -n "$NAMESPACE" \
    port-forward --address 127.0.0.1 \
    service/minio "$PUERTO:9000" >/dev/null &

PID=$!

# Cerrar la conexión al finalizar.
trap 'kill "$PID" 2>/dev/null || true' EXIT

# Esperar hasta que MinIO responda.
for INTENTO in {1..30}; do

    kill -0 "$PID" 2>/dev/null || exit 1

    if curl -fsS --max-time 2 \
        "http://127.0.0.1:$PUERTO/minio/health/live" \
        >/dev/null 2>&1; then
        break
    fi

    sleep 1
done

# Comprobar la disponibilidad de la API.
kill -0 "$PID"

curl -fsS --max-time 3 \
    "http://127.0.0.1:$PUERTO/minio/health/live" \
    >/dev/null

# Ejecutar la carga de archivos.
"$PYTHON" scripts/inicializar-minio.py \
    "$ENTORNO" "$PUERTO"
