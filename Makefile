# The module's gates (CLAUDE.md, gate 1). OpenTofu 1.13 or later: TOFU names it.
TOFU ?= tofu
# The installer digest the tests' seeds name (tests/*.tftest.hcl's `installer`).
TEST_DIGEST := 1111111111111111111111111111111111111111111111111111111111111111
TEST_CACHE := $(CURDIR)/.terraform/test-cache
# An OpenTofu CLI configuration (TF_CLI_CONFIG_FILE), e.g. a filesystem mirror holding a provider
# not released yet. Empty: OpenTofu's own.
TOFU_CLI_CONFIG ?=
ifneq ($(TOFU_CLI_CONFIG),)
export TF_CLI_CONFIG_FILE := $(abspath $(TOFU_CLI_CONFIG))
endif

.PHONY: check fmt test validate steps stack-sync package push

check: fmt test validate steps ## every gate CI runs (stack-sync aside: it needs a Stowage checkout)

fmt: ## tofu fmt, checked
	$(TOFU) fmt -check -recursive

# modules/truenas's stop step runs at the tests' destroys for real, finding the release's
# installer where the provider caches it: XDG_CACHE_HOME is a cache holding tests/fixtures/fake-stow
# as the tests' installer. stop.sh reads XDG_CACHE_HOME on Linux alone.
test: ## tofu test, offline with mocked providers
	@[ "$$(uname -s)" = Linux ] || { echo "make test: Linux alone (the stop step's cache is XDG_CACHE_HOME there)" >&2; exit 1; }
	mkdir -p $(TEST_CACHE)/terraform-provider-stowage/installers/$(TEST_DIGEST)/linux-amd64
	cp tests/fixtures/fake-stow $(TEST_CACHE)/terraform-provider-stowage/installers/$(TEST_DIGEST)/linux-amd64/ex-stow
	$(TOFU) init -input=false
	XDG_CACHE_HOME=$(TEST_CACHE) $(TOFU) test

# On a copy of the tree under .terraform/ (the modules' relative sources kept), so that init never
# changes a tracked lock file; the copy's own .terraform directories stay between runs.
VALIDATE_DIR := $(CURDIR)/.terraform/validate
validate: ## each example's init and validate, on a copy
	mkdir -p $(VALIDATE_DIR)
	rsync -a --delete --exclude .git --exclude .terraform ./ $(VALIDATE_DIR)/
	for e in examples/*/; do $(TOFU) -chdir=$(VALIDATE_DIR)/$$e init -input=false -backend=false && $(TOFU) -chdir=$(VALIDATE_DIR)/$$e validate || exit 1; done

steps: ## the modules' shell steps (modules/truenas, modules/vsphere), run for real (xorriso, perl)
	sh tests/steps.sh

stack-sync: ## README's stack block and docs/img/stack.svg against a Stowage checkout (STOWAGE_DIR, default ../stowage; a relative one is relative to this repository under make)
	sh tests/stack-sync.sh

# The module package's tree: what a deployment uses (the core, modules/, the README, licence and
# changelog) as HEAD holds it (git archive: nothing untracked or ignored, no uncommitted edit),
# never tests/, examples/, docs/ or the repository's tooling. A tree with an uncommitted change or
# an untracked file under those paths is refused: the package is a commit's.
PACKAGE_DIR := $(CURDIR)/.terraform/package
PACKAGE_FILES := main.tf variables.tf outputs.tf versions.tf modules README.md LICENSE CHANGELOG.md
package: ## the module package's tree, from HEAD, under .terraform/package
	@git diff --quiet HEAD -- $(PACKAGE_FILES) && [ -z "$$(git ls-files --others --exclude-standard -- $(PACKAGE_FILES))" ] || \
		{ echo "make package: commit or remove the changes under $(PACKAGE_FILES) first: the package is HEAD's" >&2; exit 1; }
	rm -rf $(PACKAGE_DIR)
	mkdir -p $(PACKAGE_DIR)
	git archive HEAD -- $(PACKAGE_FILES) | tar -x -C $(PACKAGE_DIR)

# Pushed by Stowage's own packer (stowage opentofu push: the zip `ship` vendors), under the tag
# given; it prints the package's reference by digest. STOWAGE names the stowage binary.
STOWAGE ?= stowage
push: package ## REPO=<host>/<repository> TAG=<version>: push the package (docker login first)
	@[ -n "$(REPO)" ] && [ -n "$(TAG)" ] || { echo "make push: give REPO=<host>/<repository> and TAG=<version>" >&2; exit 1; }
	$(STOWAGE) opentofu push $(PACKAGE_DIR) $(REPO):$(TAG)
