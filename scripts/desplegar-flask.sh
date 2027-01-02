#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - DESPLIEGUE DE FLASK
# ==================================================

set -euo pipefail

ENTORNO="${1:-}"

# Validar el entorno.
if [[ "$ENTORNO" != "dev" && "$ENTORNO" != "pro" ]]; then
    echo "Uso: bash scripts/desplegar-flask.sh dev|pro"
    exit 1
fi

CLUSTER="practica3-$ENTORNO"
CONTEXTO="k3d-$CLUSTER"
NAMESPACE="$CLUSTER"
NODO="k3d-${CLUSTER}-server-0"

IMAGEN="practica3-flask:v1"

KUBECTL=(kubectl --context "$CONTEXTO" -n "$NAMESPACE")

echo "Desplegando Flask en $ENTORNO..."

# Importar la imagen Docker en containerd.
docker image save --platform linux/amd64 "$IMAGEN" |
    docker exec -i "$NODO" ctr \
        --address /run/k3s/containerd/containerd.sock \
        -n k8s.io images import -

# Verificar la importación.
docker exec "$NODO" crictl \
    --runtime-endpoint unix:///run/k3s/containerd/containerd.sock \
    inspecti "docker.io/library/$IMAGEN" >/dev/null

# Comprobar si ya existe un despliegue anterior.
EXISTENTE=$("${KUBECTL[@]}" get deployment flask \
    --ignore-not-found -o name)

# Aplicar la configuración correspondiente.
"${KUBECTL[@]}" apply -k "k8s/$ENTORNO/flask"

# Renovar los pods si hemos reconstruido la imagen.
if [[ -n "$EXISTENTE" ]]; then
    "${KUBECTL[@]}" rollout restart deployment/flask
fi

# Esperar hasta que estén disponibles todas las réplicas.
"${KUBECTL[@]}" rollout status deployment/flask \
    --timeout=300s

# Mostrar los recursos.
"${KUBECTL[@]}" get deployments flask
"${KUBECTL[@]}" get pods -l app=flask
"${KUBECTL[@]}" get service flask

echo "Flask desplegado correctamente en $ENTORNO."
