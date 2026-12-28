#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - COMPROBACION DE POSTGRESQL
# ==================================================

set -euo pipefail

ENTORNO="${1:-}"

# Validar el entorno seleccionado.
if [[ "$ENTORNO" != "dev" && "$ENTORNO" != "pro" ]]; then
    echo "Uso: bash scripts/test-postgresql.sh dev|pro"
    exit 1
fi

CONTEXTO="k3d-practica3-$ENTORNO"
NAMESPACE="practica3-$ENTORNO"

KUBECTL=(kubectl --context "$CONTEXTO" -n "$NAMESPACE")

echo "=========================================="
echo " Comprobando PostgreSQL en $ENTORNO"
echo "=========================================="

# Comprobar el estado del pod y del volumen.
"${KUBECTL[@]}" get pod postgresql-0

"${KUBECTL[@]}" get pvc datos-postgresql-0

# Conectar utilizando el servicio interno y el usuario web.
# La contraseña procede del Secret de Kubernetes.
"${KUBECTL[@]}" exec -i postgresql-0 -- sh -ec '
    export PGPASSWORD="$APP_DB_PASSWORD"

    exec psql -X -w \
        -h postgresql \
        -U inazuma_web \
        -d inazuma \
        -v ON_ERROR_STOP=1
' <<'SQL'

-- Comprobar la conexión y el usuario.
SELECT current_database(), current_user;

-- Comprobar el número de equipos.
SELECT COUNT(*) AS total_equipos FROM teams;

-- Comprobar el número de jugadores.
SELECT COUNT(*) AS total_jugadores FROM players;

-- Comprobar la relación entre jugadores y equipos.
SELECT
    p.name AS jugador,
    t.name AS equipo
FROM players p
JOIN teams t ON p.team_id = t.id
ORDER BY p.id
LIMIT 5;

-- Fallar si las tablas no contienen datos.
SELECT 1 / CASE
    WHEN EXISTS (SELECT 1 FROM teams)
     AND EXISTS (SELECT 1 FROM players)
    THEN 1 ELSE 0
END AS datos_correctos;

SQL

echo "Comprobación de PostgreSQL superada en $ENTORNO."
