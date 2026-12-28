#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - DESPLIEGUE DE REDIS
# Exclusivamente en el entorno de producción.
# ==================================================

set -euo pipefail

CONTEXTO="k3d-practica3-pro"
NAMESPACE="practica3-pro"

KUBECTL=(kubectl --context "$CONTEXTO" -n "$NAMESPACE")

echo "Configurando Redis en producción..."

# Comprobar si el secreto ya existe.
EXISTENTE=$("${KUBECTL[@]}" get secret redis-secret \
    --ignore-not-found -o name)

if [[ -z "$EXISTENTE" ]]; then

    echo "Generando credenciales de Redis..."

    # Generar configuración sin guardar contraseñas en archivos locales.
    python3 <<'PY' | "${KUBECTL[@]}" create -f -
import json
import secrets

password = secrets.token_hex(32)

configuracion = (
    f"requirepass {password}\n"
    "maxmemory 64mb\n"
    "maxmemory-policy allkeys-lru\n"
    'save ""\n'
    "appendonly no\n"
)

secret = {
    "apiVersion": "v1",
    "kind": "Secret",
    "metadata": {"name": "redis-secret"},
    "type": "Opaque",
    "stringData": {
        "password": password,
        "redis.conf": configuracion
    }
}

print(json.dumps(secret))
PY

else
    echo "El secreto de Redis ya existe."
fi

# Desplegar el servicio y el contenedor de Redis.
"${KUBECTL[@]}" apply -f k8s/pro/redis/

# Esperar hasta que Redis esté disponible.
"${KUBECTL[@]}" rollout status deployment/redis \
    --timeout=180s

# Mostrar los recursos desplegados.
"${KUBECTL[@]}" get pods -l app=redis
"${KUBECTL[@]}" get service redis

echo "Redis desplegado correctamente en PRO."
