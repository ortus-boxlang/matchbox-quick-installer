#!/bin/sh
# mvm around the new tools: help, doctor, completion output and the version commands, without the network.
. "$(dirname "$0")/lib.sh"
require_mvm
SANDBOX="$(mktemp -d)"
trap 'rm -rf "${SANDBOX:?}"' EXIT
HOME_DIR="$SANDBOX/home"
MVM_HOME_DIR="$SANDBOX/mvm"
mkdir -p "$HOME_DIR" "$MVM_HOME_DIR/bin"

mvm() {
    NO_COLOR=1 HOME="$HOME_DIR" MVM_HOME="$MVM_HOME_DIR" MATCHBOX_HOME="$SANDBOX/matchbox" SHELL=/bin/bash PATH="$MVM_HOME_DIR/bin:$PATH" "$MVM_BIN" "$@" 2>&1
}

HELP="$(mvm help)"
for word in install update use local current doctor clean list list-remote remove exec run tui version completion help; do
    assert_contains "  $word" "$HELP" "help lists $word"
done
assert_contains 'mx-module install <module>' "$HELP" "help points at mx-module"
assert_contains 'matchbox module:<name>' "$HELP" "help points at module main()"
assert_contains 'install-matchbox' "$HELP" "help points at install-matchbox"
assert_contains 'Update MVM and mx-module' "$HELP" "help says update covers mx-module"
assert_contains 'https://matchbox.boxlang.io' "$HELP" "help links the product site"
assert_equals "$HELP" "$(mvm)" "no arguments shows the help"

VERSION="$(mvm version)"
assert_contains 'MVM version:' "$VERSION" "version shows the version"
assert_contains 'Commit:' "$VERSION" "version shows the commit"

if OUT="$(mvm frobnicate)"; then fail "an unknown command fails"; else pass "an unknown command fails"; fi
assert_contains 'Unknown command: frobnicate' "$OUT" "the unknown command is named"

# doctor reports mx-module.
mvm doctor --fix >/dev/null 2>&1 || true
OUT="$(mvm doctor || true)"
assert_contains 'mx-module is missing' "$OUT" "doctor says when mx-module is missing"
cp "$MVM_BIN" "$MVM_HOME_DIR/bin/mx-module"
OUT="$(mvm doctor || true)"
assert_contains 'mx-module is installed' "$OUT" "doctor says when mx-module is installed"
assert_contains 'MVM_HOME:' "$OUT" "doctor shows MVM_HOME"
assert_contains 'MATCHBOX_HOME:' "$OUT" "doctor shows MATCHBOX_HOME"

# Completion output for mvm itself stays valid in every shell.
for shell_name in bash zsh fish; do
    OUT="$(mvm completion $shell_name)"
    assert_contains 'mvm' "$OUT" "mvm completion prints a $shell_name script"
done
if OUT="$(mvm completion nushell)"; then fail "an unknown completion shell fails"; else pass "an unknown completion shell fails"; fi

# A system install is recognized through the commands on PATH.
OUT="$(PATH="$MVM_HOME_DIR/bin:$PATH" mvm doctor || true)"
assert_not_contains 'not on PATH' "$OUT" "doctor accepts MVM_HOME/bin on PATH"
finish
