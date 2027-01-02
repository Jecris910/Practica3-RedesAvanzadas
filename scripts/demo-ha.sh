#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - DEMOSTRACION DE ALTA DISPONIBILIDAD
# ==================================================

set -euo pipefail

ENTORNO="${1:-pro}"

# Validar el entorno seleccionado.
case "$ENTORNO" in
    dev) REPLICAS=2 ;;
    pro) REPLICAS=4 ;;
    *)
        echo "Uso: bash scripts/demo-ha.sh dev|pro"
        exit 1
        ;;
esac

CONTEXTO="k3d-practica3-$ENTORNO"
NAMESPACE="practica3-$ENTORNO"

KUBECTL=(kubectl --context "$CONTEXTO" -n "$NAMESPACE")

# Pausar la demostración para explicar cada fase.
pausa() {
    echo
    read -r -p "Pulsa ENTER para continuar..."
    echo
}

# Mostrar las réplicas y su estado.
mostrar_replicas() {
    "${KUBECTL[@]}" get pods -l app=flask -o wide
}

echo "=========================================="
echo " ALTA DISPONIBILIDAD - $ENTORNO"
echo "=========================================="

# Comprobar que el despliegue está preparado.
"${KUBECTL[@]}" rollout status deployment/flask \
    --timeout=120s

mostrar_replicas

# Obtener los nombres de las réplicas disponibles.
LISTADO=$("${KUBECTL[@]}" get pods -l app=flask \
    -o jsonpath='{range .items[?(@.status.phase=="Running")]}{.metadata.name}{"\n"}{end}')

mapfile -t PODS <<< "$LISTADO"

if [[ ${#PODS[@]} -lt "$REPLICAS" ]]; then
    echo "ERROR: faltan réplicas."
    exit 1
fi

# Utilizar una réplica como cliente y eliminar otra.
CLIENTE="${PODS[0]}"
VICTIMA="${PODS[1]}"

echo
echo "Replicas actuales: ${#PODS[@]}"
echo "Pod que vamos a eliminar: $VICTIMA"

pausa

echo "=========================================="
echo " COMPROBANDO EL SERVICIO DURANTE EL FALLO"
echo "=========================================="

# Enviar peticiones al Service de Kubernetes.
# Cada petición puede ser atendida por otra réplica.
"${KUBECTL[@]}" exec -i "$CLIENTE" -- python -u - <<'PY' &
import json
import time
import urllib.request

errores = 0

for numero in range(1, 21):
    try:
        with urllib.request.urlopen(
            "http://flask:5000/health", timeout=3
        ) as respuesta:
            datos = json.load(respuesta)
            print(f"Peticion {numero}: HTTP {respuesta.status} - {datos['instance']}")

    except Exception as error:
        errores += 1
        print(f"Peticion {numero}: ERROR - {error}")

    time.sleep(0.5)

print("Peticiones fallidas:", errores)

if errores:
    raise SystemExit(1)
PY

PID_PRUEBA=$!

# Permitir que comiencen las peticiones.
sleep 2

echo
echo "Eliminando una replica de Flask..."

"${KUBECTL[@]}" delete pod "$VICTIMA" --wait=false

echo
echo "Estado durante la recuperacion:"
mostrar_replicas

# Guardar el resultado de las peticiones.
RESULTADO=0
wait "$PID_PRUEBA" || RESULTADO=$?

pausa

echo "=========================================="
echo " RECUPERACION AUTOMATICA"
echo "=========================================="

# Esperar a que Kubernetes reponga la réplica.
"${KUBECTL[@]}" wait --for=delete "pod/$VICTIMA" \
    --timeout=120s

"${KUBECTL[@]}" rollout status deployment/flask \
    --timeout=120s

mostrar_replicas

# Comprobar el número de réplicas preparadas.
DISPONIBLES=$("${KUBECTL[@]}" get deployment flask \
    -o jsonpath='{.status.readyReplicas}')

if [[ "${DISPONIBLES:-0}" -lt "$REPLICAS" ]]; then
    echo "ERROR: faltan réplicas disponibles."
    exit 1
fi

echo
echo "Replicas recuperadas: $DISPONIBLES"
echo "Pod eliminado: $VICTIMA"

if [[ "$RESULTADO" -ne 0 ]]; then
    echo "Se detectaron errores durante la prueba."
    exit 1
fi

echo "=========================================="
echo " ALTA DISPONIBILIDAD COMPROBADA"
echo "=========================================="
echo "Replicas recuperadas automaticamente."
echo "Las 20 peticiones terminaron correctamente."
