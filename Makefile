.DEFAULT_GOAL := build

PACKAGE_DIR ?= packages
OUTPUT_DIR ?= public

.PHONY: build check clean fetch

fetch:
	./scripts/fetch-packages.sh "$(PACKAGE_DIR)"

build:
	./scripts/build-repository.sh "$(PACKAGE_DIR)" "$(OUTPUT_DIR)"

check: build
	./scripts/check-repository.sh "$(OUTPUT_DIR)"

clean:
	rm -rf "$(PACKAGE_DIR)" "$(OUTPUT_DIR)"
