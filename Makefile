# Copyright (c) 2026 Kayode Okosi. Licensed under the MIT License - see LICENSE.
.PHONY: up down logs test eval seed swarm-deploy
up:
	docker compose up -d --build
down:
	docker compose down
logs:
	docker compose logs -f app
test:
	python -m pytest -q
seed:
	python ingest/load_docs.py --api http://localhost:8000 --token $$DOCS_TOKEN
eval:
	python eval/run_eval.py --api http://localhost:8000
swarm-deploy:
	./scripts/deploy-swarm.sh
