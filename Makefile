export

# =====================================================================================
# ondewo-proto-compiler - Makefile
#
# Single entry point for building the per-language proto-compiler docker images and for
# cutting a release. There is no long-running app here: each target either builds one of
# the language images (see `build*`) or drives a step of the release automation.
#
# Quick start:
#   make help                 # list every documented target
#   make makefile_chapters    # list the section headers below
#   make build                # build all eleven compiler images
#   make build_<lang>         # build a single image: angular | python | js | nodejs | typescript |
#                             #                       php | go | rust | cpp | java | csharp
#   make test                 # shellcheck gate + bats suite (no Docker required)
#
# Versioning: ONDEWO_PROTO_COMPILER_VERSION (below) is the single source of truth and MUST
# match the ONDEWO API in major and minor version. The release targets propagate it into
# every package.json, into the ARG lines of each Dockerfile (see DOCKERFILES/DOCKERFILE_ARGS)
# and into the rust/go manifests - never edit any of those by hand.
#
# Overriding variables: pass on the command line, e.g. `make build NODE_VERSION=24.14.0`,
# or export in the environment. Credentials (GITHUB_GH_TOKEN, PYPI_*) are only ever read at
# runtime and must not be committed.
# =====================================================================================

# ---------------- BEFORE RELEASE ----------------
# 1 - Bump ONDEWO_PROTO_COMPILER_VERSION below (MINOR for a fix/improvement)
# 2 - Add the matching `## Release ONDEWO Proto Compiler <version>` section to RELEASE.md
# 3 - make test               # shellcheck gate + bats suite
# 4 - make check_release_notes  # confirm the GitHub release body will not be empty
# -------------- Release Process Steps (the `release` prerequisite chain) --------------
# `make release` works on the CURRENT branch and pushes NOTHING (since 5.17.0):
# 0 - Pre-flight: release notes present, release branch + tag still free
# 1 - Propagate the version into the Dockerfile ARGs, the package.json files and the
#     rust/go manifests, committing each on the current branch
# 2 - Create the annotated release tag, locally
# -------------- After `make release`: explicit steps, each run on purpose --------------
# 3 - Review the commits and the tag, then push the branch and the tag yourself
# 4 - make build_and_release_to_github_via_docker   # GitHub release, needs GITHUB_GH_TOKEN
# 5 - make release_update_proto_compiler_dependency CLIENT_BRANCH=<branch>
#     commits the compiler bump on CLIENT_BRANCH in a local clone of every client repo and
#     pushes nothing; review and push each clone yourself

########################################################
# 		Variables
########################################################

# Single source of truth for the release version. MUST match the ONDEWO API in major and
# minor version. Propagated into all package.json + Dockerfile ARGs by the release targets.
ONDEWO_PROTO_COMPILER_VERSION=5.17.0

# Toolchain versions baked into the docker images via each Dockerfile's ARG lines.
# Change here and run the release targets so every image stays in sync.
PYTHON_VERSION=3.12
NODE_VERSION=24.22.3
PROTOC_VERSION=35.1
GRPC_WEB_VERSION=2.1.1

# --- js, typescript (installed with npm -g; pinned exactly)
PROTOC_GEN_JS_VERSION=4.0.3
WEBPACK_VERSION=5.112.2
WEBPACK_CLI_VERSION=7.3.1

# Pins of hand-maintained manifests. No release target writes them and no Dockerfile ARG carries
# them: tests/check-version-pins.sh (part of `make test`) fails when a manifest disagrees with
# them. Change the manifest and the line here together.
# --- python (python/requirements.txt; grpcio-tools stamps its version into every _pb2_grpc.py)
PYTHON_GRPCIO_VERSION=1.85.1
PYTHON_PROTOBUF_VERSION=7.36.2
PYTHON_MYPY_PROTOBUF_VERSION=5.1.0
# --- rust (rust/image-data/default-lib-files/{Cargo,prewarm-Cargo}.toml)
PROST_VERSION=0.14.6
TONIC_VERSION=0.14.9
# --- angular (angular/image-data/package.json; grpc-web is GRPC_WEB_VERSION through an override).
# NGX_GRPC_VERSION is the FLOOR of an open range (>=) for the @ngx-grpc RUNTIME packages, never a cap: the
# clients declare the same open peer range, so an app gets @ngx-grpc 5.x, whose typings Angular 22 needs
# (3.1.2's fail there with TS1540). The build-time generator @ngx-grpc/protoc-gen-ng is EXACTLY this version:
# 4.0.0 and later read a packed repeated enum with readPackableEnumInto, which only google-protobuf 4.x has,
# while @ngx-grpc (5.0.0 included) and every client peer google-protobuf ^3.
NGX_GRPC_VERSION=3.1.2
ANGULAR_GOOGLE_PROTOBUF_VERSION=3.21.4
# --- nodejs (nodejs/image-data/package.json, nodejs/example/package.json)
NODEJS_GRPC_TOOLS_VERSION=1.13.1
NODEJS_PROTOC_GEN_JS_VERSION=3.21.4
NODEJS_GRPC_JS_VERSION=1.14.7
NODEJS_GOOGLE_PROTOBUF_VERSION=3.21.4

