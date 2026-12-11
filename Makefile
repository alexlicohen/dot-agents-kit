.PHONY: verify lint test leak

verify: lint test leak

lint:
	shellcheck install.sh scripts/*.sh test/*.sh
	python3 -m py_compile scripts/memory-trim.py scripts/memory-guard.py

test:
	bash scripts/memory-trim.test.sh
	bash scripts/memory-guard.test.sh
	bash test/agents-status.test.sh
	bash test/install.test.sh

leak:
	bash test/leak-check.sh
