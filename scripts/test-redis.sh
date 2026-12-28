#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - COMPROBACION DE REDIS
# ==================================================

set -euo pipefail

KUBECTL=(kubectl --context k3d-practica3-pro -n practica3-pro)

# Ejecutar comandos utilizando el servicio interno.
consultar_redis() {
    "${KUBECTL[@]}" exec deployment/redis -- \
        redis-cli --raw -h redis "$@"
}

echo "=========================================="
echo " COMPROBACION DE REDIS"
echo "=========================================="

# Comprobar conectividad.
echo "1. Comprobando conexión..."

[[ "$(consultar_redis PING)" == "PONG" ]]

echo "Conexión correcta: PONG"

# Crear una clave temporal.
CLAVE="prueba:practica3:$(date +%s):$$"

echo "2. Guardando datos en caché..."

[[ "$(consultar_redis SET "$CLAVE" "Inazuma" EX 60)" == "OK" ]]

echo "Escritura correcta."

# Recuperar el valor almacenado.
echo "3. Recuperando datos..."

VALOR=$(consultar_redis GET "$CLAVE")

[[ "$VALOR" == "Inazuma" ]]

echo "Lectura correcta: $VALOR"

# Comprobar que la clave tiene caducidad.
TTL=$(consultar_redis TTL "$CLAVE")

[[ "$TTL" -gt 0 ]]

echo "Tiempo restante de caché: $TTL segundos."

# Eliminar el registro temporal.
echo "4. Eliminando datos de prueba..."

[[ "$(consultar_redis DEL "$CLAVE")" == "1" ]]
[[ "$(consultar_redis EXISTS "$CLAVE")" == "0" ]]

echo "Eliminación correcta."

# Verificar que Redis no está desplegado en DEV.
echo "5. Comprobando ausencia de Redis en DEV..."

REDIS_DEV=$(kubectl --context k3d-practica3-dev \
    -n practica3-dev get deployment/redis service/redis \
    --ignore-not-found -o name)

if [[ -n "$REDIS_DEV" ]]; then
    echo "ERROR: Redis está desplegado en DEV."
    exit 1
fi

echo "DEV sin Redis."

echo "=========================================="
echo " TODAS LAS PRUEBAS DE REDIS SUPERADAS"
echo "=========================================="
