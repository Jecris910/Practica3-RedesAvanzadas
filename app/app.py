# ==================================================
# PRACTICA 3 - INAZUMA ELEVEN
# Aplicación Flask desplegada en Kubernetes.
# PostgreSQL, Redis y almacenamiento MinIO.
# ==================================================

import json
import mimetypes
import os
import socket
import time

import psycopg
import redis
import urllib3

from flask import Flask, Response, jsonify, render_template
from minio import Minio
from minio.error import S3Error
from psycopg.rows import dict_row


# Desactivar los archivos estáticos locales.
# Las imágenes se recuperan directamente desde MinIO.
app = Flask(__name__, static_folder=None)

ENTORNO = os.getenv("APP_ENV", "dev")
INSTANCIA = os.getenv("INSTANCE_ID", socket.gethostname())

BUCKET = "practica3-static"
TIEMPO_CACHE = 60


# ==================================================
# CONEXION A POSTGRESQL
# ==================================================

def conectar_postgresql():
    return psycopg.connect(
        host=os.getenv("DB_HOST", "postgresql"),
        port=5432,
        dbname="inazuma",
        user="inazuma_web",
        password=os.environ["DB_PASSWORD"],
        connect_timeout=3,
        row_factory=dict_row
    )


# ==================================================
# CONEXION A REDIS
# ==================================================

def conectar_redis():

    # Desarrollo funciona sin caché.
    if ENTORNO != "pro":
        return None

    return redis.Redis(
        host=os.getenv("REDIS_HOST", "redis"),
        port=6379,
        password=os.environ["REDIS_PASSWORD"],
        socket_connect_timeout=2,
        socket_timeout=2,
        decode_responses=True
    )


# ==================================================
# CONEXION A MINIO
# ==================================================

def conectar_minio():
    return Minio(
        os.getenv("MINIO_ENDPOINT", "minio:9000"),
        access_key=os.environ["MINIO_ACCESS_KEY"],
        secret_key=os.environ["MINIO_SECRET_KEY"],
        secure=False,
        http_client=urllib3.PoolManager(
            timeout=urllib3.Timeout(connect=2, read=4),
            retries=False
        )
    )


# ==================================================
# COMPROBACION DE SERVICIOS
# ==================================================

def comprobar_postgresql():
    try:
        with conectar_postgresql() as conexion:
            conexion.execute("SELECT 1").fetchone()

        return "connected"

    except psycopg.Error:
        return "disconnected"


def comprobar_redis():

    if ENTORNO != "pro":
        return "not configured"

    try:
        with conectar_redis() as cache:
            cache.ping()

        return "connected"

    except redis.RedisError:
        return "disconnected"


def comprobar_minio():
    try:
        cliente = conectar_minio()
        cliente.stat_object(BUCKET, "prueba.txt")

        return "connected"

    except Exception:
        return "disconnected"


# ==================================================
# PAGINA PRINCIPAL
# ==================================================

@app.get("/")
def inicio():
    return render_template(
        "index.html",
        environment=ENTORNO,
        instance_id=INSTANCIA
    )


# ==================================================
# HEALTH CHECKS
# ==================================================

# Comprueba que Flask está funcionando.
@app.get("/health")
def health():
    return jsonify({
        "status": "ok",
        "instance": INSTANCIA
    })


# Comprueba el estado de los servicios.
@app.get("/status")
def status():

    database = comprobar_postgresql()
    cache = comprobar_redis()
    storage = comprobar_minio()

    # PostgreSQL es necesario para servir los jugadores.
    codigo = 200 if database == "connected" else 503

    return jsonify({
        "web": "connected",
        "database": database,
        "cache": cache,
        "storage": storage,
        "environment": ENTORNO,
        "instance": INSTANCIA
    }), codigo


# ==================================================
# CONSULTA DE JUGADORES
# ==================================================

@app.get("/players")
def jugadores():

    try:
        with conectar_postgresql() as conexion:

            resultado = conexion.execute("""
                SELECT
                    p.id,
                    p.name,
                    p.position,
                    p.element,
                    p.best_move_1,
                    p.best_move_2,
                    p.image_path,
                    t.name AS team
                FROM players p
                JOIN teams t ON p.team_id = t.id
                ORDER BY t.id, p.id
            """).fetchall()

        return jsonify({"players": resultado})

    except psycopg.Error:
        app.logger.error("PostgreSQL no disponible")

        return jsonify({
            "error": "database unavailable"
        }), 503


# ==================================================
# CONSULTA DE EQUIPOS Y CACHE
# ==================================================

@app.get("/teams")
def equipos():

    inicio_consulta = time.perf_counter()
    cache = conectar_redis()

    estado_cache = "MISS" if cache is not None else "DISABLED"

    # En producción intentamos consultar Redis primero.
    if cache is not None:
        try:
            almacenado = cache.get("teams")

            if almacenado:
                return jsonify({
                    "teams": json.loads(almacenado),
                    "source": "cache",
                    "cache": "HIT",
                    "load_time_ms": round(
                        (time.perf_counter() - inicio_consulta) * 1000, 2
                    )
                })

        except (redis.RedisError, ValueError):
            app.logger.warning("Redis no disponible o caché inválida")
            estado_cache = "UNAVAILABLE"

    # Si no existe caché, consultar PostgreSQL.
    try:
        with conectar_postgresql() as conexion:

            resultado = conexion.execute("""
                SELECT id, name, category, school_or_country
                FROM teams
                ORDER BY id
            """).fetchall()

    except psycopg.Error:
        app.logger.error("Error consultando equipos")

        return jsonify({
            "error": "database unavailable"
        }), 503

    # Guardar los equipos durante 60 segundos en producción.
    if cache is not None:
        try:
            cache.setex(
                "teams",
                TIEMPO_CACHE,
                json.dumps(resultado)
            )

        except redis.RedisError:
            app.logger.warning("Error guardando la caché")
            estado_cache = "UNAVAILABLE"

    return jsonify({
        "teams": resultado,
        "source": "database",
        "cache": estado_cache,
        "load_time_ms": round(
            (time.perf_counter() - inicio_consulta) * 1000, 2
        )
    })


# ==================================================
# ALMACENAMIENTO COMPARTIDO MINIO
# ==================================================

def obtener_archivo(nombre):

    try:
        cliente = conectar_minio()
        respuesta = cliente.get_object(BUCKET, nombre)

        try:
            contenido = respuesta.read()

        finally:
            respuesta.close()
            respuesta.release_conn()

        tipo = mimetypes.guess_type(nombre)[0]

        return Response(
            contenido,
            mimetype=tipo or "application/octet-stream",
            headers={
                "X-Storage": "MinIO",
                "X-Instance": INSTANCIA,
                "Cache-Control": "no-store"
            }
        )

    except S3Error as error:

        if error.code == "NoSuchKey":
            return jsonify({"error": "Archivo no encontrado"}), 404

        app.logger.error("Error MinIO: %s", error.code)

        return jsonify({"storage": "disconnected"}), 503

    except Exception:
        app.logger.error("MinIO no disponible")

        return jsonify({"storage": "disconnected"}), 503


# Recuperar imágenes de jugadores y equipos.
@app.get("/static/images/<path:nombre>")
def imagen(nombre):

    if ".." in nombre.split("/"):
        return jsonify({"error": "Ruta incorrecta"}), 400

    return obtener_archivo("images/" + nombre)


# Recuperar el archivo de demostración.
@app.get("/storage/prueba.txt")
def archivo_prueba():
    return obtener_archivo("prueba.txt")
