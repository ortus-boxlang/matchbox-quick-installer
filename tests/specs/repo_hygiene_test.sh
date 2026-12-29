#!/bin/sh
# Repository checks: scripts parse, PowerShell files keep their BOM, the release builds and publishes everything the
# installer downloads, and the docs mention what exists.
. "$(dirname "$0")/lib.sh"

if bash -n "$INSTALLER"; then pass "install.sh parses"; else fail "install.sh parses"; fi
if bash -n "$PROJECT_ROOT/build.sh"; then pass "build.sh parses"; else fail "build.sh parses"; fi
for file in "$PROJECT_ROOT"/tests/specs/*.sh "$PROJECT_ROOT"/tests/*.sh; do
    if sh -n "$file"; then pass "$(basename "$file") parses"; else fail "$(basename "$file") parses"; fi
done
for file in "$PROJECT_ROOT"/src/completions/bash/*.bash; do
    if bash -n "$file"; then pass "$(basename "$file") parses"; else fail "$(basename "$file") parses"; fi
done

# The BoxLang sources must be valid BoxLang, not only what MatchBox accepts (a "#" in a string starts an
# expression on the JVM). Skipped where BoxLang is not installed.
if command -v boxlang >/dev/null 2>&1 && boxlang check --help 2>/dev/null | grep -q "BoxLang Check"; then
    CHECK="$(JAVA_TOOL_OPTIONS="${JAVA_TOOL_OPTIONS:-} -Dfile.encoding=UTF-8" boxlang check --source "$PROJECT_ROOT/src" 2>&1)" && pass "boxlang check accepts src/" || fail "boxlang check accepts src/ ($(printf '%s' "$CHECK" | grep -v 'Picked up' | head -c 600 | tr '\n' '|'))"
else
    printf 'SKIP [%s]: no BoxLang with a check command, so boxlang check did not run\n' "$SPEC_NAME"
fi

# Windows PowerShell 5 reads a file without a BOM as ANSI, which breaks the non-ASCII characters.
for file in "$PROJECT_ROOT"/install/*.ps1 "$PROJECT_ROOT"/src/completions/powershell/*.ps1; do
    if LC_ALL=C grep -q "$(printf '[\200-\377]')" "$file" 2>/dev/null; then
        if [ "$(head -c 3 "$file" | od -An -tx1 | tr -d ' ')" = efbbbf ]; then pass "$(basename "$file") has a BOM for its non-ASCII text"; else fail "$(basename "$file") has a BOM for its non-ASCII text"; fi
    else
        pass "$(basename "$file") is plain ASCII"
    fi
done

# build.sh builds the two programs and nothing else.
if OUT="$(PROGRAM=nope MATCHBOX_BIN=/bin/true sh -c "bash '$PROJECT_ROOT/build.sh'" 2>&1)"; then fail "build.sh refuses an unknown program"; else pass "build.sh refuses an unknown program"; fi
assert_contains 'Unknown PROGRAM: nope' "$OUT" "build.sh names the unknown program"

# Everything the installers download is published by the release workflow.
RELEASE="$(cat "$PROJECT_ROOT/.github/workflows/release.yml")"
assert_contains 'for PROGRAM in mvm mx-module' "$RELEASE" "the release builds mvm and mx-module"
assert_contains 'release-assets/completion-' "$RELEASE" "the release publishes the completion files"
assert_contains 'src/completions' "$RELEASE" "the release reads the completions folder"
INSTALL="$(cat "$INSTALLER")"
assert_contains 'completion-$name.$ext' "$INSTALL" "the installer downloads the completion assets"
assert_contains 'mx-module' "$INSTALL" "the installer downloads mx-module"
assert_contains '$tool-$PLATFORM-$ARCH' "$INSTALL" "the installer asks for each tool asset by platform"

# The docs and the changelog mention what exists.
README="$(cat "$PROJECT_ROOT/README.md")"
for word in install-matchbox mx-module --system completions https://matchbox.boxlang.io; do
    assert_contains "$word" "$README" "the README mentions $word"
done
assert_contains 'Write SHA-256 checksums' "$RELEASE" "the release workflow writes the checksum files"
assert_contains '.sha-256' "$(cat "$PROJECT_ROOT/install/install.sh")" "install.sh verifies downloads against .sha-256 files"
assert_contains 'Confirm-Checksum' "$(cat "$PROJECT_ROOT/install/install.ps1")" "install.ps1 verifies downloads"
assert_contains 'verifyAssetChecksum' "$(cat "$PROJECT_ROOT/src/mvm.bxs")" "mvm verifies the assets it downloads"
CHANGELOG="$(cat "$PROJECT_ROOT/changelog.md")"
assert_contains 'install-matchbox' "$CHANGELOG" "the changelog mentions install-matchbox"
assert_contains 'mx-module' "$CHANGELOG" "the changelog mentions mx-module"
assert_contains 'ompletions' "$CHANGELOG" "the changelog mentions completions"
finish
