SHELL := /bin/bash

.PHONY: help lint load-grafana

help: ## Show targets
	@grep -E '^[a-z-]+:.*##' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-12s %s\n", $$1, $$2}'

lint: ## yamllint + the rules and dashboards (promtool check and test, dashboard JSON checks)
	yamllint .
	scripts/check-monitoring.sh

load-grafana: ## Publish to Grafana Cloud (tokens from the environment), e.g. make load-grafana ARGS=--dry-run
	scripts/load-grafana.sh $(ARGS)
