# ==================================================
# PRACTICA 3 - INICIALIZACION DE MINIO
# ==================================================

import argparse
import base64
import json
import mimetypes
import subprocess
from pathlib import Path

from minio import Minio

# Seleccionar entorno y puerto.
parser = argparse.ArgumentParser()
parser.add_argument("entorno", choices=["dev", "pro"])
parser.add_argument("puerto", type=int)
args = parser.parse_args()

contexto = f"k3d-practica3-{args.entorno}"
namespace = f"practica3-{args.entorno}"

# Recuperar credenciales desde Kubernetes Secrets.
resultado = subprocess.check_output([
    "kubectl",
    "--context", contexto,
    "-n", namespace,
    "get", "secret", "minio-secret",
    "-o", "json"
])

credenciales = json.loads(resultado)["data"]

usuario = base64.b64decode(credenciales["username"]).decode()
password = base64.b64decode(credenciales["password"]).decode()

# Conectar con el servidor MinIO.
cliente = Minio(
    f"127.0.0.1:{args.puerto}",
    access_key=usuario,
    secret_key=password,
    secure=False
)

bucket = "practica3-static"

# Crear el bucket si todavía no existe.
if not cliente.bucket_exists(bucket):
    cliente.make_bucket(bucket)
    print(f"Bucket creado: {bucket}")
else:
    print(f"Bucket existente: {bucket}")

# Obtener las imágenes de jugadores y equipos.
directorio = Path("app/static/images")

archivos = [
    archivo for archivo in directorio.rglob("*")
    if archivo.is_file()
]

if not archivos:
    raise RuntimeError("No se encontraron imágenes")

# Subir las imágenes conservando sus rutas originales.
for archivo in sorted(archivos):

    nombre = archivo.relative_to("app/static").as_posix()
    tipo = mimetypes.guess_type(archivo.name)[0]

    cliente.fput_object(
        bucket,
        nombre,
        str(archivo),
        content_type=tipo or "application/octet-stream"
    )

print(f"Imágenes almacenadas: {len(archivos)}")

# Subir el archivo de demostración.
cliente.fput_object(
    bucket,
    "prueba.txt",
    "storage/prueba.txt",
    content_type="text/plain"
)

print("Archivo prueba.txt almacenado.")

# Comprobar la lectura del archivo.
respuesta = cliente.get_object(bucket, "prueba.txt")

try:
    contenido = respuesta.read()
finally:
    respuesta.close()
    respuesta.release_conn()

if contenido != Path("storage/prueba.txt").read_bytes():
    raise RuntimeError("Contenido incorrecto")

print("Lectura de prueba.txt correcta.")

# Verificar que todas las imágenes están disponibles.
objetos = {
    objeto.object_name
    for objeto in cliente.list_objects(bucket, recursive=True)
}

esperados = {
    archivo.relative_to("app/static").as_posix()
    for archivo in archivos
}

if not esperados.issubset(objetos):
    raise RuntimeError("Faltan imágenes en MinIO")

print(f"Total de objetos: {len(objetos)}")
print(f"MinIO inicializado correctamente en {args.entorno}")
