#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - DEMOSTRACION DE PERSISTENCIA
# ==================================================
# Inserta un jugador temporal, sustituye el pod de
# PostgreSQL y comprueba que los datos permanecen.
# ==================================================

set -euo pipefail

ENTORNO="${1:-dev}"

# Validar el entorno seleccionado.
if [[ "$ENTORNO" != "dev" && "$ENTORNO" != "pro" ]]; then
    echo "Uso: bash scripts/demo-persistencia.sh dev|pro"
    exit 1
fi

CONTEXTO="k3d-practica3-$ENTORNO"
NAMESPACE="practica3-$ENTORNO"

KUBECTL=(kubectl --context "$CONTEXTO" -n "$NAMESPACE")

POD="postgresql-0"
PVC="datos-postgresql-0"

# Colores para facilitar la demostración.
VERDE='\033[0;32m'
AZUL='\033[0;34m'
ROJO='\033[0;31m'
AMARILLO='\033[1;33m'
RESET='\033[0m'

# Mostrar los títulos de cada apartado.
titulo() {
    echo
    echo -e "${AZUL}==========================================${RESET}"
    echo -e "${AZUL} $1${RESET}"
    echo -e "${AZUL}==========================================${RESET}"
}

# Esperar a que el usuario pulse Enter.
pausa() {
    echo
    echo -e "${AMARILLO}$1${RESET}"
    read -r -p "Pulsa ENTER para continuar..."
}

# Ejecutar consultas en PostgreSQL.
consultar_bd() {
    "${KUBECTL[@]}" exec "$POD" -- \
        psql -X -U postgres -d inazuma \
        -v ON_ERROR_STOP=1 -Atq -c "$1"
}

# Mostrar la cantidad actual de jugadores.
mostrar_jugadores() {
    TOTAL=$(consultar_bd "SELECT COUNT(*) FROM players;")
    echo -e "${VERDE}Total de jugadores: $TOTAL${RESET}"
}

# ==================================================
# 1. ESTADO INICIAL
# ==================================================

titulo "DEMOSTRACION DE PERSISTENCIA - $ENTORNO"

echo "Estado inicial de PostgreSQL:"
"${KUBECTL[@]}" get pods -l app=postgresql

echo
echo "Volumen persistente:"
"${KUBECTL[@]}" get pvc "$PVC"

echo
mostrar_jugadores

# Guardar los identificadores originales.
POD_ANTES=$("${KUBECTL[@]}" get pod "$POD" \
    -o jsonpath='{.metadata.uid}')

VOLUMEN_ANTES=$("${KUBECTL[@]}" get pvc "$PVC" \
    -o jsonpath='{.spec.volumeName}')

test -n "$VOLUMEN_ANTES"

echo "UID del pod: $POD_ANTES"
echo "Volumen: $VOLUMEN_ANTES"

# ==================================================
# 2. INSERTAR JUGADOR
# ==================================================

pausa "Vamos a insertar un nuevo jugador en Raimon."

titulo "INSERTANDO JUGADOR"

ID_JUGADOR=$(consultar_bd "
INSERT INTO players (
    name,
    position,
    element,
    best_move_1,
    best_move_2,
    image_path,
    team_id
)
VALUES (
    'Cristian Persistencia',
    'Forward',
    'Fire',
    'Disparo Kubernetes',
    'Tornado Docker',
    '/static/images/axel-blaze.jpg',
    1
)
RETURNING id;
")

[[ "$ID_JUGADOR" =~ ^[0-9]+$ ]]

echo -e "${VERDE}Jugador insertado correctamente.${RESET}"
echo "Nombre: Cristian Persistencia"
echo "Equipo: Raimon"
echo "ID: $ID_JUGADOR"

mostrar_jugadores

echo
echo "En la web, refrescar y seleccionar Raimon."

# ==================================================
# 3. ELIMINAR EL POD DE POSTGRESQL
# ==================================================

pausa "Vamos a eliminar el pod de PostgreSQL."

titulo "ELIMINANDO POSTGRESQL"

echo -e "${ROJO}Eliminando el pod de la base de datos...${RESET}"

"${KUBECTL[@]}" delete pod "$POD" --timeout=120s

echo
echo "Pod eliminado."
echo "El volumen persistente se conserva."

"${KUBECTL[@]}" get pvc "$PVC"

# ==================================================
# 4. RECUPERACION AUTOMATICA
# ==================================================

titulo "RECUPERACION AUTOMATICA"

echo "Kubernetes está recuperando PostgreSQL."
echo "El StatefulSet mantiene una réplica."

"${KUBECTL[@]}" wait --for=create \
    pod/"$POD" --timeout=120s

"${KUBECTL[@]}" wait --for=condition=Ready \
    pod/"$POD" --timeout=240s

echo -e "${VERDE}PostgreSQL vuelve a estar disponible.${RESET}"

"${KUBECTL[@]}" get pods -l app=postgresql

# ==================================================
# 5. COMPROBAR LA PERSISTENCIA
# ==================================================

pausa "Vamos a comprobar si el jugador sigue existiendo."

titulo "COMPROBACION DE PERSISTENCIA"

POD_DESPUES=$("${KUBECTL[@]}" get pod "$POD" \
    -o jsonpath='{.metadata.uid}')

VOLUMEN_DESPUES=$("${KUBECTL[@]}" get pvc "$PVC" \
    -o jsonpath='{.spec.volumeName}')

echo "Pod anterior: $POD_ANTES"
echo "Pod actual:   $POD_DESPUES"

echo
echo "Volumen anterior: $VOLUMEN_ANTES"
echo "Volumen actual:   $VOLUMEN_DESPUES"

# Verificar que Kubernetes ha creado un nuevo pod.
if [[ "$POD_ANTES" == "$POD_DESPUES" ]]; then
    echo -e "${ROJO}ERROR: el pod no ha cambiado.${RESET}"
    exit 1
fi

# Verificar que se conserva el volumen.
if [[ "$VOLUMEN_ANTES" != "$VOLUMEN_DESPUES" ]]; then
    echo -e "${ROJO}ERROR: el volumen ha cambiado.${RESET}"
    exit 1
fi

# Buscar el jugador insertado anteriormente.
RESULTADO=$(consultar_bd "
SELECT COUNT(*) FROM players
WHERE id = $ID_JUGADOR
AND name = 'Cristian Persistencia';
")

if [[ "$RESULTADO" != "1" ]]; then
    echo -e "${ROJO}ERROR: jugador no encontrado.${RESET}"
    exit 1
fi

echo
echo -e "${VERDE}Jugador recuperado correctamente.${RESET}"
echo -e "${VERDE}Nuevo pod y mismo volumen persistente.${RESET}"

mostrar_jugadores

echo
echo "Refrescar la web y comprobar que el jugador permanece."

# ==================================================
# 6. ELIMINAR EL JUGADOR DE PRUEBA
# ==================================================

pausa "Vamos a eliminar el jugador de prueba."

titulo "ELIMINANDO JUGADOR"

consultar_bd "
DELETE FROM players
WHERE id = $ID_JUGADOR
AND name = 'Cristian Persistencia';
"

echo -e "${VERDE}Jugador de prueba eliminado.${RESET}"

mostrar_jugadores

echo
echo "Refrescar la web para comprobar su eliminación."

titulo "DEMOSTRACION FINALIZADA"

echo -e "${VERDE}Persistencia comprobada correctamente.${RESET}"
echo -e "${VERDE}Recuperación automática comprobada.${RESET}"