# --- angular
# Every Angular the angular image's output must work on (`make test_angular_compat`). The image
# builds with the NEWEST major listed here; the oldest is the clients' peer floor and is also
# listed as <major>.0.0 so its oldest TypeScript is exercised (tests/angular_compat.bats).
ANGULAR_COMPAT_VERSIONS=20.0.0 20 21 22

# --- php
PHP_VERSION=8.4
COMPOSER_VERSION=2.8
GOOGLE_PROTOBUF_PHP_VERSION=5.35.1
GRPC_PHP_VERSION=1.85.0

# --- go
GO_VERSION=1.27
PROTOC_GEN_GO_VERSION=1.36.12
PROTOC_GEN_GO_GRPC_VERSION=1.6.2
GRPC_GO_VERSION=1.85.0
GENPROTO_VERSION=v0.0.0-20261116203732-fd2c7689a808
GO_MOD_DIRECTIVE=1.26.0

# --- rust
RUST_VERSION=1.98.1
PROTOC_GEN_PROST_VERSION=0.5.0
PROTOC_GEN_TONIC_VERSION=0.5.0
PROTOC_GEN_PROST_CRATE_VERSION=0.5.0

# --- cpp (Debian ships grpc_cpp_plugin prebuilt; its protobuf/grpc pair is what the image links against)
DEBIAN_VERSION=trixie
PROTOBUF_VERSION=3.21.12
GRPC_VERSION=1.51.1

# --- java
JAVA_VERSION=21
JAVA_RELEASE=11
MAVEN_VERSION=3.9.16
GRPC_JAVA_VERSION=1.85.1
PROTOBUF_JAVA_VERSION=4.35.1
GOOGLE_COMMON_PROTOS_VERSION=2.82.0
MAVEN_SOURCE_PLUGIN_VERSION=3.4.0

# --- csharp
DOTNET_SDK_VERSION=10.0
DOTNET_TARGET_FRAMEWORK=netstandard2.0
GRPC_TOOLS_VERSION=2.85.0
GRPC_DOTNET_VERSION=2.85.0
GOOGLE_PROTOBUF_VERSION=3.35.1
GOOGLE_API_COMMONPROTOS_VERSION=2.17.0

# Every Dockerfile the release targets keep in sync, and every ARG they rewrite there as NAME=VALUE
# pairs. A Dockerfile only carries the ARGs its own toolchain needs - rewriting a name it does not
# declare is a harmless no-op, which is what keeps these two lists flat instead of per-language.
DOCKERFILES = \
	angular/Dockerfile \
	js/Dockerfile \
	nodejs/Dockerfile \
	typescript/Dockerfile \
	python/Dockerfile \
	php/Dockerfile \
	go/Dockerfile \
	rust/Dockerfile \
	cpp/Dockerfile \
	java/Dockerfile \
	csharp/Dockerfile \
	Dockerfile.utils

