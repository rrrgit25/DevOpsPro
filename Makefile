.DEFAULT_GOAL := help
SHELL := /bin/bash
IMAGE ?= devopspro:local
CHART := deploy/helm/devopspro

.PHONY: help install lint test scan build up down kind-up kind-down helm-template tf-validate ci

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-15s\033[0m %s\n",$$1,$$2}'

install: ## Create venv and install dev dependencies + pre-commit hooks
	cd app && python -m venv .venv && .venv/bin/pip install -e ".[dev]"
	pre-commit install

lint: ## Lint & type-check the app
	cd app && ruff check . && ruff format --check . && mypy src && bandit -q -r src

test: ## Run unit tests with coverage
	cd app && pytest

build: ## Build the container image
	docker build -t $(IMAGE) --build-arg VERSION=local --build-arg GIT_SHA=$$(git rev-parse --short HEAD 2>/dev/null || echo none) app

scan: build ## Scan image and IaC with Trivy
	trivy image --severity HIGH,CRITICAL --ignore-unfixed $(IMAGE)
	trivy config --severity HIGH,CRITICAL .

up: ## Start local stack (app + Prometheus + Grafana)
	docker compose up --build -d

down: ## Stop local stack
	docker compose down -v

kind-up: build ## Create a local kind cluster and deploy the chart
	./scripts/kind-up.sh $(IMAGE)

kind-down: ## Delete the local kind cluster
	kind delete cluster --name devopspro

helm-template: ## Render the chart for every environment
	@for e in deploy/environments/*; do echo "--- $$e"; helm lint $(CHART) -f $$e/values.yaml; done

tf-validate: ## fmt + validate all Terraform roots
	terraform fmt -check -recursive infra/terraform
	@for d in infra/terraform/hcp infra/terraform/platform/* infra/terraform/environments/*; do \
	  terraform -chdir=$$d init -backend=false -input=false >/dev/null && terraform -chdir=$$d validate; done

ci: lint test helm-template tf-validate ## Run the CI checks locally
