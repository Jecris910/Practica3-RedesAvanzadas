#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - DESPLIEGUE DE MINIO
# ==================================================

set -euo pipefail

ENTORNO="${1:-}"

# Validar el entorno.
if [[ "$ENTORNO" != "dev" && "$ENTORNO" != "pro" ]]; then
    echo "Uso: bash scripts/desplegar-minio.sh dev|pro"
    exit 1
fi

CLUSTER="practica3-$ENTORNO"
CONTEXTO="k3d-$CLUSTER"
NAMESPACE="$CLUSTER"

KUBECTL=(kubectl --context "$CONTEXTO" -n "$NAMESPACE")

echo "Desplegando MinIO en $ENTORNO..."

# Imagen original de la práctica 2.
IMAGEN="cgr.dev/chainguard/minio@sha256:bd92a45b821c0d85772c607ed7b49693efe78b3ffffae301b5d1b0981660de22"

# Descargar la imagen si no está disponible localmente.
if ! docker image inspect "$IMAGEN" >/dev/null 2>&1; then
    docker pull "$IMAGEN"
fi

# Preparar una etiqueta local para Kubernetes.
docker tag "$IMAGEN" practica3-minio:p2

# Identificar el nodo Kubernetes del entorno.
NODO="k3d-${CLUSTER}-server-0"

# Exportar exclusivamente la arquitectura de la VM.
# Importar la imagen directamente en containerd.
echo "Importando imagen de MinIO en $NODO..."

docker image save --platform linux/amd64 practica3-minio:p2 |
    docker exec -i "$NODO" ctr --address /run/k3s/containerd/containerd.sock -n k8s.io images import -

# Verificar que Kubernetes dispone realmente de la imagen.
docker exec "$NODO" crictl --runtime-endpoint unix:///run/k3s/containerd/containerd.sock inspecti     docker.io/library/practica3-minio:p2 >/dev/null

echo "Imagen de MinIO importada correctamente."

# Comprobar si existen las credenciales.
EXISTENTE=$("${KUBECTL[@]}" get secret minio-secret \
    --ignore-not-found -o name)

if [[ -z "$EXISTENTE" ]]; then

    echo "Generando credenciales de MinIO..."

    # Generar contraseñas sin almacenarlas en el repositorio.
    python3 <<'PY' | "${KUBECTL[@]}" create -f -
import json
import secrets

secret = {
    "apiVersion": "v1",
    "kind": "Secret",
    "metadata": {"name": "minio-secret"},
    "type": "Opaque",
    "stringData": {
        "username": "practica3admin",
        "password": secrets.token_hex(24)
    }
}

print(json.dumps(secret))
PY

else
    echo "Las credenciales de MinIO ya existen."
fi

# Crear el volumen persistente.
"${KUBECTL[@]}" apply -f k8s/base/minio/pvc.yaml

# Crear el servicio interno.
"${KUBECTL[@]}" apply -f k8s/base/minio/service.yaml

# Desplegar MinIO.
"${KUBECTL[@]}" apply -f k8s/base/minio/deployment.yaml

# Esperar hasta que el servicio esté disponible.
"${KUBECTL[@]}" rollout status deployment/minio \
    --timeout=240s

# Mostrar el estado de los recursos.
"${KUBECTL[@]}" get pods -l app=minio
"${KUBECTL[@]}" get service minio
"${KUBECTL[@]}" get pvc minio-datos

echo "MinIO desplegado correctamente en $ENTORNO."