DOCKERFILE_ARGS = \
	PYTHON_VERSION=${PYTHON_VERSION} \
	NODE_VERSION=${NODE_VERSION} \
	PROTOC_VERSION=${PROTOC_VERSION} \
	GRPC_WEB_VERSION=${GRPC_WEB_VERSION} \
	PROTOC_GEN_JS_VERSION=${PROTOC_GEN_JS_VERSION} \
	WEBPACK_VERSION=${WEBPACK_VERSION} \
	WEBPACK_CLI_VERSION=${WEBPACK_CLI_VERSION} \
	PHP_VERSION=${PHP_VERSION} \
	COMPOSER_VERSION=${COMPOSER_VERSION} \
	GOOGLE_PROTOBUF_PHP_VERSION=${GOOGLE_PROTOBUF_PHP_VERSION} \
	GRPC_PHP_VERSION=${GRPC_PHP_VERSION} \
	GO_VERSION=${GO_VERSION} \
	PROTOC_GEN_GO_VERSION=${PROTOC_GEN_GO_VERSION} \
	PROTOC_GEN_GO_GRPC_VERSION=${PROTOC_GEN_GO_GRPC_VERSION} \
	GRPC_GO_VERSION=${GRPC_GO_VERSION} \
	GENPROTO_VERSION=${GENPROTO_VERSION} \
	GO_MOD_DIRECTIVE=${GO_MOD_DIRECTIVE} \
	RUST_VERSION=${RUST_VERSION} \
	PROTOC_GEN_PROST_VERSION=${PROTOC_GEN_PROST_VERSION} \
	PROTOC_GEN_TONIC_VERSION=${PROTOC_GEN_TONIC_VERSION} \
	PROTOC_GEN_PROST_CRATE_VERSION=${PROTOC_GEN_PROST_CRATE_VERSION} \
	DEBIAN_VERSION=${DEBIAN_VERSION} \
	PROTOBUF_VERSION=${PROTOBUF_VERSION} \
	GRPC_VERSION=${GRPC_VERSION} \
	JAVA_VERSION=${JAVA_VERSION} \
	JAVA_RELEASE=${JAVA_RELEASE} \
	MAVEN_VERSION=${MAVEN_VERSION} \
	GRPC_JAVA_VERSION=${GRPC_JAVA_VERSION} \
	PROTOBUF_JAVA_VERSION=${PROTOBUF_JAVA_VERSION} \
	GOOGLE_COMMON_PROTOS_VERSION=${GOOGLE_COMMON_PROTOS_VERSION} \
	MAVEN_SOURCE_PLUGIN_VERSION=${MAVEN_SOURCE_PLUGIN_VERSION} \
	DOTNET_SDK_VERSION=${DOTNET_SDK_VERSION} \
	DOTNET_TARGET_FRAMEWORK=${DOTNET_TARGET_FRAMEWORK} \
	GRPC_TOOLS_VERSION=${GRPC_TOOLS_VERSION} \
	GRPC_DOTNET_VERSION=${GRPC_DOTNET_VERSION} \
	GOOGLE_PROTOBUF_VERSION=${GOOGLE_PROTOBUF_VERSION} \
	GOOGLE_API_COMMONPROTOS_VERSION=${GOOGLE_API_COMMONPROTOS_VERSION} \
	LIB_VERSION=${ONDEWO_PROTO_COMPILER_VERSION} \
	ONDEWO_PROTO_COMPILER_VERSION=${ONDEWO_PROTO_COMPILER_VERSION}

# Every language target, in build order. Drives build-all and the release fan-out.
PROGRAMMING_LANGUAGES = python angular js nodejs typescript php go rust cpp java csharp

# Every ONDEWO client repo family the release flow bumps the compiler dependency in.
CLIENT_REPOS = \
	ondewo-nlu-client \
	ondewo-s2t-client \
	ondewo-t2s-client \
	ondewo-sip-client \
	ondewo-csi-client \
	ondewo-vtsi-client \
	ondewo-survey-client

# GitHub token for the release automation. Create one at https://github.com/settings/tokens
# (permissions matter). Passed at runtime only - never commit a real value.
GITHUB_GH_TOKEN?=ENTER_YOUR_TOKEN_HERE

# Release notes for the current version, sliced out of RELEASE.md for the GitHub release body.
# Both ends of the flip-flop range are anchored on purpose:
#   start - `^## Release ... <version>$` with \Q..\E, so the dots in the version are literal and
#           a version that is a prefix of a newer one (1.1.1 vs 1.1.10) cannot open the range on
#           the wrong section, which - RELEASE.md being newest-first - would be the newer one.
#   end   - `^\*{5}` matches the ***** separator between sections. The previous terminator was
#           `\*\*`, which ends the range on the first **bold** span inside the notes instead:
#           the 5.15.0 section sliced down to 3 lines because its first bullet says **php**.
# Verify with `make check_release_notes` (a prerequisite of `release`) before cutting a release.
CURRENT_RELEASE_NOTES=`cat RELEASE.md \
	| perl -ne 'print if /^\#\# Release ONDEWO Proto Compiler \Q${ONDEWO_PROTO_COMPILER_VERSION}\E$$/../^\*{5}/'`

