#!/bin/sh
# Inner test runner used by tests/run-all.sh inside each Linux distro container, and by CI.
# It builds MVM and mx-module with MatchBox (skipped on musl, where the glibc binaries cannot run and the specs
# that need them skip themselves), then runs every tests/specs/*_test.sh in alphabetical order.

set -eu

PROJECT_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
cd "$PROJECT_ROOT"

is_musl() {
    command -v ldd >/dev/null 2>&1 && ldd --version 2>&1 | grep -qi musl
}

if is_musl || [ -n "${MVM_SPECS_ONLY:-}" ]; then
    printf 'Skipping the MVM and mx-module builds: the specs that need them will skip.\n'
else
    if [ -z "${MATCHBOX_BIN:-}" ]; then
        if ! command -v curl >/dev/null 2>&1; then
            printf 'curl is required to install the MatchBox compiler.\n' >&2
            exit 1
        fi
        printf 'Downloading MatchBox compiler for linux-x64...\n'
        curl -fsSL \
            https://github.com/ortus-boxlang/matchbox/releases/latest/download/matchbox-linux-x64 \
            -o /usr/local/bin/matchbox
        chmod +x /usr/local/bin/matchbox
        MATCHBOX_BIN=matchbox
    fi
    export MATCHBOX_BIN

    printf 'Building MVM and mx-module in the container...\n'
    ./build.sh
    PROGRAM=mx-module ./build.sh
    export MVM_BIN="$PROJECT_ROOT/build/mvm"
    export MX_BIN="$PROJECT_ROOT/build/mx-module"
fi

failed=0
count=0
for spec in "$PROJECT_ROOT"/tests/specs/*_test.sh; do
    count=$((count + 1))
    printf '\n=== %s\n' "$(basename "$spec")"
    if ! sh "$spec"; then
        failed=$((failed + 1))
        printf 'SPEC FAILED: %s\n' "$(basename "$spec")" >&2
    fi
done

printf '\n%s spec file(s), %s failed.\n' "$count" "$failed"
[ "$failed" -eq 0 ]
