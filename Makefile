.DEFAULT_GOAL := help

.PHONY: help clusters cluster-dev cluster-pro status stop-dev stop-pro start-dev start-pro

help:
	@echo "make ingress     - Configurar acceso web DEV y PRO"
	@echo "make ingress-dev - Configurar acceso web DEV"
	@echo "make ingress-pro - Configurar acceso web PRO"
	@echo "make demo-ha     - Demostrar alta disponibilidad"
	@echo "make demo-ha-dev - Alta disponibilidad DEV"
	@echo "make demo-ha-pro - Alta disponibilidad PRO"
	@echo "make test-flask     - Comprobar Flask en ambos entornos"
	@echo "make test-flask-dev - Comprobar Flask en DEV"
	@echo "make test-flask-pro - Comprobar Flask en PRO"
	@echo "make build-flask - Construir imagen de Flask"
	@echo "make flask       - Desplegar Flask en ambos entornos"
	@echo "make flask-dev   - Desplegar Flask DEV"
	@echo "make flask-pro   - Desplegar Flask PRO"
	@echo "make demo-minio     - Demostracion de MinIO"
	@echo "make demo-minio-dev - Persistencia MinIO DEV"
	@echo "make demo-minio-pro - Persistencia MinIO PRO"
	@echo "make setup-minio    - Instalar dependencias de MinIO"
	@echo "make init-minio     - Inicializar ambos almacenamientos"
	@echo "make init-minio-dev - Inicializar MinIO DEV"
	@echo "make init-minio-pro - Inicializar MinIO PRO"
	@echo "make minio        - Desplegar MinIO en ambos entornos"
	@echo "make minio-dev    - Desplegar MinIO DEV"
	@echo "make minio-pro    - Desplegar MinIO PRO"
	@echo "make redis        - Desplegar Redis en PRO"
	@echo "make test-redis   - Comprobar funcionamiento de Redis"
	@echo "make test-instalacion-db - Verificar PostgreSQL desde cero"
	@echo "make demo-persistencia     - Demostracion de persistencia"
	@echo "make demo-persistencia-dev - Demostracion en DEV"
	@echo "make demo-persistencia-pro - Demostracion en PRO"
	@echo "make db           - Desplegar ambas bases de datos"
	@echo "make db-dev       - Desplegar PostgreSQL DEV"
	@echo "make db-pro       - Desplegar PostgreSQL PRO"
	@echo "make test-db      - Comprobar ambas bases de datos"
	@echo "make test-db-dev  - Comprobar PostgreSQL DEV"
	@echo "make test-db-pro  - Comprobar PostgreSQL PRO"
	@echo "make namespaces   - Crear namespaces DEV y PRO"
	@echo "make clusters     - Crear ambos clusters"
	@echo "make cluster-dev  - Crear cluster DEV"
	@echo "make cluster-pro  - Crear cluster PRO"
	@echo "make status       - Consultar estado"
	@echo "make stop-dev     - Detener DEV"
	@echo "make stop-pro     - Detener PRO"
	@echo "make start-dev    - Arrancar DEV"
	@echo "make start-pro    - Arrancar PRO"

clusters: cluster-dev cluster-pro

cluster-dev:
	k3d cluster create practica3-dev \
		--servers 1 --agents 0 \
		-p "127.0.0.1:8081:80@loadbalancer" \
		--k3s-arg "--secrets-encryption@server:0" \
		--wait

cluster-pro:
	k3d cluster create practica3-pro \
		--servers 1 --agents 0 \
		-p "127.0.0.1:8082:80@loadbalancer" \
		--k3s-arg "--secrets-encryption@server:0" \
		--wait

status:
	k3d cluster list
	kubectl --context k3d-practica3-dev get nodes
	kubectl --context k3d-practica3-pro get nodes

stop-dev:
	k3d cluster stop practica3-dev

stop-pro:
	k3d cluster stop practica3-pro

start-dev:
	k3d cluster start practica3-dev

start-pro:
	k3d cluster start practica3-pro

.PHONY: namespaces

namespaces:
	kubectl --context k3d-practica3-dev apply -f k8s/dev/namespace.yaml
	kubectl --context k3d-practica3-pro apply -f k8s/pro/namespace.yaml

# ==================================================
# POSTGRESQL - DESPLIEGUE Y COMPROBACIONES
# ==================================================

.PHONY: db db-dev db-pro test-db test-db-dev test-db-pro

# Desplegar ambas bases de datos.
db: db-dev db-pro

# Desplegar PostgreSQL en desarrollo.
db-dev:
	bash scripts/desplegar-postgresql.sh dev

# Desplegar PostgreSQL en producción.
db-pro:
	bash scripts/desplegar-postgresql.sh pro

# Comprobar ambas bases de datos.
test-db: test-db-dev test-db-pro

# Comprobar PostgreSQL en desarrollo.
test-db-dev:
	bash scripts/test-postgresql.sh dev