# GitHub repo, the devops-accounts credentials repo, and the utils image tag used by the release flow.
GH_REPO="https://github.com/ondewo/ondewo-proto-compiler"
DEVOPS_ACCOUNT_GIT="ondewo-devops-accounts"
DEVOPS_ACCOUNT_DIR="./${DEVOPS_ACCOUNT_GIT}"
IMAGE_UTILS_NAME=ondewo-proto-compiler-utils:${ONDEWO_PROTO_COMPILER_VERSION}

# `make` with no target prints the help listing.
.DEFAULT_GOAL := help


# Define colors globally (reused for [INFO]/[SUCCESS]/[WARN]/[ERROR] log lines in recipes)
BLUE   := \033[1;34m
GREEN  := \033[0;32m
YELLOW := \033[1;33m
RED    := \033[0;31m
NC     := \033[0m

########################################################
#       ONDEWO Standard Make Targets
########################################################

setup_developer_environment_locally: install_python_requirements install_nvm install_precommit_hooks ## Sets up local development environment

install_nvm: ## Install NVM, node and npm (restart your terminal if node is not found afterwards)
	@curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/master/install.sh | bash
	@bash install_nvm.sh
	@node --version && npm --version || \
		echo "$(YELLOW)[WARN]$(NC) node/npm not on PATH yet - restart your terminal and verify with 'node --version'"

install_python_requirements: ## Installs python requirements flake8 and mypy
	pip install --no-cache-dir -r requirements.txt

install_precommit_hooks: ## Installs pre-commit hooks and sets them up for the ondewo-proto-compiler repo
	pip install pre-commit
	pre-commit install
	pre-commit install --hook-type commit-msg

precommit_hooks_run_all_files: ## Runs all pre-commit hooks on all files and not just the changed ones
	pre-commit run --all-files

help: ## Print usage info about help targets
	# (first comment after target starting with double hashes ##)
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' Makefile | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-40s\033[0m %s\n", $$1, $$2}'

makefile_chapters: ## Shows all sections of Makefile
	@echo `cat Makefile| grep "########################################################" -A 1 | grep -v "########################################################"`

TEST: ## Diagnostics - report whether release credentials are set and print the current release notes
	@echo "GITHUB_GH_TOKEN is set: $(if $(GITHUB_GH_TOKEN),yes,no)"
	@echo "PYPI_USERNAME is set: $(if $(PYPI_USERNAME),yes,no)"
	@echo "PYPI_PASSWORD is set: $(if $(PYPI_PASSWORD),yes,no)"
	@printf '\n%s\n' "${CURRENT_RELEASE_NOTES}"

########################################################
#       Repo Specific Make Targets
########################################################

build: ## Build all proto compiler docker images (build-all.sh)
	sh build-all.sh

build_angular: ## Build the angular proto compiler docker image
	cd angular && sh build.sh

build_python: ## Build the python proto compiler docker image
	cd python && sh build.sh

build_js: ## Build the js proto compiler docker image
	cd js && sh build.sh

build_nodejs: ## Build the nodejs proto compiler docker image
	cd nodejs && sh build.sh

build_typescript: ## Build the typescript proto compiler docker image
	cd typescript && sh build.sh

build_php: ## Build the php proto compiler docker image
	cd php && sh build.sh

build_go: ## Build the go proto compiler docker image
	cd go && sh build.sh

build_rust: ## Build the rust proto compiler docker image
	cd rust && sh build.sh

build_cpp: ## Build the cpp proto compiler docker image
	cd cpp && sh build.sh

build_java: ## Build the java proto compiler docker image
	cd java && sh build.sh

build_csharp: ## Build the csharp proto compiler docker image
	cd csharp && sh build.sh

########################################################
#       Tests & Linting
########################################################

lint: ## Run shellcheck over all tracked shell scripts
	shellcheck -x -S warning $$(git ls-files '*.sh' '*.bash' 'tests/helpers/bin/*')

test: lint ## Run the shellcheck gate and the bats test suite (no Docker required)
	bats tests/

test_angular_compat: ## Prove the angular image's output works on every ANGULAR_COMPAT_VERSIONS (Docker + network; run make build_angular first)
	sh tests/angular-compat/compile-and-check.sh $(ANGULAR_COMPAT_VERSIONS)

test_real_generation: ## Generate a small proto set in every built image and compile/import the output (Docker + network; run make build first)
	sh tests/real-generation/run.sh

########################################################
#		Release

# Pre-flight guards. `release` pushes nothing since 5.17.0: it commits the version bumps on the
# current branch and tags locally, and publishing (push, GitHub release, client bumps) is a
# separate, explicit step. Before that, `release` pushed three commits, a release branch and a tag,
# published the GitHub release and pushed a submodule bump to the default branch of every client
# repo in one go. The checks below still run first so a release with no notes or an already-used
# version stops before its first commit; the token check guards the GitHub publish targets.
check_release_credentials: ## Fail before publishing if GITHUB_GH_TOKEN is missing or still the placeholder
	@if [ -z "$${GITHUB_GH_TOKEN}" ] || [ "$${GITHUB_GH_TOKEN}" = "ENTER_YOUR_TOKEN_HERE" ]; then \
		echo "$(RED)[ERROR]$(NC) GITHUB_GH_TOKEN is not set - create one at https://github.com/settings/tokens"; \
		exit 1; \
	fi
	@echo "$(GREEN)[SUCCESS]$(NC) GITHUB_GH_TOKEN is set"

# Guards the body of the GitHub release. CURRENT_RELEASE_NOTES slices RELEASE.md between the
# version heading and the next ***** separator; with no section for the current version that
# slice is empty and `gh release create -n ""` happily publishes a release with no notes at
# all. Counting only the lines that are neither the heading nor the separator also catches a
# heading that was added without any bullets under it.
check_release_notes: ## Fail before any release commit if RELEASE.md carries no notes for the current version
	@notes="${CURRENT_RELEASE_NOTES}"; \
	body=`printf '%s\n' "$$notes" | grep -v '^## Release ONDEWO Proto Compiler' | grep -v '^\*\*\*\*\*' | grep -c '[^[:space:]]' || true`; \
	if [ "$$body" -eq 0 ]; then \
		echo "$(RED)[ERROR]$(NC) RELEASE.md has no notes under '## Release ONDEWO Proto Compiler ${ONDEWO_PROTO_COMPILER_VERSION}'"; \
		echo "$(RED)[ERROR]$(NC) the GitHub release would be published with an empty body - add the section first"; \
		exit 1; \
	fi; \
	echo "$(GREEN)[SUCCESS]$(NC) RELEASE.md carries $$body line(s) of notes for ${ONDEWO_PROTO_COMPILER_VERSION}"

release: check_release_notes spc release_version_update_in_dockerfiles release_version_update_in_packages_json_files release_version_update_in_manifests create_release_tag ## Commit the release on the current branch and tag it locally - pushes nothing
	@echo "$(GREEN)[SUCCESS]$(NC) Release ${ONDEWO_PROTO_COMPILER_VERSION} committed and tagged locally - nothing was pushed"
	@echo "$(BLUE)[INFO]$(NC) Next, each on purpose: push the branch and the tag, make build_and_release_to_github_via_docker,"
	@echo "$(BLUE)[INFO]$(NC) make release_update_proto_compiler_dependency CLIENT_BRANCH=<branch>"

release_version_update_in_packages_json_files: ## Set ONDEWO_PROTO_COMPILER_VERSION in every package.json, then commit (no push)
	@for file in \
		angular/example/package.json \
		angular/image-data/package.json \
		js/image-data/default-lib-files/package.json \
		nodejs/example/package.json \
		nodejs/image-data/package.json \
		typescript/example/package.json \
		typescript/image-data/package.json ; do \
		echo "$(BLUE)[INFO]$(NC) Updating version in $$file to ${ONDEWO_PROTO_COMPILER_VERSION}"; \
		jq --arg version "${ONDEWO_PROTO_COMPILER_VERSION}" '.version = $$version' "$$file" > tmp.json && mv tmp.json "$$file"; \
		git add "$$file"; \
	done; \
	if ! git diff --cached --quiet; then \
		echo "$(BLUE)[INFO]$(NC) Committing changes..."; \
		git commit --no-verify -m "Prepare release ${ONDEWO_PROTO_COMPILER_VERSION} and update version in package.json files"; \
		echo "$(GREEN)[SUCCESS]$(NC) Version updated and committed - not pushed."; \
	else \
		echo "$(YELLOW)[NOOP]$(NC) No changes to commit."; \
	fi

release_version_update_in_dockerfiles: ## Update ARG versions in Dockerfiles, then commit (no push)
	@for file in $(DOCKERFILES) ; do \
		if [ ! -f "$$file" ]; then \
			echo "$(RED)[ERROR]$(NC) $$file is listed in DOCKERFILES but does not exist"; \
			exit 1; \
		fi; \
		for pair in $(DOCKERFILE_ARGS) ; do \
			name=$${pair%%=*}; value=$${pair#*=}; \
			perl -i -pe "s/^ARG $$name=.*/ARG $$name=$$value/" $$file; \
		done; \
		echo "$(BLUE)[INFO]$(NC) Set versions in $$file"; \
		git add "$$file"; \
	done; \
	if ! git diff --cached --quiet; then \
		echo "$(BLUE)[INFO]$(NC) Committing Dockerfile updates..."; \
		git commit --no-verify -m "Prepare release ${ONDEWO_PROTO_COMPILER_VERSION} and update Dockerfile ARGs"; \
		echo "$(GREEN)[SUCCESS]$(NC) Version updated and committed - not pushed."; \
	else \
		echo "$(YELLOW)[NOOP]$(NC) No changes to commit."; \
	fi

# Two default-lib-file manifests carry version literals that no `ARG NAME=` rewrite can reach: the rust
# crate manifest (its [package] version is the library version) and the go module template (its require
# block pins the grpc/protobuf/genproto modules). php's composer.json and the java/csharp manifests need
# nothing here - they carry @PLACEHOLDER@ tokens resolved from the Dockerfile ARGs at image-build time.
release_version_update_in_manifests: ## Set the release + toolchain versions in the rust and go manifests
	@perl -0pi -e 's/(\[package\][^\[]*?\nversion = ")[^"]*(")/$${1}${ONDEWO_PROTO_COMPILER_VERSION}$${2}/s' \
		rust/image-data/default-lib-files/Cargo.toml
	@perl -pi \
		-e 's|^go .*|go ${GO_MOD_DIRECTIVE}|;' \
		-e 's|(google\.golang\.org/genproto\S*\s+)v\S+|$${1}${GENPROTO_VERSION}|;' \
		-e 's|(google\.golang\.org/grpc\s+)v\S+|$${1}v${GRPC_GO_VERSION}|;' \
		-e 's|(google\.golang\.org/protobuf\s+)v\S+|$${1}v${PROTOC_GEN_GO_VERSION}|;' \
		go/image-data/default-lib-files/go.mod.template
	@for file in rust/image-data/default-lib-files/Cargo.toml go/image-data/default-lib-files/go.mod.template ; do \
		echo "$(BLUE)[INFO]$(NC) Set versions in $$file"; \
		git add "$$file"; \
	done; \
	if ! git diff --cached --quiet; then \
		echo "$(BLUE)[INFO]$(NC) Committing manifest updates..."; \
		git commit --no-verify -m "Prepare release ${ONDEWO_PROTO_COMPILER_VERSION} and update rust/go manifests"; \
		echo "$(GREEN)[SUCCESS]$(NC) Version updated and committed - not pushed."; \
	else \
		echo "$(YELLOW)[NOOP]$(NC) No changes to commit."; \
	fi

# Fans out to one sub-target per language; each runs update_proto_compiler_dependency.sh
# for every ONDEWO client repo (nlu, s2t, t2s, sip, csi, vtsi, survey) to bump the pinned
# compiler dependency there. Invoke a single language directly for a targeted update.
# The bump is committed on CLIENT_BRANCH in a local clone under ONDEWO_TMP_DIR and NOT pushed:
# it is an explicit step after the release, never part of `release`. CLIENT_BRANCH defaults to
# this repository's current branch.
CLIENT_BRANCH?=$(shell git branch --show-current 2>/dev/null)
release_update_proto_compiler_dependency: release_update_proto_compiler_dependency_angular release_update_proto_compiler_dependency_python release_update_proto_compiler_dependency_js release_update_proto_compiler_dependency_nodejs release_update_proto_compiler_dependency_typescript release_update_proto_compiler_dependency_php release_update_proto_compiler_dependency_go release_update_proto_compiler_dependency_rust release_update_proto_compiler_dependency_cpp release_update_proto_compiler_dependency_java release_update_proto_compiler_dependency_csharp  ## Updates the proto compiler dependency in all submodules
	echo "$(GREEN)[SUCCESS]$(NC) Updating proto compiler dependency for all programming languages completed"

release_update_proto_compiler_dependency_angular: export PROGRAMMING_LANGUAGE=angular
release_update_proto_compiler_dependency_angular: ## Bump the compiler dependency in every angular client repo
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-nlu-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-s2t-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-t2s-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-sip-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-csi-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-vtsi-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-survey-client

release_update_proto_compiler_dependency_python: export PROGRAMMING_LANGUAGE=python
release_update_proto_compiler_dependency_python: ## Bump the compiler dependency in every python client repo
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-nlu-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-s2t-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-t2s-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-sip-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-csi-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-vtsi-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-survey-client

release_update_proto_compiler_dependency_js: export PROGRAMMING_LANGUAGE=js
release_update_proto_compiler_dependency_js: ## Bump the compiler dependency in every js client repo
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-nlu-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-s2t-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-t2s-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-sip-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-csi-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-vtsi-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-survey-client

release_update_proto_compiler_dependency_nodejs: export PROGRAMMING_LANGUAGE=nodejs
release_update_proto_compiler_dependency_nodejs: ## Bump the compiler dependency in every nodejs client repo
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-nlu-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-s2t-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-t2s-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-sip-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-csi-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-vtsi-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-survey-client

release_update_proto_compiler_dependency_typescript: export PROGRAMMING_LANGUAGE=typescript
release_update_proto_compiler_dependency_typescript: ## Bump the compiler dependency in every typescript client repo
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-nlu-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-s2t-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-t2s-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-sip-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-csi-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-vtsi-client
	sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) ondewo-survey-client

# The six targets below fan out over $(CLIENT_REPOS) with the `for repo in ...` idiom already used by the
# version-bump targets above, rather than repeating the seven invocations verbatim per language.
release_update_proto_compiler_dependency_php: export PROGRAMMING_LANGUAGE=php
release_update_proto_compiler_dependency_php: ## Bump the compiler dependency in every php client repo
	@for repo in $(CLIENT_REPOS) ; do \
		sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) $$repo || exit 1; \
	done

release_update_proto_compiler_dependency_go: export PROGRAMMING_LANGUAGE=go
release_update_proto_compiler_dependency_go: ## Bump the compiler dependency in every go client repo
	@for repo in $(CLIENT_REPOS) ; do \
		sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) $$repo || exit 1; \
	done

release_update_proto_compiler_dependency_rust: export PROGRAMMING_LANGUAGE=rust
release_update_proto_compiler_dependency_rust: ## Bump the compiler dependency in every rust client repo
	@for repo in $(CLIENT_REPOS) ; do \
		sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) $$repo || exit 1; \
	done

release_update_proto_compiler_dependency_cpp: export PROGRAMMING_LANGUAGE=cpp
release_update_proto_compiler_dependency_cpp: ## Bump the compiler dependency in every cpp client repo
	@for repo in $(CLIENT_REPOS) ; do \
		sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) $$repo || exit 1; \
	done

release_update_proto_compiler_dependency_java: export PROGRAMMING_LANGUAGE=java
release_update_proto_compiler_dependency_java: ## Bump the compiler dependency in every java client repo
	@for repo in $(CLIENT_REPOS) ; do \
		sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) $$repo || exit 1; \
	done

