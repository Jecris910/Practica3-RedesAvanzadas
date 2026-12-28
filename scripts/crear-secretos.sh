#!/usr/bin/env bash

# ==================================================
# PRACTICA 3 - GESTION DE SECRETOS DE POSTGRESQL
# ==================================================

set -euo pipefail

ENTORNO="${1:-}"

# Validar el entorno recibido.
if [[ "$ENTORNO" != "dev" && "$ENTORNO" != "pro" ]]; then
    echo "Uso: bash scripts/crear-secretos.sh dev|pro"
    exit 1
fi

CONTEXTO="k3d-practica3-$ENTORNO"
NAMESPACE="practica3-$ENTORNO"

# Seleccionar el cluster y namespace correspondientes.
KUBECTL=(kubectl --context "$CONTEXTO" -n "$NAMESPACE")

echo "Configurando secretos de $ENTORNO"

# Comprobar si existen datos persistentes.
VOLUMEN=$("${KUBECTL[@]}" get pvc datos-postgresql-0 \
    --ignore-not-found -o name)

# Generar contraseñas aleatorias sin guardarlas en archivos.
crear_secreto() {

    local nombre="$1"
    local existente

    existente=$("${KUBECTL[@]}" get secret "$nombre" \
        --ignore-not-found -o name)

    # Conservar las credenciales existentes.
    if [[ -n "$existente" ]]; then
        echo "El secreto $nombre ya existe."
        return
    fi

    # Evitar cambiar las claves de una base ya inicializada.
    if [[ -n "$VOLUMEN" ]]; then
        echo "ERROR: existe un volumen pero falta $nombre."
        echo "Recupera la contraseña original."
        exit 1
    fi

    # Crear directamente el Secret de Kubernetes.
    python3 -c 'import secrets; print("password=" + secrets.token_hex(32))' |
        "${KUBECTL[@]}" create secret generic "$nombre" \
        --from-env-file=/dev/stdin

    echo "Secreto $nombre creado correctamente."
}

# Credenciales independientes para administrador y aplicación.
crear_secreto postgresql-admin
crear_secreto postgresql-web

echo "Secretos configurados correctamente."
