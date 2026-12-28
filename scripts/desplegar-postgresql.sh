#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - DESPLIEGUE DE POSTGRESQL
# ==================================================

set -euo pipefail

ENTORNO="${1:-}"

# Validar el entorno solicitado.
if [[ "$ENTORNO" != "dev" && "$ENTORNO" != "pro" ]]; then
    echo "Uso: bash scripts/desplegar-postgresql.sh dev|pro"
    exit 1
fi

# Seleccionar el cluster y namespace correspondientes.
CONTEXTO="k3d-practica3-$ENTORNO"
NAMESPACE="practica3-$ENTORNO"

KUBECTL=(kubectl --context "$CONTEXTO" -n "$NAMESPACE")

echo "=========================================="
echo " Desplegando PostgreSQL en $ENTORNO"
echo "=========================================="

# Crear las credenciales si todavía no existen.
bash scripts/crear-secretos.sh "$ENTORNO"

# Crear el ConfigMap con los archivos SQL.
# Primero se crean las tablas y después el usuario web.
echo "Configurando archivos SQL..."

"${KUBECTL[@]}" create configmap postgresql-init \
    --from-file=01-datos.sql=db/init.sql \
    --from-file=02-usuario.sql=db/usuario-web.sql \
    --dry-run=client -o yaml |
    "${KUBECTL[@]}" apply -f -

# Crear el servicio interno de PostgreSQL.
echo "Creando servicio interno..."

"${KUBECTL[@]}" apply \
    -f k8s/base/postgresql/service.yaml

# Desplegar la base de datos con almacenamiento persistente.
echo "Desplegando StatefulSet..."

"${KUBECTL[@]}" apply \
    -f k8s/base/postgresql/statefulset.yaml

# Esperar hasta que PostgreSQL esté disponible.
echo "Esperando a que PostgreSQL esté preparado..."

"${KUBECTL[@]}" rollout status \
    statefulset/postgresql --timeout=360s

# Mostrar los recursos creados.
echo "Estado de los recursos:"

"${KUBECTL[@]}" get pods,svc,pvc

echo "PostgreSQL desplegado en $ENTORNO."