release_update_proto_compiler_dependency_csharp: export PROGRAMMING_LANGUAGE=csharp
release_update_proto_compiler_dependency_csharp: ## Bump the compiler dependency in every csharp client repo
	@for repo in $(CLIENT_REPOS) ; do \
		sh update_proto_compiler_dependency.sh $(ONDEWO_PROTO_COMPILER_VERSION) $(PROGRAMMING_LANGUAGE) $(NODE_VERSION) $$repo || exit 1; \
	done

create_release_branch: ## Create the release branch locally (not part of `release`; pushes nothing)
	git checkout -b "release/${ONDEWO_PROTO_COMPILER_VERSION}"

create_release_tag: ## Create the annotated release tag locally (pushes nothing)
	git tag -a ${ONDEWO_PROTO_COMPILER_VERSION} -m "release/${ONDEWO_PROTO_COMPILER_VERSION}"

# Both guards are repeated here rather than only in `release`, because these two targets are
# what actually log in and publish - they also run on their own inside the utils image (see
# push_to_gh), where the host-side pre-flight has no reach.
# "$${GITHUB_GH_TOKEN}" is expanded by the shell from the environment. ${GITHUB_GH_TOKEN} would be
# expanded by make INTO the recipe line, i.e. onto the argv of `/bin/sh -c`.
login_to_gh: check_release_credentials ## Login to Github CLI with Access Token
	@printf '%s\n' "$${GITHUB_GH_TOKEN}" | gh auth login -p ssh --with-token

