#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MATCHBOX_BIN="${MATCHBOX_BIN:-}"
if [[ -z "$MATCHBOX_BIN" && -x "$ROOT/../matchbox/target/release/matchbox" ]]; then
    MATCHBOX_BIN="$ROOT/../matchbox/target/release/matchbox"
fi
if [[ -z "$MATCHBOX_BIN" ]]; then
    MATCHBOX_BIN="$(command -v matchbox)" || {
        echo "MatchBox is required. Install it or set MATCHBOX_BIN." >&2
        exit 1
    }
fi

VERSION_FROM_BOX="$(grep -m1 '"version"' "$ROOT/box.json" | cut -d '"' -f 4)"
BRANCH="$(git -C "$ROOT" branch --show-current 2>/dev/null || true)"
if [[ -z "${MVM_VERSION:-}" ]]; then
    MVM_VERSION="$VERSION_FROM_BOX"
    if [[ "$BRANCH" == "main" ]]; then
        MVM_VERSION="${MVM_VERSION%-snapshot}"
    elif [[ "$BRANCH" == "development" && "$MVM_VERSION" != *-snapshot ]]; then
        MVM_VERSION+="-snapshot"
    fi
fi
MVM_COMMIT="${MVM_COMMIT:-$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || echo unknown)}"
MVM_BUILT_ON="${MVM_BUILT_ON:-$(date -u +'%Y-%m-%dT%H:%M:%SZ')}"
# PROGRAM picks what to build: mvm (default) or mx-module. Both carry the same version.
PROGRAM="${PROGRAM:-mvm}"
case "$PROGRAM" in
    mvm) PREFIX=MVM ;;
    mx-module) PREFIX=MX ;;
    *) echo "Unknown PROGRAM: $PROGRAM (use mvm or mx-module)" >&2; exit 1 ;;
esac
OUTPUT="$ROOT/${MVM_OUTPUT:-build/$PROGRAM}"
SOURCE="$ROOT/build/$PROGRAM.bxs"
mkdir -p "$(dirname "$OUTPUT")"
sed \
    -e "s|^${PREFIX}_VERSION = .*;|${PREFIX}_VERSION = \"$MVM_VERSION\";|" \
    -e "s|^${PREFIX}_COMMIT = .*;|${PREFIX}_COMMIT = \"$MVM_COMMIT\";|" \
    -e "s|^${PREFIX}_BUILT_ON = .*;|${PREFIX}_BUILT_ON = \"$MVM_BUILT_ON\";|" \
    "$ROOT/src/$PROGRAM.bxs" > "$SOURCE"
"$MATCHBOX_BIN" --target native --output "$OUTPUT" "$SOURCE"
if [[ "$OUTPUT" != *.exe ]]; then chmod +x "$OUTPUT"; fi
