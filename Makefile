.PHONY: build test lint fmt fmt-check quick check oracle baseline screens bench score oc-install demos package clean

# Every build and test runs at low CPU and IO priority, so the desktop stays usable while
# worktrees build. LOWPRIO=0 turns it off (benchmarks).
LOWPRIO ?= 1
ifeq ($(LOWPRIO),1)
$(shell renice -n 19 -p $$PPID >/dev/null 2>&1; ionice -c 3 -p $$PPID >/dev/null 2>&1)
endif
# Use the dev shell when not in it already.
ifeq ($(IN_NIX_SHELL),)
DEV ?= nix develop -c
endif

LUA_FILES := $(shell find . -name '*.lua' -not -path './test/.run/*' -not -path './.git/*' | sort)

build:
	@echo "nothing to build: openvim is Lua; make lint checks the syntax"

test:
	$(DEV) lua test/main.lua test

lint:
	$(DEV) luac -p $(LUA_FILES)
	$(DEV) luacheck -q $(LUA_FILES)

fmt:
	$(DEV) stylua $(LUA_FILES)

fmt-check:
	$(DEV) stylua --check $(LUA_FILES)

# OC fonts and the installer break on non-ASCII bytes in source files. The package lists
# (install.lua, uninstall.lua, programs.cfg) must agree.
quick:
	@! grep -n -P '[^\x00-\x7F]' $(LUA_FILES) vimrc.template || { echo "non-ASCII bytes above"; exit 1; }
	$(DEV) lua tools/package.lua --check

# Write programs.cfg (the OPPM package) from install.lua's file list.
package:
	$(DEV) lua tools/package.lua

check:
	$(MAKE) -j --output-sync quick fmt-check lint test build

oracle:
	$(DEV) nvim --clean --headless -l test/oracle.lua test/cases/*.txt 2>/dev/null

baseline:
	$(DEV) lua test/main.lua baseline

screens:
	$(DEV) lua test/main.lua screens

bench:
	$(DEV) lua test/main.lua bench

score:
	$(DEV) lua test/main.lua score

# Copy this checkout onto an OC drive folder (Ocelot keeps drives as host folders), for a
# check on a real OC machine. DRIVE is the folder named after the drive address.
oc-install:
	@test -n "$(DRIVE)" || { echo "usage: make oc-install DRIVE=<workspace>/<drive address>"; exit 1; }
	$(DEV) lua test/oc_install.lua "$(DRIVE)"

# Record the README demos (docs/media/*.gif) on a running Ocelot (fork with the control port);
# DRIVE as for oc-install. DEMOS=name... records only those.
DEMOS ?=
demos: oc-install
	$(DEV) python3 tools/demo.py "$(DRIVE)" $(DEMOS)

clean:
	@echo "nothing to clean"
