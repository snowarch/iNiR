PREFIX ?= /usr/local
BINDIR = $(PREFIX)/bin
SHAREDIR = $(PREFIX)/share
APPLICATIONS_DIR = $(SHAREDIR)/applications
ICON_DIR = $(SHAREDIR)/icons/hicolor/scalable/apps
SHELL_INSTALL_DIR = $(SHAREDIR)/quickshell/inir
DOC_DIR = $(SHAREDIR)/doc/inir-shell
SYSTEMD_USER_DIR ?= $(PREFIX)/lib/systemd/user
# The inir binary (docs/adr/0007-the-inir-binary-is-required.md), where the launcher looks for it (/usr/lib/inir or
# /usr/local/lib/inir). CLI_BIN=PATH installs one a package built; without it, the release sdata/prebuilt.json pins,
# checked against the release's checksums.
CLI_DIR = $(PREFIX)/lib/inir

.PHONY: all build install install-cli uninstall-cli install-bin install-shell install-systemd install-icon install-desktop install-docs uninstall uninstall-bin uninstall-shell uninstall-systemd uninstall-icon uninstall-desktop uninstall-docs

all: build

build:
	@chmod +x scripts/inir
	@chmod +x setup
	@find scripts -type f \( -name "*.sh" -o -name "*.fish" -o -name "*.py" \) -exec chmod +x {} +

install-bin:
	@install -Dm755 scripts/inir $(BINDIR)/inir

install-cli:
	@if [ -n "$(CLI_BIN)" ]; then install -Dm755 "$(CLI_BIN)" "$(CLI_DIR)/inir"; \
	else INIR_CLI_DEST="$(CLI_DIR)" bash -c 'REPO_ROOT=. source sdata/lib/cli-binary.sh && install_inir_cli_binary'; fi
	@"$(CLI_DIR)/inir" cli version >/dev/null || { echo "install-cli: $(CLI_DIR)/inir does not run here" >&2; exit 1; }

install-shell:
	@INIR_CLI="$(CLI_DIR)/inir" bash -c 'source sdata/lib/runtime-payload.sh && runtime_payload copy --root . --target "$$1"' _ "$(SHELL_INSTALL_DIR)"
	@chmod +x "$(SHELL_INSTALL_DIR)/setup" "$(SHELL_INSTALL_DIR)/scripts/inir"
	@find "$(SHELL_INSTALL_DIR)/scripts" -type f \( -name "*.sh" -o -name "*.fish" -o -name "*.py" \) -exec chmod +x {} +
	@printf '{\n  "version": "%s",\n  "commit": "manual",\n  "installed_at": "%s",\n  "installedAt": "%s",\n  "source": "make-install",\n  "repo_path": "",\n  "repoPath": "",\n  "install_mode": "package-managed",\n  "installMode": "package-managed",\n  "update_strategy": "package-manager",\n  "updateStrategy": "package-manager",\n  "package_manager": "manual",\n  "packageManager": "manual",\n  "package_name": "source-install",\n  "packageName": "source-install",\n  "package_update_hint": "sudo make install",\n  "packageUpdateHint": "sudo make install"\n}\n' "$$(cat VERSION)" "$$(date -Iseconds)" "$$(date -Iseconds)" > "$(SHELL_INSTALL_DIR)/version.json"

install-systemd:
	@mkdir -p $(SYSTEMD_USER_DIR)
	@sed -e 's|^ExecStart=.*|ExecStart=$(BINDIR)/inir run --session|' \
		-e 's|^ExecStopPost=-.*|ExecStopPost=-$(BINDIR)/inir cleanup-orphans|' \
		assets/systemd/inir.service > $(SYSTEMD_USER_DIR)/inir.service
	@chmod 644 $(SYSTEMD_USER_DIR)/inir.service

install-icon:
	@install -Dm644 assets/icons/desktop-symbolic.svg $(ICON_DIR)/inir.svg
	@gtk-update-icon-cache -q $(SHAREDIR)/icons/hicolor 2>/dev/null || true

install-desktop:
	@install -Dm644 assets/applications/inir.desktop $(APPLICATIONS_DIR)/inir.desktop
	@install -Dm644 assets/applications/inir-settings.desktop $(APPLICATIONS_DIR)/inir-settings.desktop
	@update-desktop-database -q $(APPLICATIONS_DIR) 2>/dev/null || true

install-docs:
	@install -Dm644 README.md $(DOC_DIR)/README.md
	@install -Dm644 docs/SETUP.md $(DOC_DIR)/SETUP.md
	@install -Dm644 docs/IPC.md $(DOC_DIR)/IPC.md
	@install -Dm644 docs/GAME_PERFORMANCE.md $(DOC_DIR)/GAME_PERFORMANCE.md

install: build install-cli install-bin install-shell install-systemd install-icon install-desktop install-docs

uninstall-cli:
	@rm -f $(CLI_DIR)/inir

uninstall-bin:
	@rm -f $(BINDIR)/inir

uninstall-shell:
	@rm -rf $(SHELL_INSTALL_DIR)

uninstall-systemd:
	@rm -f $(SYSTEMD_USER_DIR)/inir.service

uninstall-icon:
	@rm -f $(ICON_DIR)/inir.svg
	@gtk-update-icon-cache -q $(SHAREDIR)/icons/hicolor 2>/dev/null || true

uninstall-desktop:
	@rm -f $(APPLICATIONS_DIR)/inir.desktop $(APPLICATIONS_DIR)/inir-settings.desktop
	@update-desktop-database -q $(APPLICATIONS_DIR) 2>/dev/null || true

uninstall-docs:
	@rm -rf $(DOC_DIR)

uninstall: uninstall-systemd uninstall-desktop uninstall-icon uninstall-docs uninstall-shell uninstall-bin uninstall-cli
