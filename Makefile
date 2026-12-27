.PHONY: check

check: ## the scripts, the compose files, the text and the machines. A lab is started by `docker compose` in its directory
	@common/check.sh
