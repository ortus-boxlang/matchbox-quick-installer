#!/bin/sh
# Installer/shell smoke test for the Linux distro CI matrix: install-matchbox (install/install.sh) in user and
# system mode, its version argument, uninstall, and the shell initialization MVM writes.
# It targets POSIX /bin/sh and invokes bash only for the installer and the generated init script.

set -eu

TEST_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
PROJECT_ROOT="$(dirname "$(dirname "$TEST_DIR")")"
MVM_BIN="${MVM_BIN:-$PROJECT_ROOT/build/mvm}"
if [ ! -x "$MVM_BIN" ]; then
    printf 'MVM binary is missing or not executable: %s\n' "$MVM_BIN" >&2
    exit 1
fi

SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT
FAKE_BIN="$SANDBOX/bin"
CALLS="$SANDBOX/runtime-calls.log"
mkdir -p "$FAKE_BIN"
: >"$CALLS"

# A stand-in for the mvm release asset: it records install/use calls and fakes the runtime, and hands
# everything else (doctor) to the real MVM build.
STUB="$SANDBOX/mvm-stub"
cat > "$STUB" <<EOF
#!/bin/sh
case "\$1" in
    install)
        printf '%s\n' "\$*" >>"$CALLS"
        ;;
    use)
        printf '%s\n' "\$*" >>"$CALLS"
        mkdir -p "\$MVM_HOME/bin"
        printf '#!/bin/sh\necho "matchbox version %s"\n' "\$2" >"\$MVM_HOME/bin/matchbox"
        chmod +x "\$MVM_HOME/bin/matchbox"
        ;;
    *) exec "$MVM_BIN" "\$@" ;;
esac
EOF
chmod +x "$STUB"
printf '#!/bin/sh\necho mx-module stub\n' > "$SANDBOX/mx-stub"
chmod +x "$SANDBOX/mx-stub"

# Release downloads come from the stubs; anything else is a bug in the installer.
cat > "$FAKE_BIN/curl" <<EOF
#!/bin/sh
output=""
url=""
while [ \$# -gt 0 ]; do
    case "\$1" in
        -o) shift; output=\$1 ;;
        http*) url=\$1 ;;
    esac
    shift
done
case "\$url" in
    */mvm-*) cp "$STUB" "\$output" ;;
    */mx-module-*) cp "$SANDBOX/mx-stub" "\$output" ;;
    */install.sh) cp "$PROJECT_ROOT/install/install.sh" "\$output" ;;
    */completion-*)
        file="\${url##*/completion-}"
        shell_dir="\${file##*.}"
        [ "\$shell_dir" = ps1 ] && shell_dir=powershell
        cp "$PROJECT_ROOT/src/completions/\$shell_dir/\$file" "\$output"
        ;;
    *) echo "unexpected download: \$url" >&2; exit 1 ;;
esac
EOF
chmod +x "$FAKE_BIN/curl"

FAILURES=0
fail() {
    printf 'FAIL: %s\n' "$1"
    FAILURES=$((FAILURES + 1))
}
assert_contains() {
    case "$2" in
        *"$1"*) : ;;
        *) fail "$3 (expected: $1)" ;;
    esac
}
assert_file() {
    [ -e "$1" ] || fail "$2 ($1 is missing)"
}
assert_missing() {
    [ ! -e "$1" ] || fail "$2 ($1 still exists)"
}

install_matchbox() {
    # install_matchbox <home-dir> <mvm-home> <args...>
    home_dir="$1" mvm_home="$2"
    shift 2
    HOME="$home_dir" MVM_HOME="$mvm_home" MATCHBOX_HOME="" SHELL=/bin/bash PATH="$FAKE_BIN:$PATH" \
        bash "$PROJECT_ROOT/install/install.sh" "$@" 2>&1
}