# Comprobar PostgreSQL en producción.
test-db-pro:
	bash scripts/test-postgresql.sh pro

# ==================================================
# DEMOSTRACION INTERACTIVA DE PERSISTENCIA
# ==================================================

.PHONY: demo-persistencia demo-persistencia-dev demo-persistencia-pro

# Demostración por defecto en desarrollo.
demo-persistencia: demo-persistencia-dev

# Demostración en desarrollo.
demo-persistencia-dev:
	bash scripts/demo-persistencia.sh dev

# Demostración en producción.
demo-persistencia-pro:
	bash scripts/demo-persistencia.sh pro

# ==================================================
# PRUEBA DE INSTALACION LIMPIA DE POSTGRESQL
# ==================================================

.PHONY: test-instalacion-db

test-instalacion-db:
	bash scripts/test-instalacion-postgresql.sh

# ==================================================
# REDIS - EXCLUSIVAMENTE EN PRODUCCION
# ==================================================

.PHONY: redis test-redis

# Desplegar la caché de producción.
redis:
	bash scripts/desplegar-redis.sh

# Comprobar el funcionamiento de Redis.
test-redis:
	bash scripts/test-redis.sh

# ==================================================
# MINIO - ALMACENAMIENTO DE OBJETOS
# ==================================================

.PHONY: minio minio-dev minio-pro

# Desplegar MinIO en ambos entornos.
minio: minio-dev minio-pro

# MinIO de desarrollo.
minio-dev:
	bash scripts/desplegar-minio.sh dev

# MinIO de producción.
minio-pro:
	bash scripts/desplegar-minio.sh pro

# ==================================================
# MINIO - INSTALACION E INICIALIZACION
# ==================================================

.PHONY: setup-minio init-minio init-minio-dev init-minio-pro

# Preparar las dependencias fuera de la carpeta VMware.
setup-minio:
	python3 -m venv "$(HOME)/.venvs/practica3"
	"$(HOME)/.venvs/practica3/bin/python" -m pip install -r scripts/requirements-minio.txt

# Inicializar ambos entornos.
init-minio: init-minio-dev init-minio-pro

# Inicializar almacenamiento de desarrollo.
init-minio-dev:
	bash scripts/inicializar-minio.sh dev

# Inicializar almacenamiento de producción.
init-minio-pro:
	bash scripts/inicializar-minio.sh pro

# ==================================================
# DEMOSTRACION INTERACTIVA DE MINIO
# ==================================================

.PHONY: demo-minio demo-minio-dev demo-minio-pro

demo-minio: demo-minio-dev

# Demostración en desarrollo.
demo-minio-dev:
	"$(HOME)/.venvs/practica3/bin/python" scripts/demo-minio.py dev

# Demostración en producción.
demo-minio-pro:
	"$(HOME)/.venvs/practica3/bin/python" scripts/demo-minio.py pro

# ==================================================
# FLASK - CONSTRUCCION Y DESPLIEGUE
# ==================================================

.PHONY: build-flask flask flask-dev flask-pro

# Construir una imagen compatible con la VM.
build-flask:
	docker build --platform linux/amd64 --provenance=false -t practica3-flask:v1 ./app

# Desplegar ambos entornos.
flask: flask-dev flask-pro

# Desplegar desarrollo.
flask-dev: build-flask
	bash scripts/desplegar-flask.sh dev

# Desplegar producción.
flask-pro: build-flask
	bash scripts/desplegar-flask.sh pro

# ==================================================
# FLASK - PRUEBAS DE INTEGRACION
# ==================================================

.PHONY: test-flask test-flask-dev test-flask-pro

# Comprobar ambos entornos.
test-flask: test-flask-dev test-flask-pro

# Comprobar las réplicas de desarrollo.
test-flask-dev:
	bash scripts/test-flask.sh dev

# Comprobar las réplicas de producción.
test-flask-pro:
	bash scripts/test-flask.sh pro

# ==================================================
# DEMOSTRACION DE ALTA DISPONIBILIDAD
# ==================================================

.PHONY: demo-ha demo-ha-dev demo-ha-pro

# Demostración por defecto en producción.
demo-ha: demo-ha-pro

# Alta disponibilidad en desarrollo.
demo-ha-dev:
	bash scripts/demo-ha.sh dev

# Alta disponibilidad en producción.
demo-ha-pro:
	bash scripts/demo-ha.sh pro

# ==================================================
# INGRESS - ACCESO WEB EXTERNO
# ==================================================

.PHONY: ingress ingress-dev ingress-pro

# Configurar el acceso web de ambos entornos.
ingress: ingress-dev ingress-pro

# Acceso web de desarrollo.
ingress-dev:
	kubectl --context k3d-practica3-dev apply -f k8s/dev/ingress.yaml

# Acceso web de producción.
ingress-pro:
	kubectl --context k3d-practica3-pro apply -f k8s/pro/ingress.yaml
