#!/bin/sh
# mx-module on its own: help, version, argument errors and the offline behavior. The ForgeBox flows are in
# tests/mx-module/test_mx_module.py, which runs against a fake ForgeBox.
. "$(dirname "$0")/lib.sh"
require_mx
SANDBOX="$(mktemp -d)"
trap 'rm -rf "${SANDBOX:?}"' EXIT
mkdir -p "$SANDBOX/work"
cd "$SANDBOX/work"

mx() {
    # An API that nothing listens on, so no spec depends on the network.
    NO_COLOR=1 MATCHBOX_HOME="$SANDBOX/home" MX_FORGEBOX_API="http://127.0.0.1:9/api/v1" "$MX_BIN" "$@" 2>&1
}

# For commands that must succeed. It runs inside a command substitution, so it cannot count a failure for the spec: it
# reports on stderr and returns the command's status, which ends the spec under set -e.
mx_ok() {
    mx_output="$(mx "$@")" && mx_status=0 || mx_status=$?
    if [ "$mx_status" -ne 0 ]; then
        printf 'FAIL [%s]: mx-module %s exited %s: %s\n' "$SPEC_NAME" "$*" "$mx_status" "$mx_output" >&2
        return "$mx_status"
    fi
    printf '%s' "$mx_output"
}

HELP="$(mx_ok help)"
for word in install remove list outdated update version --local --force; do
    assert_contains "$word" "$HELP" "help lists $word"
done
assert_contains 'ForgeBox' "$HELP" "help names ForgeBox"
assert_contains 'MATCHBOX_HOME' "$HELP" "help names MATCHBOX_HOME"
assert_equals "$HELP" "$(mx_ok)" "no arguments shows the help"
assert_equals "$HELP" "$(mx_ok --help)" "--help shows the help"

VERSION="$(mx_ok version)"
assert_contains 'mx-module version:' "$VERSION" "version shows the version"
assert_contains 'Commit:' "$VERSION" "version shows the commit"
assert_contains 'Built on:' "$VERSION" "version shows the build time"

if OUT="$(mx frobnicate)"; then fail "an unknown command fails"; else pass "an unknown command fails"; fi
assert_contains 'Unknown command: frobnicate' "$OUT" "the unknown command is named"
assert_contains 'Commands:' "$OUT" "the error lists the commands"

if OUT="$(mx install)"; then fail "install without modules and without box.json fails"; else pass "install without modules and without box.json fails"; fi
assert_contains 'box.json' "$OUT" "the error mentions box.json"

printf '{"dependencies":{}}' >box.json
OUT="$(mx_ok install)"
assert_contains 'no dependencies' "$OUT" "an empty box.json installs nothing"

if OUT="$(mx remove)"; then fail "remove without a module fails"; else pass "remove without a module fails"; fi
assert_contains 'You must specify a module' "$OUT" "the error says a module is needed"

OUT="$(mx_ok remove not-installed --force)"
assert_contains 'is not installed' "$OUT" "removing a missing module says so"

OUT="$(mx_ok list)"
assert_contains 'No module' "$OUT" "list on an empty home says so"
OUT="$(mx_ok list --local)"
assert_contains 'No modules' "$OUT" "list --local on an empty project says so"
OUT="$(mx_ok outdated)"
assert_contains 'No modules installed' "$OUT" "outdated on an empty home says so"

if OUT="$(mx install some-module)"; then fail "install fails when ForgeBox cannot be reached"; else pass "install fails when ForgeBox cannot be reached"; fi
assert_contains 'not found in ForgeBox' "$OUT" "the unreachable ForgeBox is reported as not found"
if [ ! -d "$SANDBOX/home/modules/some-module" ]; then pass "a failed install leaves no module folder"; else fail "a failed install leaves no module folder"; fi
if [ -z "$(ls "$SANDBOX/work")" ] || [ "$(ls "$SANDBOX/work")" = box.json ]; then pass "a failed install leaves nothing in the working folder"; else fail "a failed install leaves nothing in the working folder"; fi
finish
