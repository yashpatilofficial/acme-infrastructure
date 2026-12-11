SHELL := /bin/bash

TARGET      ?= floci
FLOCI_IMAGE ?= floci/floci:2.6.0
CLUSTER     ?= acme-dev
STACKS      := accounts/management accounts/shared envs/dev/platform envs/dev/apps envs/dev/alarms
REVERSED    := envs/dev/alarms envs/dev/apps envs/dev/platform accounts/shared accounts/management
TFVARS      := $(CURDIR)/targets/$(TARGET).tfvars

ifeq ($(TARGET),floci)
export AWS_ENDPOINT_URL := http://localhost:4566
export AWS_ACCESS_KEY_ID ?= 333333333333
export AWS_SECRET_ACCESS_KEY ?= test
export AWS_DEFAULT_REGION ?= us-east-1
endif

.PHONY: help floci-up floci-down bootstrap init plan apply destroy apply-all destroy-all \
        cluster-up cluster-down up down resume rebuild fmt validate lint ci-apply ci-verify ci-destroy

help:
	@echo "make up              Floci + bootstrap + all stacks + k3d cluster"
	@echo "make plan|apply STACK=envs/dev/platform [TARGET=floci|aws]"
	@echo "make apply-all | destroy-all | rebuild (timed DR drill) | down"
	@echo "make resume          after a Docker restart: Floci, MSK and k3d back with their data"

# ---------- local AWS (Floci) ----------
# Floci writes its state to the acme-floci-data volume, so a Docker restart keeps
# Terraform state, secrets and S3 objects. `make down` is the only thing that wipes it.
FLOCI_VOLUME ?= acme-floci-data

floci-up:
	@docker network inspect acme >/dev/null 2>&1 || docker network create acme >/dev/null
	@if docker ps -a --format '{{.Names}}' | grep -qx floci; then docker start floci >/dev/null; \
	else docker run -d --name floci --network acme -u root --restart unless-stopped \
	  -p 4566:4566 -p 7001-7010:7001-7010 -v /var/run/docker.sock:/var/run/docker.sock \
	  -v $(FLOCI_VOLUME):/app/data -e FLOCI_STORAGE_MODE=persistent -e FLOCI_STORAGE_PERSISTENT_PATH=/app/data \
	  -e FLOCI_HOSTNAME=floci -e FLOCI_SERVICES_DOCKER_NETWORK=acme -e FLOCI_SERVICES_EKS_MOCK=true \
	  $(FLOCI_IMAGE) >/dev/null; fi
	@until curl -sf http://localhost:4566/_floci/health >/dev/null; do sleep 2; done
	@echo "Floci ready on :4566"

# Removes Floci, the service containers it started and their data volumes.
floci-down:
	@vols=$$(docker ps -aq --filter name=floci-aws- | xargs docker inspect -f '{{range .Mounts}}{{if eq .Type "volume"}}{{.Name}} {{end}}{{end}}' 2>/dev/null); \
	docker ps -aq --filter name=floci | xargs docker rm -f >/dev/null 2>&1; \
	for v in $$vols $(FLOCI_VOLUME); do docker volume rm $$v >/dev/null 2>&1 || true; done
	@echo "Floci, its service containers and their data removed"

# ---------- Terraform ----------
bootstrap:
	cd bootstrap && terraform init -input=false >/dev/null && \
	  terraform apply -auto-approve -input=false -var-file=$(TFVARS)

init:
	@test -n "$(STACK)" || (echo "STACK is required" && exit 1)
	@cd $(STACK) && terraform init -input=false -reconfigure \
	  -backend-config=$(CURDIR)/backends/$(TARGET).hcl -backend-config=key=$(STACK)/terraform.tfstate >/dev/null

plan: init
	cd $(STACK) && terraform plan -input=false -var-file=$(TFVARS)

apply: init
	cd $(STACK) && terraform apply -auto-approve -input=false -var-file=$(TFVARS)

destroy: init
	cd $(STACK) && terraform destroy -auto-approve -input=false -var-file=$(TFVARS)

apply-all:
	@set -e; for s in $(STACKS); do echo "=== apply $$s"; $(MAKE) --no-print-directory apply STACK=$$s; done

destroy-all:
	@set -e; for s in $(REVERSED); do echo "=== destroy $$s"; $(MAKE) --no-print-directory destroy STACK=$$s; done

# ---------- Kubernetes (k3d on the same Docker network as Floci) ----------
cluster-up:
	./scripts/cluster-up.sh $(CLUSTER)

# After a Docker restart: everything comes back with its data, in about a minute.
resume:
	./scripts/resume.sh $(CLUSTER)

cluster-down:
	k3d cluster delete $(CLUSTER)

# ---------- whole environment ----------
up: floci-up bootstrap apply-all cluster-up

down:
	-k3d cluster delete $(CLUSTER)
	$(MAKE) --no-print-directory floci-down
	@cd bootstrap && find . -maxdepth 1 -name 'terraform.tfstate*' -delete

# DR drill: throw everything away and rebuild from Git, timed.
rebuild:
	@start=$$(date +%s); \
	$(MAKE) --no-print-directory down && $(MAKE) --no-print-directory up && \
	echo "infrastructure rebuilt in $$(( $$(date +%s) - start ))s"

# ---------- quality ----------
fmt:
	terraform fmt -recursive

validate:
	@set -e; for s in bootstrap $(STACKS); do echo "== $$s"; (cd $$s && terraform init -backend=false -input=false >/dev/null && terraform validate -no-color); done

lint:
	@set -e; for s in bootstrap $(STACKS); do echo "== $$s"; (cd $$s && tflint --config $(CURDIR)/.tflint.hcl); done
	docker run --rm -v "$(CURDIR)":/tf -w /tf bridgecrew/checkov:3.4.14 -d . --framework terraform --quiet --compact --config-file .checkov.yml

# ---------- CI gate (floci-integration workflow) ----------
ci-apply: bootstrap apply-all

ci-verify:
	./scripts/verify.sh

ci-destroy: destroy-all
