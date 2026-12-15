BIN_NAME := winmac-keys
INSTALL_DIR := $(HOME)/.local/bin
PLIST_NAME := com.bl.winmac-keys.plist
LAUNCH_AGENTS_DIR := $(HOME)/Library/LaunchAgents
UID := $(shell id -u)

.PHONY: build install uninstall start stop restart status reset-hid

build:
	swiftc -O -framework Cocoa -framework CoreGraphics -framework IOKit main.swift -o $(BIN_NAME)

install: build
	mkdir -p $(INSTALL_DIR) $(LAUNCH_AGENTS_DIR)
	cp $(BIN_NAME) $(INSTALL_DIR)/$(BIN_NAME)
	chmod +x $(INSTALL_DIR)/$(BIN_NAME)
	cp $(PLIST_NAME) $(LAUNCH_AGENTS_DIR)/$(PLIST_NAME)
	@echo "Installed to $(INSTALL_DIR)/$(BIN_NAME) and $(LAUNCH_AGENTS_DIR)/$(PLIST_NAME)"

start: install
	-launchctl bootout gui/$(UID) $(LAUNCH_AGENTS_DIR)/$(PLIST_NAME) 2>/dev/null
	launchctl bootstrap gui/$(UID) $(LAUNCH_AGENTS_DIR)/$(PLIST_NAME)
	@echo "Started $(PLIST_NAME)"

stop:
	-launchctl bootout gui/$(UID) $(LAUNCH_AGENTS_DIR)/$(PLIST_NAME) 2>/dev/null
	@echo "Stopped $(PLIST_NAME)"

restart: stop start

status:
	@launchctl print gui/$(UID)/com.bl.winmac-keys 2>/dev/null | grep -E "state =|pid =|last exit code" || echo "Not loaded"
	@tail -n 10 $(HOME)/Library/Logs/winmac-keys.log 2>/dev/null || true

reset-hid:
	$(INSTALL_DIR)/$(BIN_NAME) --reset-hid 2>/dev/null || /usr/bin/hidutil property --set '{"UserKeyMapping":[]}'

uninstall: stop reset-hid
	rm -f $(INSTALL_DIR)/$(BIN_NAME) $(LAUNCH_AGENTS_DIR)/$(PLIST_NAME)
	@echo "Uninstalled $(BIN_NAME)"
