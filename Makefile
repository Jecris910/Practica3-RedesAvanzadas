.DEFAULT_GOAL := help

.PHONY: help clusters cluster-dev cluster-pro status stop-dev stop-pro start-dev start-pro

help:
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