build_gh_release: check_release_notes ## Generate Github Release with CLI
	gh release create --repo $(GH_REPO) "$(ONDEWO_PROTO_COMPILER_VERSION)" -n "$(CURRENT_RELEASE_NOTES)" -t "Release ${ONDEWO_PROTO_COMPILER_VERSION}"

########################################################
#		GITHUB

build_and_release_to_github_via_docker: build_utils_docker_image release_to_github_via_docker_image  ## Release automation for building and releasing on GitHub via a docker image

build_utils_docker_image:  ## Build utils docker image
	docker build -f Dockerfile.utils -t ${IMAGE_UTILS_NAME} .

push_to_gh: login_to_gh build_gh_release ## Login to GitHub and publish the release (runs inside the utils image)
	@echo 'Released to Github'

release_to_github_via_docker_image:  ## Release to Github via docker
	@echo "$(BLUE)[INFO]$(NC) Releasing to GitHub via ${IMAGE_UTILS_NAME} ..."
	@docker run --rm \
		-e GITHUB_GH_TOKEN \
		${IMAGE_UTILS_NAME} make push_to_gh

########################################################
#		DEVOPS-ACCOUNTS

ondewo_release: spc clone_devops_accounts run_release_with_devops ## Release with credentials from devops-accounts repo
	@rm -rf ${DEVOPS_ACCOUNT_GIT}