# --- user install -----------------------------------------------------------------------------------------------
HOME_DIR="$SANDBOX/home"
MVM_HOME_DIR="$SANDBOX/mvm"
mkdir -p "$HOME_DIR"
INSTALL_OUTPUT="$(install_matchbox "$HOME_DIR" "$MVM_HOME_DIR" --user --yes)"
assert_contains 'The Rust runtime for BoxLang' "$INSTALL_OUTPUT" "banner shows tagline"
assert_contains 'https://matchbox.boxlang.io/' "$INSTALL_OUTPUT" "banner shows product URL"
assert_contains 'Installation plan' "$INSTALL_OUTPUT" "installer shows plan"
assert_contains 'Mode       user' "$INSTALL_OUTPUT" "installer reports user mode"
assert_contains 'MatchBox is ready' "$INSTALL_OUTPUT" "installer finishes"
assert_contains 'source ~/.bashrc' "$INSTALL_OUTPUT" "installer tells user what to source"
assert_contains 'install latest' "$(cat "$CALLS")" "default version is latest"
assert_contains 'use latest' "$(cat "$CALLS")" "the installed version is activated"
for tool in mvm mx-module install-matchbox; do
    [ -x "$MVM_HOME_DIR/bin/$tool" ] || fail "$tool was installed in MVM_HOME/bin"
done

INIT_FILE="$MVM_HOME_DIR/scripts/mvm-init.sh"
PROFILE_FILE="$HOME_DIR/.bashrc"
[ -f "$INIT_FILE" ] || fail "generated init script exists"
[ -f "$PROFILE_FILE" ] || fail "shell profile was updated"
for completion in mvm.bash mvm.zsh mvm.fish; do
    [ -f "$MVM_HOME_DIR/completions/$completion" ] || fail "$completion was installed"
done
if [ -f "$INIT_FILE" ]; then
    INIT_CONTENTS="$(cat "$INIT_FILE")"
    assert_contains 'MATCHBOX_HOME="${MATCHBOX_HOME:-$HOME/.matchbox}"' "$INIT_CONTENTS" "init declares MATCHBOX_HOME"
    assert_contains 'export MATCHBOX_HOME' "$INIT_CONTENTS" "init exports MATCHBOX_HOME"
    assert_contains '$MATCHBOX_HOME/bin' "$INIT_CONTENTS" "init adds MATCHBOX_HOME/bin"
    assert_contains 'completions/mvm.bash' "$INIT_CONTENTS" "init loads Bash completions"
fi
if [ -f "$PROFILE_FILE" ]; then
    assert_contains '$MVM_HOME/scripts/mvm-init.sh' "$(cat "$PROFILE_FILE")" "profile sources MVM init"
fi

# --- version argument, existing install, check, uninstall ---------------------------------------------------------
: >"$CALLS"
VERSION_OUTPUT="$(install_matchbox "$HOME_DIR" "$MVM_HOME_DIR" 1.2.3 --user --yes --force)"
assert_contains 'Version    MatchBox 1.2.3' "$VERSION_OUTPUT" "plan names the requested version"
assert_contains 'install 1.2.3 --force' "$(cat "$CALLS")" "version and --force reach mvm install"
assert_contains 'use 1.2.3' "$(cat "$CALLS")" "the requested version is activated"

: >"$CALLS"
KEEP_OUTPUT="$(install_matchbox "$HOME_DIR" "$MVM_HOME_DIR" --user --yes --keep-existing)"
assert_contains 'is already installed. Keeping it.' "$KEEP_OUTPUT" "--keep-existing leaves an installed MatchBox"
[ ! -s "$CALLS" ] || fail "--keep-existing installed nothing"

UNINSTALL_OUTPUT="$(install_matchbox "$HOME_DIR" "$MVM_HOME_DIR" --user --yes --uninstall)"
assert_contains 'Removed' "$UNINSTALL_OUTPUT" "uninstall reports the removal"
assert_missing "$MVM_HOME_DIR" "uninstall removed MVM_HOME"

if install_matchbox "$HOME_DIR" "$MVM_HOME_DIR" --bogus >/dev/null 2>&1; then
    fail "an unknown option is refused"
fi
HELP_OUTPUT="$(bash "$PROJECT_ROOT/install/install.sh" --help)"
assert_contains 'install-matchbox [version] [options]' "$HELP_OUTPUT" "help shows the usage"
assert_contains '--system' "$HELP_OUTPUT" "help lists --system"

