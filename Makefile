# Atajos para trabajar con este proyecto. `make` (o `make help`) los lista.
# Sin Node 22.23+ en el equipo, todo corre en Docker (NODE_IMAGE).

.DEFAULT_GOAL := help
SHELL := /bin/bash
NODE_IMAGE ?= node:22-bookworm-slim
env ?= production
ref ?= main
NODE := docker run --rm $(if $(shell test -t 0 && test -t 1 && echo yes),-it) -v "$(CURDIR):/w" -w /w -u "$$(id -u):$$(id -g)" -e HOME=/tmp -e SITE_ENV --entrypoint sh $(NODE_IMAGE) -c

##@ Proyecto

install: ## Instala las dependencias (npm ci)
	$(NODE) "npm ci --no-audit --no-fund"

dev: ## Servidor de desarrollo en http://localhost:4321
	docker run --rm $(if $(shell test -t 0 && test -t 1 && echo yes),-it) -v "$(CURDIR):/w" -w /w -u "$$(id -u):$$(id -g)" -e HOME=/tmp -p 127.0.0.1:4321:4321 --entrypoint sh $(NODE_IMAGE) -c "npm run dev"

build: ## Build en dist/ y su comprobación (SITE_ENV=production para el de producción)
	$(NODE) "npm run build && npm run verify"

test: ## Pruebas del manifiesto
	$(NODE) "npm test"

config: ## Muestra el manifiesto (foundry.conf) ya validado
	$(NODE) "node -e 'import(\"./lib/manifest.mjs\").then(m => console.log(m.loadManifest()))'"

##@ Despliegue

server-init: ## Prepara releases/ en el servidor: make server-init env=production
	bin/server-init $(env)

deploy: ## Despliega: make deploy env=production ref=main
	bin/deploy $(env) $(ref)

rollback: ## Vuelve a la release anterior: make rollback env=production
	bin/rollback $(env)

test-vps: ## Prueba de punta a punta contra un VPS falso en Docker
	tests/vps/run.sh

help: ## Esta ayuda
	@awk 'BEGIN {FS = ":.*##"} /^##@/ {printf "\n\033[1m%s\033[0m\n", substr($$0, 5)} /^[a-z-]+:.*##/ {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

.PHONY: install dev build test config server-init deploy rollback test-vps help