clone_devops_accounts: ## Clones devops-accounts repo
	if [ -d $(DEVOPS_ACCOUNT_GIT) ]; then rm -Rf $(DEVOPS_ACCOUNT_GIT); fi
	git clone git@ssh.bitbucket.org:ondewo/${DEVOPS_ACCOUNT_GIT}.git

# The token is exported into the sub-make's ENVIRONMENT. `make release NAME=<value>` would put the
# value on make's argv, which /proc/<pid>/cmdline shows to every user on the host. The release only
# needs GITHUB_GH_TOKEN (nothing here publishes to PyPI), so the PyPI credentials are not loaded.
run_release_with_devops: ## Read credentials from the cloned devops-accounts repo and run the full release
	@set -a \
		&& eval "$$(grep -h -E '^GITHUB_GH_TOKEN=' ${DEVOPS_ACCOUNT_DIR}/account_github.env)" \
		&& set +a \
		&& $(MAKE) release

spc: ## Checks if the Release Branch and Tag already exist
	$(eval filtered_branches:= $(shell git branch --all | grep -E "(^|[ /])release/$(subst .,\.,${ONDEWO_PROTO_COMPILER_VERSION})$$"))
	$(eval filtered_tags:= $(shell git tag --list | grep -Fx "${ONDEWO_PROTO_COMPILER_VERSION}"))
	@if test "$(filtered_branches)" != ""; then echo "-- Test 1: Branch exists!!" && exit 1; else echo "-- Test 1: Branch is fine";fi
	@if test "$(filtered_tags)" != ""; then echo "-- Test 2: Tag exists!!" && exit 1; else echo "-- Test 2: Tag is fine";fi
