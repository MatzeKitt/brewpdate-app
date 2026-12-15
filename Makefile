PROJECT := Brewpdate.xcodeproj
SCHEME  := Brewpdate
PACKAGE := Packages/BrewpdateKit
DERIVED := build/DerivedData
APP     := $(DERIVED)/Build/Products/Debug/Brewpdate.app

.DEFAULT_GOAL := help

.PHONY: help
help:
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-11s\033[0m %s\n", $$1, $$2}'

.PHONY: generate
generate: ## Regenerate the Xcode project from project.yml
	xcodegen generate

$(PROJECT): project.yml
	xcodegen generate

.PHONY: test
test: ## Run the package tests
	swift test --package-path $(PACKAGE)

.PHONY: build
build: $(PROJECT) ## Build the app
	xcodebuild -project $(PROJECT) -scheme $(SCHEME) -configuration Debug \
		-destination 'platform=macOS' -derivedDataPath $(DERIVED) build

.PHONY: run
run: build ## Build and relaunch the app
	@pkill -x Brewpdate && while pgrep -x Brewpdate > /dev/null; do sleep 0.2; done || true
	open $(APP)

.PHONY: demo
demo: build ## Relaunch the app with made-up updates and services (Tools/fake-brew)
	@pkill -x Brewpdate && while pgrep -x Brewpdate > /dev/null; do sleep 0.2; done || true
	rm -rf "$${TMPDIR:-/tmp}/brewpdate-fake-brew"
	open --env BREWPDATE_BREW="$(CURDIR)/Tools/fake-brew" $(APP)

.PHONY: screenshots
screenshots: build ## Take the README's screenshots, in English and with made-up data
	Tools/screenshots $(APP) .github/assets

.PHONY: check
check: test build ## Everything CI would run

.PHONY: clean
clean: ## Remove build products and the generated project
	rm -rf build $(PROJECT) $(PACKAGE)/.build
