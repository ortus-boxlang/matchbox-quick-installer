#!/bin/sh
# Shared helpers for the installer specs. A spec sources this file, calls `setup_sandbox`, then runs the
# installer against stand-ins for the release downloads, so no spec touches the network or the real home.
#
#   MVM_BIN  the real MVM build (optional): specs that need it call `require_mvm` and are skipped without it
#   MX_BIN   the real mx-module build (optional): `require_mx`

set -eu

TEST_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
PROJECT_ROOT="$(dirname "$(dirname "$TEST_DIR")")"
INSTALLER="$PROJECT_ROOT/install/install.sh"
FAILURES=0
SPEC_NAME="$(basename "$0")"

fail() {
    printf 'FAIL [%s]: %s\n' "$SPEC_NAME" "$1"
    FAILURES=$((FAILURES + 1))
}

pass() {
    printf 'PASS [%s]: %s\n' "$SPEC_NAME" "$1"
}

skip_spec() {
    printf 'SKIP [%s]: %s\n' "$SPEC_NAME" "$1"
    exit 0
}

assert_contains() {
    # assert_contains <needle> <haystack> <message>
    case "$2" in
        *"$1"*) pass "$3" ;;
        *) fail "$3 (expected to find: $1; got: $(printf '%s' "$2" | head -c 400 | tr '\n' '|'))" ;;
    esac
}

assert_not_contains() {
    case "$2" in
        *"$1"*) fail "$3 (did not expect: $1)" ;;
        *) pass "$3" ;;
    esac
}

assert_equals() {
    # assert_equals <expected> <actual> <message>
    if [ "$1" = "$2" ]; then pass "$3"; else fail "$3 (expected '$1', got '$2')"; fi
}

assert_file() {
    if [ -e "$1" ]; then pass "$2"; else fail "$2 ($1 is missing)"; fi
}

assert_executable() {
    if [ -x "$1" ]; then pass "$2"; else fail "$2 ($1 is not executable)"; fi
}

assert_missing() {
    if [ ! -e "$1" ]; then pass "$2"; else fail "$2 ($1 still exists)"; fi
}

require_mvm() {
    MVM_BIN="${MVM_BIN:-$PROJECT_ROOT/build/mvm}"
    [ -x "$MVM_BIN" ] || skip_spec "needs the MVM build (MVM_BIN)"
}

require_mx() {
    MX_BIN="${MX_BIN:-$PROJECT_ROOT/build/mx-module}"
    [ -x "$MX_BIN" ] || skip_spec "needs the mx-module build (MX_BIN)"
}

require_root() {
    [ "$(id -u)" -eq 0 ] || skip_spec "needs root"
}

require_non_root() {
    [ "$(id -u)" -ne 0 ] || skip_spec "needs a normal user"
}

# Creates the sandbox and the fake release downloads:
#   $SANDBOX/home        HOME of the fake user
#   $SANDBOX/mvm         MVM_HOME
#   $SANDBOX/bin         a PATH folder with a fake curl
#   $CALLS               one line per `mvm install` / `mvm use` call the installer made
#   $DOWNLOADS           one line per URL the installer downloaded
setup_sandbox() {
    SANDBOX="$(mktemp -d)"
    trap 'rm -rf "$SANDBOX"' EXIT
    HOME_DIR="$SANDBOX/home"
    MVM_HOME_DIR="$SANDBOX/mvm"
    FAKE_BIN="$SANDBOX/bin"
    CALLS="$SANDBOX/runtime-calls.log"
    DOWNLOADS="$SANDBOX/downloads.log"
    mkdir -p "$HOME_DIR" "$FAKE_BIN"
    : >"$CALLS"
    : >"$DOWNLOADS"

    # The matchbox shim `mvm use` leaves behind. MVM_STUB_OLD_RUNTIME=1 makes it a release without module entry points.
    cat >"$SANDBOX/write-shim" <<'SHIM'
#!/bin/sh
mkdir -p "$MVM_HOME/bin"
if [ -n "${MVM_STUB_OLD_RUNTIME:-}" ]; then
    printf '#!/bin/sh\necho "matchbox version %s"\n' "$1" >"$MVM_HOME/bin/matchbox"
else
    printf '#!/bin/sh\nif [ "$1" = --help ]; then echo "usage: matchbox module:<name>"; else echo "matchbox version %s"; fi\n' "$1" >"$MVM_HOME/bin/matchbox"
fi
chmod +x "$MVM_HOME/bin/matchbox"
SHIM
    chmod +x "$SANDBOX/write-shim"

    # The mvm release asset: records install/use, fakes the runtime, and hands everything else to the real build.
    MVM_STUB="$SANDBOX/mvm-stub"
    {
        printf '#!/bin/sh\n'
        printf 'case "$1" in\n'
        printf '    install) printf "%%s\\n" "$*" >>"%s"; echo "mvm stub: install $2"; [ -z "${MVM_STUB_FAIL:-}" ] || { echo "stub failure" >&2; exit 1; } ;;\n' "$CALLS"
        printf '    use)\n'
        printf '        printf "%%s\\n" "$*" >>"%s"\n' "$CALLS"
        printf '        "%s" "$2"\n' "$SANDBOX/write-shim"
        printf '        ;;\n'
        printf '    *) if [ -x "%s" ]; then exec "%s" "$@"; fi ;;\n' "${MVM_BIN:-/nonexistent}" "${MVM_BIN:-/nonexistent}"
        printf 'esac\n'
    } >"$MVM_STUB"
    chmod +x "$MVM_STUB"
    printf '#!/bin/sh\necho "mx-module stub"\n' >"$SANDBOX/mx-stub"
    chmod +x "$SANDBOX/mx-stub"

    cat >"$FAKE_BIN/curl" <<EOF
#!/bin/sh
output=""
url=""
wformat=""
while [ \$# -gt 0 ]; do
    case "\$1" in
        -o) shift; output=\$1 ;;
        -w) shift; wformat=\$1 ;;
        http*) url=\$1 ;;
    esac
    shift
