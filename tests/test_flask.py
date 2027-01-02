# ==================================================
# PRACTICA 3 - PRUEBAS DE INTEGRACION DE FLASK
# PostgreSQL, Redis y almacenamiento MinIO.
# ==================================================

import json
import sys
import urllib.request
from urllib.error import HTTPError


# Entorno recibido desde el script de pruebas.
ENTORNO = sys.argv[1]
URL_BASE = "http://127.0.0.1:5000"


# Realizar una petición HTTP a la aplicación.
def consultar(ruta):
    try:
        with urllib.request.urlopen(
            URL_BASE + ruta, timeout=15
        ) as respuesta:
            return json.load(respuesta)

    except HTTPError as error:
        print("Error HTTP:", error.code)
        print("Ruta:", ruta)
        print("Respuesta:", error.read().decode())
        raise


# Comprobar que Flask responde correctamente.
def comprobar_health():
    respuesta = consultar("/health")

    assert respuesta["status"] == "ok"

    print("Health check correcto.")
    print("Replica:", respuesta["instance"])


# Comprobar las conexiones con los servicios.
def comprobar_servicios():
    estado = consultar("/status")

    print("Estado:", estado)

    assert estado["environment"] == ENTORNO
    assert estado["web"] == "connected"
    assert estado["database"] == "connected"
    assert estado["storage"] == "connected"

    if ENTORNO == "pro":
        assert estado["cache"] == "connected"
    else:
        assert estado["cache"] == "not configured"

    print("Conexiones correctas.")


# Comprobar la recuperación de jugadores desde PostgreSQL.
def comprobar_postgresql():
    respuesta = consultar("/players")
    jugadores = respuesta["players"]

    assert len(jugadores) > 0

    print("Jugadores recuperados:", len(jugadores))
    print("PostgreSQL correcto.")


# Comprobar el comportamiento de la caché.
def comprobar_redis():
    primera = consultar("/teams")
    segunda = consultar("/teams")

    assert len(primera["teams"]) > 0
    assert primera["teams"] == segunda["teams"]

    print("Equipos:", len(primera["teams"]))
    print("Primera consulta:", primera["cache"])
    print("Segunda consulta:", segunda["cache"])

    if ENTORNO == "pro":
        # La primera consulta puede encontrar datos almacenados.
        assert primera["cache"] in ("MISS", "HIT")

        # La segunda debe recuperar los datos de Redis.
        assert segunda["cache"] == "HIT"
        assert segunda["source"] == "cache"

        print("Redis funciona correctamente.")

    else:
        # Desarrollo debe funcionar sin Redis.
        assert primera["cache"] == "DISABLED"
        assert segunda["cache"] == "DISABLED"
        assert segunda["source"] == "database"

        print("DEV funciona correctamente sin Redis.")


# Comprobar el almacenamiento compartido.
def comprobar_minio():
    archivos = [
        "/storage/prueba.txt",
        "/static/images/axel-blaze.jpg"
    ]

    for archivo in archivos:
        with urllib.request.urlopen(
            URL_BASE + archivo, timeout=15
        ) as respuesta:

            assert respuesta.status == 200
            assert respuesta.headers["X-Storage"] == "MinIO"
            assert len(respuesta.read()) > 0

            print("Archivo recuperado:", archivo)

    print("MinIO correcto.")


# Ejecutar todas las comprobaciones.
if __name__ == "__main__":
    comprobar_health()
    comprobar_servicios()
    comprobar_postgresql()
    comprobar_redis()
    comprobar_minio()

    print("PRUEBAS DE FLASK SUPERADAS")
