#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - COMPROBACION DE TODAS LAS REPLICAS
# ==================================================

set -euo pipefail

ENTORNO="${1:-}"

# Validar el entorno y las réplicas necesarias.
case "$ENTORNO" in
    dev)
        REPLICAS=2
        ;;
    pro)
        REPLICAS=4
        ;;
    *)
        echo "Uso: bash scripts/test-flask.sh dev|pro"
        exit 1
        ;;
esac

CONTEXTO="k3d-practica3-$ENTORNO"
NAMESPACE="practica3-$ENTORNO"

KUBECTL=(kubectl --context "$CONTEXTO" -n "$NAMESPACE")

echo "=========================================="
echo " PRUEBAS DE FLASK - $ENTORNO"
echo "=========================================="

# Esperar a que termine el despliegue.
"${KUBECTL[@]}" rollout status deployment/flask \
    --timeout=180s

# Obtener los pods correspondientes a Flask.
PODS=$("${KUBECTL[@]}" get pods \
    -l app=flask \
    --field-selector=status.phase=Running \
    -o name)

TOTAL=0

# Ejecutar las pruebas dentro de cada réplica.
for POD in $PODS; do

    echo
    echo "Comprobando $POD"

    "${KUBECTL[@]}" exec -i "$POD" -- \
        python - "$ENTORNO" < tests/test_flask.py

    TOTAL=$((TOTAL + 1))

done

# Comprobar el número mínimo de réplicas.
if [[ "$TOTAL" -lt "$REPLICAS" ]]; then
    echo "ERROR: número insuficiente de réplicas."
    exit 1
fi

echo "=========================================="
echo " TODAS LAS PRUEBAS SUPERADAS"
echo "=========================================="
echo "Entorno: $ENTORNO"
echo "Replicas comprobadas: $TOTAL"
