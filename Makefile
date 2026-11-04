SHELL := /usr/bin/env bash

TARGET := agent-sandbox
HARNESS_DIRS := $(sort $(wildcard harnesses/*))
HARNESS_NAMES := $(notdir $(HARNESS_DIRS))
HARNESS_FILES := $(wildcard harnesses/*/Dockerfile harnesses/*/harness.sh)
MODULES := \
	src/config.sh \
	src/utils.sh \
	src/pack.sh \
	src/run.sh \
	src/cow.sh \
	src/main.sh

PREFIX ?= $(HOME)/.local
BINDIR ?= $(PREFIX)/bin

.PHONY: all build check clean install

all: build

build: $(TARGET)

$(TARGET): $(HARNESS_FILES) $(MODULES) Makefile
	@echo "==> Generating $(TARGET) (harnesses: $(HARNESS_NAMES))..."
	@{ \
		printf '#!/usr/bin/env bash\n'; \
		printf '# Generated file - DO NOT EDIT DIRECTLY. Edit src/*.sh or harnesses/* and run `make`.\n'; \
		printf 'set -euo pipefail\n\n'; \
		cat src/config.sh; \
		printf '\nAVAILABLE_HARNESSES=(%s)\n\n' "$(HARNESS_NAMES)"; \
		printf 'load_harness() {\n'; \
		printf '    local name="$$1"\n'; \
		printf '    HARNESS_LOGIN_CMD=()\n'; \
		printf '    HARNESS_RUN_CMD=()\n'; \
		printf '    HARNESS_SECRET_ENVS=()\n'; \
		printf '    HARNESS_CREDENTIALS=()\n'; \
		printf '    case "$$name" in\n'; \
		for dir in $(HARNESS_DIRS); do \
			name=$$(basename "$$dir"); \
			printf '        %s)\n' "$$name"; \
			printf '            HARNESS="%s"\n' "$$name"; \
			sed 's/^/            /' "$$dir/harness.sh"; \
			printf '            ;;\n'; \
		done; \
		printf '        *)\n'; \
		printf '            echo "Error: Unknown harness '\''$$name'\''. Available harnesses: $${AVAILABLE_HARNESSES[*]}" >&2\n'; \
		printf '            return 1\n'; \
		printf '            ;;\n'; \
		printf '    esac\n'; \
		printf '    PACK_BASE="$$DATA_DIR/$$HARNESS"\n'; \
		printf '    PACK_FILE="$$DATA_DIR/$${HARNESS}.smolmachine"\n'; \
		printf '}\n\n'; \
		printf 'emit_dockerfile() {\n'; \
		printf '    local name="$${1:-$$HARNESS}"\n'; \
		printf '    case "$$name" in\n'; \
		for dir in $(HARNESS_DIRS); do \
			name=$$(basename "$$dir"); \
			printf '        %s)\n' "$$name"; \
			printf '            cat <<'\''EOF'\''\n'; \
			cat "$$dir/Dockerfile"; \
			printf 'EOF\n'; \
			printf '            ;;\n'; \
		done; \
		printf '        *)\n'; \
		printf '            echo "Error: No Dockerfile found for harness '\''$$name'\''" >&2\n'; \
		printf '            return 1\n'; \
		printf '            ;;\n'; \
		printf '    esac\n'; \
		printf '}\n\n'; \
		cat src/utils.sh; \
		printf '\n'; \
		cat src/pack.sh; \
		printf '\n'; \
		cat src/run.sh; \
		printf '\n'; \
		cat src/cow.sh; \
		printf '\n'; \
		cat src/main.sh; \
	} > $(TARGET).tmp
	@chmod +x $(TARGET).tmp
	@bash -n $(TARGET).tmp
	@mv $(TARGET).tmp $(TARGET)
	@echo "==> Built $(TARGET) successfully."

check: $(TARGET)
	@bash -n $(TARGET)
	@echo "==> Syntax check passed."

install: $(TARGET)
	install -d "$(BINDIR)"
	install -m 0755 $(TARGET) "$(BINDIR)/$(TARGET)"
	@echo "==> Installed $(TARGET) to $(BINDIR)/$(TARGET)"

clean:
	rm -f $(TARGET).tmp