done
printf '%s\n' "\$url" >>"$DOWNLOADS"
case "\$url" in
    *.sha-256)
        # The checksum file of an asset: the hash of what the fake curl serves for that asset.
        # With -w the status is printed instead, as curl does without -f: CURL_SIDECAR_STATUS=503 is a failing server.
        if [ -n "\${CURL_SIDECAR_STATUS:-}" ]; then printf '%s' "\$CURL_SIDECAR_STATUS"; exit 0; fi
        if [ -n "\${CURL_NO_CHECKSUMS:-}" ]; then printf '404'; exit 0; fi
        asset="\$output.asset"
        "\$0" -fsSL "\${url%.sha-256}" -o "\$asset" || exit \$?
        hash="\$( (sha256sum "\$asset" 2>/dev/null || shasum -a 256 "\$asset") | cut -d' ' -f1)"
        rm -f "\$asset"
        [ -z "\${CURL_BAD_CHECKSUM:-}" ] || hash=0000000000000000000000000000000000000000000000000000000000000000
        printf '%s  %s\\n' "\$hash" "\${url%.sha-256}" >"\$output"
        ;;
    *api.github.com*releases/latest*) printf '{"tag_name": "v%s"}' "\${MATCHBOX_LATEST:-9.9.9}" >"\$output" ;;
    */mvm-*) [ -z "\${CURL_FAIL_MVM:-}" ] || { echo "curl: (22) The requested URL returned error: 404" >&2; exit 22; }; cp "$MVM_STUB" "\$output" ;;
    */mx-module-*) cp "$SANDBOX/mx-stub" "\$output" ;;
    */install.sh) cp "$INSTALLER" "\$output" ;;
    */completion-*)
        file="\${url##*/completion-}"
        shell_dir="\${file##*.}"
        [ "\$shell_dir" = ps1 ] && shell_dir=powershell
        cp "$PROJECT_ROOT/src/completions/\$shell_dir/\$file" "\$output"
        ;;
    *) echo "unexpected download: \$url" >&2; exit 1 ;;
esac
[ -z "\$wformat" ] || printf '200'
EOF
    chmod +x "$FAKE_BIN/curl"
    # The specs do not depend on the libc of the machine they run on: the musl refusal has its own spec.
    printf '#!/bin/sh\necho "ldd (GNU libc) 2.39"\n' >"$FAKE_BIN/ldd"
    chmod +x "$FAKE_BIN/ldd"
}

# Runs the installer as the fake user. Output (stdout and stderr) is printed; the exit status is kept in $?.
#   run_installer <args...>
run_installer() {
    HOME="$HOME_DIR" MVM_HOME="$MVM_HOME_DIR" MATCHBOX_HOME="" SHELL=/bin/bash PATH="$FAKE_BIN:$PATH" \
        MVM_INSTALL_HOME="${MVM_INSTALL_HOME:-$SANDBOX/system-mvm}" MVM_LINK_DIR="${MVM_LINK_DIR:-$SANDBOX/system-bin}" \
        MVM_PROFILE_DIR="${MVM_PROFILE_DIR:-$SANDBOX/profile.d}" \
        bash "$INSTALLER" "$@" 2>&1
}

finish() {
    if [ "$FAILURES" -ne 0 ]; then
        printf '%s assertion(s) failed in %s.\n' "$FAILURES" "$SPEC_NAME" >&2
        exit 1
    fi
}
