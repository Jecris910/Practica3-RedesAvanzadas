# ==================================================
# PRACTICA 3 - DEMOSTRACION DE PERSISTENCIA MINIO
# ==================================================

import argparse
import base64
import json
import subprocess
from pathlib import Path

from minio import Minio

# Seleccionar entorno.
parser = argparse.ArgumentParser()
parser.add_argument("entorno", choices=["dev", "pro"])
args = parser.parse_args()

entorno = args.entorno
puerto = 9100 if entorno == "dev" else 9200
bucket = "practica3-static"

kubectl = [
    "kubectl",
    "--context", f"k3d-practica3-{entorno}",
    "-n", f"practica3-{entorno}"
]


# Ejecutar comandos de Kubernetes.
def ejecutar(*comando):
    return subprocess.check_output(
        kubectl + list(comando),
        text=True
    ).strip()


# Recuperar credenciales desde Kubernetes Secrets.
secret = json.loads(
    ejecutar("get", "secret", "minio-secret", "-o", "json")
)["data"]

usuario = base64.b64decode(secret["username"]).decode()
password = base64.b64decode(secret["password"]).decode()


# Obtener el identificador real del pod.
def obtener_pod():
    return ejecutar(
        "get", "pods", "-l", "app=minio",
        "-o", "jsonpath={.items[0].metadata.uid}"
    )


# Obtener el volumen asociado a MinIO.
def obtener_volumen():
    return ejecutar(
        "get", "pvc", "minio-datos",
        "-o", "jsonpath={.spec.volumeName}"
    )


# Consultar los archivos sin modificar el almacenamiento.
def comprobar_archivos():

    conexion = subprocess.Popen(
        kubectl + [
            "port-forward",
            "--address", "127.0.0.1",
            "service/minio",
            f"{puerto}:9000"
        ],
        stdout=subprocess.PIPE,
        text=True
    )

    try:
        # Esperar a que se establezca la conexión.
        mensaje = conexion.stdout.readline()

        if "Forwarding from" not in mensaje:
            raise RuntimeError("Error conectando con MinIO")

        cliente = Minio(
            f"127.0.0.1:{puerto}",
            access_key=usuario,
            secret_key=password,
            secure=False
        )

        # Recuperar los objetos almacenados.
        objetos = {
            objeto.object_name: objeto.etag
            for objeto in cliente.list_objects(
                bucket, recursive=True
            )
        }

        print(f"Bucket: {bucket}")
        print(f"Objetos almacenados: {len(objetos)}")

        # Leer el archivo de demostración.
        respuesta = cliente.get_object(bucket, "prueba.txt")

        try:
            contenido = respuesta.read()
        finally:
            respuesta.close()
            respuesta.release_conn()

        print("\nContenido de prueba.txt:")
        print(contenido.decode())

        if contenido != Path("storage/prueba.txt").read_bytes():
            raise RuntimeError("Contenido incorrecto")

        return objetos

    finally:
        conexion.terminate()
        conexion.wait()


print("==========================================")
print(f" DEMOSTRACION MINIO - {entorno.upper()}")
print("==========================================")

# Estado inicial.
pod_anterior = obtener_pod()
volumen_anterior = obtener_volumen()

if not pod_anterior or not volumen_anterior:
    raise RuntimeError("Pod o volumen no disponible")

print("Pod inicial:", pod_anterior)
print("Volumen inicial:", volumen_anterior)

archivos_antes = comprobar_archivos()

input("\nPulsa ENTER para sustituir el pod de MinIO...")

# Kubernetes sustituye el pod conservando el PVC.
print("\nReiniciando el Deployment de MinIO...")

subprocess.run(
    kubectl + ["rollout", "restart", "deployment/minio"],
    check=True
)

print("Esperando recuperación automática...")

subprocess.run(
    kubectl + [
        "rollout", "status",
        "deployment/minio", "--timeout=240s"
    ],
    check=True
)

input("\nPulsa ENTER para comprobar la persistencia...")

# Comprobar el nuevo pod y el volumen utilizado.
pod_actual = obtener_pod()
volumen_actual = obtener_volumen()

print("Pod anterior:", pod_anterior)
print("Pod actual:", pod_actual)

print("Volumen anterior:", volumen_anterior)
print("Volumen actual:", volumen_actual)

if not pod_actual or pod_anterior == pod_actual:
    raise RuntimeError("El pod no ha sido sustituido")

if volumen_anterior != volumen_actual:
    raise RuntimeError("El volumen ha cambiado")

# Verificar que se mantienen los mismos objetos.
archivos_despues = comprobar_archivos()

if archivos_antes != archivos_despues:
    raise RuntimeError("Los objetos han cambiado")

print("==========================================")
print(" PERSISTENCIA DE MINIO COMPROBADA")
print("==========================================")
print("Nuevo pod creado automáticamente.")
print("Mismo volumen persistente.")
print("Archivos conservados correctamente.")
