.DEFAULT_GOAL := help
.PHONY: release-notes help upgrade init setup env web generate build run test format format-check lint check verify dmg release clean

help:
	@python3 -B scripts/cli_locale.py --help

init:
	@python3 -B scripts/init_product.py

setup:
	@command -v brew >/dev/null 2>&1 || (echo "Homebrew is required: https://brew.sh" >&2; exit 1)
	@./scripts/check-env.sh >/dev/null 2>&1 || brew bundle install --no-upgrade
	@$(MAKE) env
	pre-commit install
	$(MAKE) generate
	@python3 -B scripts/cli_locale.py "Ready. Open Folio.xcodeproj or run make verify."

env:
	./scripts/check-env.sh

web:
	cd Web && npm ci && npm run build
	rm -rf App/Resources/WebBundle
	mkdir -p App/Resources/WebBundle
	cp -R Web/dist/. App/Resources/WebBundle/
	cp -R Web/node_modules/@excalidraw/excalidraw/dist/prod/fonts App/Resources/WebBundle/fonts

generate: web
	xcodegen generate --spec project.yml --quiet

build: generate
	./scripts/xcodebuild.sh build

test: generate
	./scripts/xcodebuild.sh test

run: build
	./scripts/run-local.sh

format:
	swiftformat App Tests scripts

format-check:
	swiftformat App Tests scripts --lint

lint:
	swiftlint lint --strict --quiet --config .swiftlint.yml
	shellcheck scripts/*.sh Resources/*.sh
	actionlint

check:
	python3 -B -m unittest discover -s scripts/tests
	cd Web && npm ci && npm test
	@$(MAKE) env
	@$(MAKE) format-check
	@$(MAKE) lint

verify:
	@$(MAKE) check
	@$(MAKE) build
	@$(MAKE) test

release-notes:
	python3 -B scripts/release_notes.py "$$RELEASE_TAG"

release:
	@if test -n "$$RELEASE_TAG"; then $(MAKE) release-notes; fi
	$(MAKE) verify TEST_FILTER=
	$(MAKE) dmg

dmg: generate
	./scripts/package-dmg.sh

upgrade: generate
	./scripts/xcodebuild.sh local-release
	./scripts/upgrade-local.sh

clean:
	rm -rf Folio.xcodeproj SwiftApp.xcodeproj build App/Resources/WebBundle
