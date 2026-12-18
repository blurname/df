BIN_NAME := go-cache-trim
INSTALL_DIR := $(HOME)/.local/bin
PLIST_NAME := com.bl.go-cache-trim.plist
LAUNCH_AGENTS_DIR := $(HOME)/Library/LaunchAgents
UID := $(shell id -u)

.PHONY: install start stop status run

install:
	mkdir -p $(INSTALL_DIR) $(LAUNCH_AGENTS_DIR)
	cp go-cache-trim.sh $(INSTALL_DIR)/$(BIN_NAME)
	chmod +x $(INSTALL_DIR)/$(BIN_NAME)
	cp $(PLIST_NAME) $(LAUNCH_AGENTS_DIR)/$(PLIST_NAME)

start: install
	-launchctl bootout gui/$(UID) $(LAUNCH_AGENTS_DIR)/$(PLIST_NAME) 2>/dev/null
	launchctl bootstrap gui/$(UID) $(LAUNCH_AGENTS_DIR)/$(PLIST_NAME)
	@echo "Started $(PLIST_NAME) (runs every 6h)"

stop:
	-launchctl bootout gui/$(UID) $(LAUNCH_AGENTS_DIR)/$(PLIST_NAME) 2>/dev/null

status:
	@launchctl print gui/$(UID)/com.bl.go-cache-trim 2>/dev/null | grep -E "state =|last exit code|runs =" || echo "Not loaded"
	@tail -n 10 $(HOME)/Library/Logs/go-cache-trim.log 2>/dev/null || true

run: install
	$(INSTALL_DIR)/$(BIN_NAME)
