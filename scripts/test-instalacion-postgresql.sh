#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - PRUEBA DE INSTALACION LIMPIA
# ==================================================

set -euo pipefail

CONTEXTO="k3d-practica3-dev"
NAMESPACE="practica3-test-db-$(date +%s)-$$"

KUBECTL=(kubectl --context "$CONTEXTO" -n "$NAMESPACE")

echo "Creando entorno temporal de pruebas..."

kubectl --context "$CONTEXTO" create namespace "$NAMESPACE"

# Eliminar únicamente el entorno temporal al terminar.
limpiar_entorno() {
    echo "Eliminando entorno temporal..."
    kubectl --context "$CONTEXTO" delete namespace \
        "$NAMESPACE" --wait=false
}

trap limpiar_entorno EXIT

# Generar credenciales independientes para la prueba.
for SECRETO in postgresql-admin postgresql-web; do

    python3 -c 'import secrets; print("password=" + secrets.token_hex(32))' |
        "${KUBECTL[@]}" create secret generic "$SECRETO" \
        --from-env-file=/dev/stdin

done

# Crear el ConfigMap con el SQL corregido.
"${KUBECTL[@]}" create configmap postgresql-init \
    --from-file=01-datos.sql=db/init.sql \
    --from-file=02-usuario.sql=db/usuario-web.sql

# Desplegar PostgreSQL utilizando un volumen nuevo.
"${KUBECTL[@]}" apply -f k8s/base/postgresql/

echo "Esperando inicialización de PostgreSQL..."

"${KUBECTL[@]}" rollout status \
    statefulset/postgresql --timeout=360s

# Consultar el estado de los recursos.
"${KUBECTL[@]}" get pods,svc,pvc

# Comprobar la autenticación y los datos iniciales.
RESULTADO=$("${KUBECTL[@]}" exec postgresql-0 -- sh -ec '
    export PGPASSWORD="$APP_DB_PASSWORD"

    psql -X -w -At -h postgresql \
        -U inazuma_web -d inazuma \
        -v ON_ERROR_STOP=1 \
        -c "SELECT (SELECT COUNT(*) FROM teams),
                   (SELECT COUNT(*) FROM players);"
')

# Validar los datos esperados.
if [[ "$RESULTADO" != "17|46" ]]; then
    echo "ERROR: datos iniciales incorrectos."
    echo "Resultado obtenido: $RESULTADO"
    exit 1
fi

# Comprobar que no hubo reinicios durante la instalación.
REINICIOS=$("${KUBECTL[@]}" get pod postgresql-0 \
    -o jsonpath='{.status.containerStatuses[0].restartCount}')

if [[ "$REINICIOS" != "0" ]]; then
    echo "ERROR: PostgreSQL ha sufrido reinicios."
    "${KUBECTL[@]}" logs postgresql-0 --previous
    exit 1
fi

echo "=========================================="
echo " INSTALACION LIMPIA SUPERADA"
echo "=========================================="
echo "Equipos: 17"
echo "Jugadores: 46"
echo "Autenticacion correcta."
echo "Reinicios: 0"