# --- system install (root only: it writes outside the user's home) -----------------------------------------------
if [ "$(id -u)" -eq 0 ]; then
    SYSTEM_HOME="$SANDBOX/system-mvm"
    LINK_DIR="$SANDBOX/system-bin"
    PROFILE_DIR="$SANDBOX/profile.d"
    mkdir -p "$LINK_DIR" "$PROFILE_DIR"
    SYSTEM_OUTPUT="$(HOME="$HOME_DIR" MVM_INSTALL_HOME="$SYSTEM_HOME" MVM_LINK_DIR="$LINK_DIR" MVM_PROFILE_DIR="$PROFILE_DIR" \
        MATCHBOX_HOME="" SHELL=/bin/bash PATH="$FAKE_BIN:$PATH" bash "$PROJECT_ROOT/install/install.sh" --system --yes 2>&1)"
    assert_contains 'Mode       system' "$SYSTEM_OUTPUT" "installer reports system mode"
    for tool in mvm mx-module matchbox install-matchbox; do
        [ -x "$LINK_DIR/$tool" ] || fail "$tool was linked for every user"
    done
    assert_contains "MVM_HOME" "$(cat "$LINK_DIR/matchbox")" "the system wrapper points MVM_HOME at the system folder"
    assert_file "$PROFILE_DIR/matchbox.sh" "a profile.d script adds the module launcher folder"
    [ "$("$LINK_DIR/matchbox" --version)" = "matchbox version latest" ] || fail "the linked matchbox runs"
    HOME="$HOME_DIR" MVM_INSTALL_HOME="$SYSTEM_HOME" MVM_LINK_DIR="$LINK_DIR" MVM_PROFILE_DIR="$PROFILE_DIR" \
        bash "$PROJECT_ROOT/install/install.sh" --system --uninstall --yes >/dev/null 2>&1
    assert_missing "$SYSTEM_HOME" "system uninstall removed the install folder"
    assert_missing "$LINK_DIR/matchbox" "system uninstall removed the linked commands"
else
    if HOME="$HOME_DIR" bash "$PROJECT_ROOT/install/install.sh" --system --yes >/dev/null 2>&1; then
        fail "--system without root is refused"
    fi
fi

# --- MATCHBOX_HOME in a fresh shell -------------------------------------------------------------------------------
HOME2="$SANDBOX/home2"
MVM2="$SANDBOX/mvm2"
mkdir -p "$HOME2"
install_matchbox "$HOME2" "$MVM2" --user --yes >/dev/null
SHELL_COMMAND='source "$HOME/.bashrc"; source "$HOME/.bashrc"; echo "$MATCHBOX_HOME"; echo "$PATH"'
DEFAULT_OUTPUT="$(HOME="$HOME2" MVM_HOME="$MVM2" MATCHBOX_HOME="" bash --noprofile --norc -c "$SHELL_COMMAND")"
assert_contains "$HOME2/.matchbox" "$DEFAULT_OUTPUT" "MATCHBOX_HOME defaults to ~/.matchbox"
DEFAULT_COUNT="$(printf '%s\n' "$DEFAULT_OUTPUT" | grep -F -o "$HOME2/.matchbox/bin" | wc -l | tr -d ' ')"
[ "$DEFAULT_COUNT" = "1" ] || fail "MATCHBOX_HOME/bin is added exactly once (found $DEFAULT_COUNT)"

CUSTOM_HOME="$SANDBOX/custom-matchbox"
CUSTOM_OUTPUT="$(HOME="$HOME2" MVM_HOME="$MVM2" MATCHBOX_HOME="$CUSTOM_HOME" bash --noprofile --norc -c "$SHELL_COMMAND")"
assert_contains "$CUSTOM_HOME" "$CUSTOM_OUTPUT" "MATCHBOX_HOME override is preserved"
CUSTOM_COUNT="$(printf '%s\n' "$CUSTOM_OUTPUT" | grep -F -o "$CUSTOM_HOME/bin" | wc -l | tr -d ' ')"
[ "$CUSTOM_COUNT" = "1" ] || fail "custom MATCHBOX_HOME/bin is added exactly once (found $CUSTOM_COUNT)"

if [ "$FAILURES" -ne 0 ]; then
    printf '%s installer smoke assertion(s) failed.\n' "$FAILURES" >&2
    exit 1
fi
printf 'Installer smoke test passed.\n'
