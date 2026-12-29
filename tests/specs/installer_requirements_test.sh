#!/bin/sh
# The requirements check: curl or wget, a package manager to install curl, and the glibc requirement.
. "$(dirname "$0")/lib.sh"
setup_sandbox

# A PATH that holds the tools the installer uses but neither curl nor wget.
MINIMAL="$SANDBOX/minimal"
mkdir -p "$MINIMAL"
for tool in bash sh uname mktemp sed tr head tail cat rm mkdir mv cp chmod id wc grep sleep dirname basename date sort cut tee awk env ls ln readlink stty tput find printf test; do
    path="$(ls /usr/bin/"$tool" /bin/"$tool" 2>/dev/null | head -n 1 || true)"
    case "$path" in /*) ;; *) path="$(command -v "$tool" 2>/dev/null || true)" ;; esac
    case "$path" in /*) ln -sf "$path" "$MINIMAL/$tool" ;; esac
done

cp "$FAKE_BIN/ldd" "$MINIMAL/ldd"

run_minimal() {
    HOME="$HOME_DIR" MVM_HOME="$MVM_HOME_DIR" MATCHBOX_HOME="" SHELL=/bin/bash PATH="$MINIMAL" \
        "$MINIMAL/bash" "$INSTALLER" "$@" 2>&1
}

# No curl and no wget, and nothing to install it with: a clear error and a nonzero exit.
if OUT="$(run_minimal --user --yes)"; then fail "a missing curl stops the install"; else pass "a missing curl stops the install"; fi
assert_contains 'curl or wget is required' "$OUT" "the error names the requirement"

# --yes installs curl through the package manager (a fake apt-get that provides the fake curl).
cat >"$MINIMAL/apt-get" <<APT
#!/bin/sh
case "\$1" in
    update) exit 0 ;;
esac
for argument in "\$@"; do
    if [ "\$argument" = curl ]; then cp "$FAKE_BIN/curl" "$MINIMAL/curl"; chmod +x "$MINIMAL/curl"; fi
done
exit 0
APT
chmod +x "$MINIMAL/apt-get"
printf '#!/bin/sh\nexec "$@"\n' >"$MINIMAL/sudo"
chmod +x "$MINIMAL/sudo"
OUT="$(run_minimal --user --yes --without-runtime)"
assert_contains 'Installed curl' "$OUT" "--yes installs a missing curl"
assert_contains 'MVM and mx-module installed' "$OUT" "the install continues once curl is there"
rm -f "${MINIMAL:?}/curl" "${MINIMAL:?}/apt-get"
rm -rf "${MVM_HOME_DIR:?}"

# wget is enough.
cat >"$MINIMAL/wget" <<WGET
#!/bin/sh
output=""
url=""
while [ \$# -gt 0 ]; do
    case "\$1" in
        -O) shift; output=\$1 ;;
        http*) url=\$1 ;;
    esac
    shift
done
# Like wget -S: the response status goes to stderr.
if "$FAKE_BIN/curl" -o "\$output" "\$url" >/dev/null; then
    echo "  HTTP/1.1 200 OK" >&2
else
    echo "  HTTP/1.1 404 Not Found" >&2
    exit 8
fi
WGET
chmod +x "$MINIMAL/wget"
OUT="$(run_minimal --user --yes --without-runtime)"
assert_contains 'MVM and mx-module installed' "$OUT" "wget alone is enough"
rm -rf "${MVM_HOME_DIR:?}"

# musl systems are refused, before anything is downloaded.
if [ "$(uname -s)" = Linux ]; then
    # musl's ldd prints its identity and exits 1, which the installer must not mistake for "not musl".
    printf '#!/bin/sh\necho "musl libc (x86_64)"\nexit 1\n' >"$FAKE_BIN/ldd"
    chmod +x "$FAKE_BIN/ldd"
    : >"$DOWNLOADS"
    if OUT="$(run_installer --user --yes)"; then fail "a musl system is refused"; else pass "a musl system is refused"; fi
    assert_contains 'glibc' "$OUT" "the refusal names glibc"
    assert_contains 'Alpine' "$OUT" "the refusal names Alpine"
    if [ ! -s "$DOWNLOADS" ]; then pass "nothing is downloaded on a musl system"; else fail "nothing is downloaded on a musl system"; fi
fi
finish
