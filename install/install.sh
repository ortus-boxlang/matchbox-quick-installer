#!/usr/bin/env bash
# install-matchbox: installs MatchBox (RUST), MVM and mx-module, for the current user or system wide.
# Run it with curl, or later as `install-matchbox`. See --help.
set -euo pipefail

INSTALLER_VERSION="2.1.0"
REPOSITORY="ortus-boxlang/matchbox-quick-installer"
RUNTIME_REPOSITORY="ortus-boxlang/matchbox"
PRODUCT_URL="https://matchbox.boxlang.io/"
SCRIPT_URL="https://raw.githubusercontent.com/$REPOSITORY/main/install/install.sh"

TARGET_VERSION="latest"
MODE=""
FORCE=no
ACTION=install
KEEP_EXISTING=no
WITH_RUNTIME=yes
VERBOSE=no
NON_INTERACTIVE=no
if [[ "${MVM_NON_INTERACTIVE:-0}" == "1" || "${MVM_NON_INTERACTIVE:-}" == "true" ]]; then
    NON_INTERACTIVE=yes
fi

show_help() {
    cat <<EOF
MatchBox quick installer v$INSTALLER_VERSION

Installs MatchBox (RUST), the MVM version manager and the mx-module module manager.

USAGE
  install-matchbox [version] [options]

ARGUMENTS
  [version]          'latest' (default), 'snapshot', or an exact version such as 1.2.3

OPTIONS
  -h, --help         Show this help
      --system       Install system wide (needs root: sudo install-matchbox --system)
      --user         Install for the current user, even when running as root
      --force        Reinstall even if the version is already installed
      --keep-existing  Exit cleanly when MatchBox is already installed
      --uninstall    Remove MVM, mx-module and the MatchBox versions this installer put on the machine
      --check-update Report whether a newer MatchBox release exists
      --without-runtime  Install MVM and mx-module only; install MatchBox later with: mvm install latest
  -y, --yes, --non-interactive
                     Never prompt, use the recommended answers and install missing requirements
      --verbose      Show the output of every step

LOCATIONS
  user    MVM_HOME (default ~/.mvm), commands in MVM_HOME/bin, runtime home ~/.matchbox
  system  /usr/local/mvm (MVM_INSTALL_HOME), commands in /usr/local/bin, runtime home ~/.matchbox per user

ENVIRONMENT
  MVM_HOME, MVM_INSTALL_HOME, MATCHBOX_HOME, MVM_VERSION (the MVM release to install), GITHUB_TOKEN

Learn more: $PRODUCT_URL
EOF
}

while (($#)); do
    case "$1" in
        -h|--help) show_help; exit 0 ;;
        --system) MODE=system ;;
        --user) MODE=user ;;
        --force) FORCE=yes ;;
        --keep-existing) KEEP_EXISTING=yes ;;
        --uninstall) ACTION=uninstall ;;
        --check-update) ACTION=check ;;
        --without-runtime) WITH_RUNTIME=no ;;
        --verbose) VERBOSE=yes ;;
        -y|--yes|--non-interactive) NON_INTERACTIVE=yes ;;
        -*) printf 'Unknown option: %s\nRun install-matchbox --help.\n' "$1" >&2; exit 1 ;;
        *) TARGET_VERSION="$1" ;;
    esac
    shift
done
if [[ -z "$MODE" && "$(id -u)" -eq 0 && "$ACTION" != check ]]; then MODE=system; fi
[[ -n "$MODE" ]] || MODE=user

if [[ "$MODE" == system ]]; then
    MVM_HOME="${MVM_INSTALL_HOME:-/usr/local/mvm}"
    LINK_DIR="${MVM_LINK_DIR:-/usr/local/bin}"
else
    MVM_HOME="${MVM_HOME:-$HOME/.mvm}"
    LINK_DIR=""
fi
MATCHBOX_HOME="${MATCHBOX_HOME:-$HOME/.matchbox}"
export MATCHBOX_HOME
PROFILE_DIR="${MVM_PROFILE_DIR:-/etc/profile.d}"

COLOR_RESET="" COLOR_BOLD="" COLOR_DIM="" COLOR_ACCENT="" COLOR_SUCCESS="" COLOR_WARNING="" COLOR_ERROR=""
RICH_TERMINAL=no
CURSOR_SAVED=no
TEMP_DIR=""

cleanup() {
    local status=$?
    if [[ -n "${TEMP_DIR:-}" ]]; then rm -rf "${TEMP_DIR:?}"; fi
    if [[ -n "${INSTALL_LOG:-}" && -f "$INSTALL_LOG" ]]; then
        if ((status == 0)); then rm -f "${INSTALL_LOG:?}"; else printf '  %s!%s  Installer log: %s\n' "$COLOR_WARNING" "$COLOR_RESET" "$INSTALL_LOG" >&2; fi
    fi
    if [[ "$CURSOR_SAVED" == "yes" ]]; then
        printf '\0338\033[?25h'
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ -t 1 && -t 2 && "${TERM:-dumb}" != "dumb" && -z "${NO_COLOR:-}" ]]; then
    COLOR_RESET=$'\033[0m' COLOR_BOLD=$'\033[1m' COLOR_DIM=$'\033[2m'
    COLOR_ACCENT=$'\033[36m' COLOR_SUCCESS=$'\033[32m'
    COLOR_WARNING=$'\033[33m' COLOR_ERROR=$'\033[31m'
fi

PROMPT_DEVICE=""
if [[ "$NON_INTERACTIVE" == "no" && -t 1 && -r /dev/tty && -w /dev/tty ]]; then
    PROMPT_DEVICE=/dev/tty
    if command -v stty >/dev/null 2>&1; then
        read -r rows columns < <(stty size <"$PROMPT_DEVICE" 2>/dev/null || true)
        if [[ "${rows:-0}" =~ ^[0-9]+$ && "${columns:-0}" =~ ^[0-9]+$ ]] && ((rows >= 24 && columns >= 64)); then
            RICH_TERMINAL=yes
        fi
    fi
fi

show_banner() {
    local -a lines=(
        '  ▄██████████████████████▄'
        '▄██▀▀          ▄▄      ▀▀██▄'
        '██▀          ▄███        ███'
        '██          ▄█████▄       ██'
        '██     ▄▄   ████████▄     ██'
        '██    ▄███▄ █████████▄    ██'
        '██    ████████  ██████    ██'
        '██    █████▀██   ▀████    ██'
        '██     ████       ███▀    ██'
        '██▄     ▀██▄▄   ▄██▀     ███'
        '▀██▄▄     ▀▀▀▀▀▀▀▀     ▄▄██▀'
        '  ▀██████████████████████▀'
    )
    local -a colors=(
        $'\033[38;2;0;255;120m' $'\033[38;2;0;247;140m'
        $'\033[38;2;0;238;158m' $'\033[38;2;0;229;177m'
        $'\033[38;2;0;220;195m' $'\033[38;2;0;211;213m'
        $'\033[38;2;0;201;230m' $'\033[38;2;0;192;247m'
        $'\033[38;2;0;183;255m' $'\033[38;2;0;174;255m'
        $'\033[38;2;0;165;255m' $'\033[38;2;0;155;255m'
        $'\033[38;2;0;148;255m' $'\033[38;2;0;141;255m'
        $'\033[38;2;0;135;255m' $'\033[38;2;0;130;255m'
    )
    local i color=""
    printf '\n'
    for i in "${!lines[@]}"; do
        if [[ -n "$COLOR_RESET" ]]; then color="${colors[$i]}"; else color=""; fi
        printf '%b%s%b\n' "$color" "${lines[$i]}" "$COLOR_RESET"
    done
    printf '\n'
    printf '  %s%sMATCHBOX VERSION MANAGER%s\n' "$COLOR_BOLD" "$COLOR_ACCENT" "$COLOR_RESET"
    printf '  The Rust runtime for BoxLang\n'
    printf '  %s%s%s\n' "$COLOR_DIM" "$PRODUCT_URL" "$COLOR_RESET"
    if [[ -n "$PROMPT_DEVICE" ]]; then
        printf '\n  Interactive installer\n'
    fi
    printf '\n'
}

section() {
    printf '\n  %s%s%s%s\n\n' "$COLOR_ACCENT" "$COLOR_BOLD" "$*" "$COLOR_RESET"
}

divider() {
    if [[ "$RICH_TERMINAL" == "yes" ]]; then
        printf '  %s────────────────────────────────────────────────────────────%s\n' "$COLOR_DIM" "$COLOR_RESET"
    fi
}

info() {
    printf '  %s✓%s  %s\n' "$COLOR_SUCCESS" "$COLOR_RESET" "$*"
}

note() {
    printf '  %s!%s  %s\n' "$COLOR_WARNING" "$COLOR_RESET" "$*" >&2
}

die() {
    printf '  %s×%s  %s\n' "$COLOR_ERROR" "$COLOR_RESET" "$*" >&2
    exit 1
}

# Every task writes to the installer log. It is removed when the install succeeds and kept, with its path
# printed, when something fails.
INSTALL_LOG=""

log_line() {
    if [[ -n "$INSTALL_LOG" ]]; then printf '%s\n' "$*" >>"$INSTALL_LOG"; fi
}

task_failed() {
    # task_failed <label> <task-output-file>
    printf '\r\033[K' 2>/dev/null || true
    cat "$2" >&2
    log_line "FAILED: $1"
    die "$1 failed. The installer log is $INSTALL_LOG"
}

run_command() {
    local label="$1" output="$TEMP_DIR/task.log"
    shift
    log_line "> $label: $*"
    if "$@" >"$output" 2>&1; then
        cat "$output" >>"$INSTALL_LOG"
        info "$label"
        if [[ "$VERBOSE" == yes ]]; then cat "$output"; fi
    else
        cat "$output" >>"$INSTALL_LOG"
        task_failed "$label" "$output"
    fi
}

# Runs a command with a spinner and the elapsed time. When TASK_FILE and TASK_TOTAL (bytes) are set, the
# size of TASK_FILE shows as a real download percentage and bar instead.
run_task_progress() {
    local label="$1" output="$TEMP_DIR/progress.log"
    shift
    local pid frame=0 percent size filled bar i started elapsed
    local -a frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
    if [[ "$RICH_TERMINAL" != "yes" ]]; then
        run_command "$label" "$@"
        return
    fi
    log_line "> $label: $*"
    "$@" >"$output" 2>&1 &
    pid=$!
    started=$SECONDS
    while kill -0 "$pid" 2>/dev/null; do
        elapsed=$((SECONDS - started))
        if [[ -n "${TASK_FILE:-}" && "${TASK_TOTAL:-0}" -gt 0 && -f "$TASK_FILE" ]]; then
            size="$(wc -c <"$TASK_FILE" | tr -d ' ')"
            percent=$((size * 100 / TASK_TOTAL))
            if ((percent > 99)); then percent=99; fi
            filled=$((percent / 4))
            bar=""
            for ((i = 0; i < 25; i++)); do
                if ((i < filled)); then bar+='█'; else bar+='░'; fi
            done
            printf '\r  %s%s%s  %-34s [%s] %3d%%' "$COLOR_ACCENT" "${frames[$((frame % 10))]}" "$COLOR_RESET" "$label" "$bar" "$percent"
        else
            printf '\r  %s%s%s  %-34s %s%ds%s' "$COLOR_ACCENT" "${frames[$((frame % 10))]}" "$COLOR_RESET" "$label" "$COLOR_DIM" "$elapsed" "$COLOR_RESET"
        fi
        frame=$((frame + 1))
        sleep 0.1
    done
    cat "$output" >>"$INSTALL_LOG"
    if wait "$pid"; then
        printf '\r\033[K'
        info "$label"
        if [[ "$VERBOSE" == yes ]]; then cat "$output"; fi
    else
        task_failed "$label" "$output"
    fi
}

content_length() {
    # Size in bytes of the file at a URL, or 0 when the server does not say.
    local length=""
    if command -v curl >/dev/null 2>&1; then
        length="$(curl -fsSLI --retry 2 "$1" 2>/dev/null | tr -d '\r' | sed -n 's/^[Cc]ontent-[Ll]ength: *//p' | tail -n 1)"
    fi
    if [[ "$length" =~ ^[0-9]+$ ]]; then printf '%s' "$length"; else printf '0'; fi
}

fetch_with_progress() {
    # fetch_with_progress <label> <url> <output>
    local total
    total="$(content_length "$2")"
    TASK_FILE="$3" TASK_TOTAL="$total" run_task_progress "$1" fetch "$2" "$3"
}

read_menu_key() {
    local continuation
    MENU_KEY=""
    IFS= read -rsn1 MENU_KEY <"$PROMPT_DEVICE" || return 1
    if [[ "$MENU_KEY" == $'\033' ]]; then
        if IFS= read -rsn1 -t 0.1 continuation <"$PROMPT_DEVICE"; then
            MENU_KEY+="$continuation"
            if [[ "$continuation" == '[' || "$continuation" == O ]]; then
                IFS= read -rsn1 -t 0.1 continuation <"$PROMPT_DEVICE" || true
                MENU_KEY+="$continuation"
            fi
        fi
    fi
}

select_yes_no() {
    local question="$1" yes_label="$2" no_label="$3" active=0 answer
    local -a labels=("$yes_label" "$no_label")

    if [[ "$RICH_TERMINAL" != "yes" ]]; then
        printf '\n  %s\n\n' "$question"
        printf '  1) %s\n  2) %s\n\n' "$yes_label" "$no_label"
        printf '  Choose [1], or press Enter for 1: ' >"$PROMPT_DEVICE"
        IFS= read -r answer <"$PROMPT_DEVICE" || return 1
        case "$answer" in
            2) return 1 ;;
            q|Q|n|N|no|NO) return 1 ;;
            *) return 0 ;;
        esac
    fi

    printf '\n'
    local prompt_lines=7
    printf '%*s' "$prompt_lines" '' | tr ' ' '\n'
    printf '\033[%dA\0337\033[?25l' "$prompt_lines"
    CURSOR_SAVED=yes
    while true; do
        printf '\0338\033[J'
        printf '  %s%s%s%s\n\n' "$COLOR_BOLD" "$COLOR_ACCENT" "$question" "$COLOR_RESET"
        local i marker color
        for i in "${!labels[@]}"; do
            marker=' ' color="$COLOR_RESET"
            if ((i == active)); then marker='›'; color="$COLOR_ACCENT$COLOR_BOLD"; fi
            printf '  %s%s  %s%s\n' "$color" "$marker" "${labels[$i]}" "$COLOR_RESET"
        done
        printf '\n  %s%s%s\n' "$COLOR_DIM" '↑/↓ choose · Enter continue · Esc skip' "$COLOR_RESET"
        divider
        read_menu_key || return 1
        case "$MENU_KEY" in
            $'\033[A'|$'\033OA'|k) active=0 ;;
            $'\033[B'|$'\033OB'|j) active=1 ;;
            '')
                printf '\0338\033[J\033[?25h'
                CURSOR_SAVED=no
                ((active == 0)) && return 0 || return 1
                ;;
            $'\033'|q|Q|n|N)
                printf '\0338\033[J\033[?25h'
                CURSOR_SAVED=no
                return 1
                ;;
        esac
    done
}

show_system() {
    local system_name="Unknown system"
    if [[ -r /etc/os-release ]]; then
        # shellcheck disable=SC1091
        source /etc/os-release
        system_name="${PRETTY_NAME:-${ID:-Unknown system}}"
    elif command -v sw_vers >/dev/null 2>&1; then
        system_name="macOS $(sw_vers -productVersion 2>/dev/null)"
    fi
    printf '  %s%s · %s-%s%s\n' "$COLOR_DIM" "$system_name" "$PLATFORM" "$ARCH" "$COLOR_RESET"
}


select_option() {
    # select_option <title> <result-var> <label>...  (arrow keys, or a number without a rich terminal)
    local title="$1" result_var="$2" active=0 answer count
    shift 2
    local -a labels=("$@")
    count=${#labels[@]}
    if [[ "$RICH_TERMINAL" != "yes" ]]; then
        printf '\n  %s\n\n' "$title"
        local n
        for ((n = 0; n < count; n++)); do printf '  %d) %s\n' $((n + 1)) "${labels[$n]}"; done
        printf '\n  Choose [1], or press Enter for 1: ' >"$PROMPT_DEVICE"
        IFS= read -r answer <"$PROMPT_DEVICE" || return 1
        if ! [[ "$answer" =~ ^[0-9]+$ ]] || ((answer < 1 || answer > count)); then answer=1; fi
        printf -v "$result_var" '%s' "$((answer - 1))"
        return 0
    fi
    local lines=$((count + 6))
    printf '\n%*s' "$lines" '' | tr ' ' '\n'
    printf '\033[%dA\0337\033[?25l' "$lines"
    CURSOR_SAVED=yes
    while true; do
        printf '\0338\033[J'
        printf '  %s%s%s%s\n\n' "$COLOR_BOLD" "$COLOR_ACCENT" "$title" "$COLOR_RESET"
        local i marker color
        for i in "${!labels[@]}"; do
            marker=' ' color="$COLOR_RESET"
            if ((i == active)); then marker='›'; color="$COLOR_ACCENT$COLOR_BOLD"; fi
            printf '  %s%s  %s%s\n' "$color" "$marker" "${labels[$i]}" "$COLOR_RESET"
        done
        printf '\n  %s%s%s\n' "$COLOR_DIM" '↑/↓ choose · Enter continue · Esc cancel' "$COLOR_RESET"
        divider
        read_menu_key || return 1
        case "$MENU_KEY" in
            $'\033[A'|$'\033OA'|k) if ((active > 0)); then active=$((active - 1)); fi ;;
            $'\033[B'|$'\033OB'|j) if ((active < count - 1)); then active=$((active + 1)); fi ;;
            '')
                printf '\0338\033[J\033[?25h'
                CURSOR_SAVED=no
                printf -v "$result_var" '%s' "$active"
                return 0
                ;;
            $'\033'|q|Q)
                printf '\0338\033[J\033[?25h'
                CURSOR_SAVED=no
                return 1
                ;;
        esac
    done
}

detect_platform() {
    local os arch
    os="$(uname -s)"
    arch="$(uname -m)"
    case "$os" in
        Linux) PLATFORM="linux" ;;
        Darwin) PLATFORM="macos" ;;
        *) die "Unsupported operating system: $os" ;;
    esac
    case "$arch" in
        x86_64|amd64) ARCH="x64" ;;
        arm64|aarch64) ARCH="arm64" ;;
        *) die "Unsupported architecture: $arch" ;;
    esac
}

fetch() {
    # fetch <url> <output>: curl, else wget
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 3 --retry-delay 2 "$1" -o "$2"
    else
        wget -q -O "$2" "$1"
    fi
}

sha256_of() {
    # sha256_of <file>: the SHA-256 of a file, from sha256sum or shasum. Prints nothing when neither exists.
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | cut -d' ' -f1
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | cut -d' ' -f1
    fi
}

http_status() {
    # http_status <url> <output>: download a file and print the HTTP status, or 000 when there was no response.
    local code=""
    if command -v curl >/dev/null 2>&1; then
        code="$(curl -sSL --retry 3 --retry-delay 2 -o "$2" -w '%{http_code}' "$1" 2>/dev/null || true)"
    else
        code="$(wget -q -S -O "$2" "$1" 2>&1 | awk '/^ *HTTP\//{c=$2} END{print c}' || true)"
    fi
    printf '%s' "${code:-000}"
}

verify_checksum() {
    # verify_checksum <file> <asset-url>: compare the download with <asset-url>.sha-256, as bvm does.
    # A mismatch removes the file and stops the install. Only a confirmed 404 means no checksum is published and is a
    # note; a timeout or a server error stops the install too, so an unavailable checksum never disables the check.
    local file="$1" url="$2" sidecar="$TEMP_DIR/$(basename "$1").sha-256" expected actual status
    status="$(http_status "$url.sha-256" "$sidecar")"
    case "$status" in
        200) ;;
        404)
            rm -f "$sidecar"
            note "No SHA-256 checksum is published for $(basename "$url"), skipping the check"
            return 0
            ;;
        *)
            rm -f "$file" "$sidecar"
            die "Could not download the SHA-256 checksum for $(basename "$url") (HTTP $status). Nothing was installed, try again."
            ;;
    esac
    actual="$(sha256_of "$file")"
    if [[ -z "$actual" ]]; then
        note "No SHA-256 tool (sha256sum or shasum) found, skipping the check for $(basename "$url")"
        rm -f "$sidecar"
        return 0
    fi
    expected="$(cut -d' ' -f1 <"$sidecar" | tr -d '\r' | tr 'A-F' 'a-f')"
    rm -f "$sidecar"
    if [[ "$actual" != "$expected" ]]; then
        printf '  %s×%s  SHA-256 checksum verification failed for %s\n' "$COLOR_ERROR" "$COLOR_RESET" "$(basename "$url")" >&2
        printf '     Expected: %s\n     Actual:   %s\n' "$expected" "$actual" >&2
        rm -f "$file"
        exit 1
    fi
    info "SHA-256 checksum verified for $(basename "$url")"
}

install_requirement() {
    # Installs one missing tool through the machine's package manager.
    local tool="$1" sudo_cmd=""
    if [[ "$(id -u)" -ne 0 ]]; then
        command -v sudo >/dev/null 2>&1 || return 1
        sudo_cmd="sudo"
    fi
    if command -v apt-get >/dev/null 2>&1; then $sudo_cmd apt-get update -qq && $sudo_cmd apt-get install -y -qq "$tool"
    elif command -v dnf >/dev/null 2>&1; then $sudo_cmd dnf install -y -q "$tool"
    elif command -v yum >/dev/null 2>&1; then $sudo_cmd yum install -y -q "$tool"
    elif command -v pacman >/dev/null 2>&1; then $sudo_cmd pacman -S --noconfirm "$tool"
    elif command -v zypper >/dev/null 2>&1; then $sudo_cmd zypper --non-interactive install "$tool"
    elif command -v brew >/dev/null 2>&1; then brew install "$tool"
    else return 1
    fi
}

check_requirements() {
    section "Checking requirements"
    if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        if [[ "$NON_INTERACTIVE" == "yes" ]] || { [[ -n "$PROMPT_DEVICE" ]] && select_yes_no "curl or wget is required to download MatchBox. Install curl now?" "Yes, install curl" "No, I will do it"; }; then
            if install_requirement curl >"$TEMP_DIR/requirement.log" 2>&1; then
                cat "$TEMP_DIR/requirement.log" >>"$INSTALL_LOG"
                info "Installed curl"
            else
                cat "$TEMP_DIR/requirement.log" >>"$INSTALL_LOG"
                die "curl or wget is required and could not be installed here. Install one and run the installer again."
            fi
        else
            die "curl or wget is required. Install one and run the installer again."
        fi
    fi
    info "curl or wget is available"
    if [[ "$PLATFORM" == linux ]]; then
        # ldd --version prints its identity but exits 1 on musl, so its exit status is ignored.
        if command -v ldd >/dev/null 2>&1 && { ldd --version 2>&1 || true; } | grep -qi musl; then
            die "MatchBox binaries are built for glibc. This system uses musl (for example Alpine), which is not supported."
        fi
        info "glibc detected"
    fi
    info "MatchBox needs no Java and no other runtime"
}

release_url() {
    # release_url <asset>: where the MVM release publishes an asset
    local asset="$1" version="${MVM_VERSION:-latest}"
    if [[ "$version" == "latest" ]]; then
        printf 'https://github.com/%s/releases/latest/download/%s' "$REPOSITORY" "$asset"
    else
        version="${version#v}"
        [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.-]+)?(\+[A-Za-z0-9.-]+)?$ ]] || die "Invalid MVM version: $version"
        printf 'https://github.com/%s/releases/download/v%s/%s' "$REPOSITORY" "$version" "$asset"
    fi
}

latest_runtime_version() {
    local json
    json="$(mktemp "${TMPDIR:-/tmp}/matchbox-release.XXXXXX")"
    fetch "https://api.github.com/repos/$RUNTIME_REPOSITORY/releases/latest" "$json" 2>/dev/null || { rm -f "${json:?}"; return 1; }
    sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\{0,1\}\([^"]*\)".*/\1/p' "$json" | head -n 1
    rm -f "${json:?}"
}

installed_runtime_version() {
    local matchbox="$MVM_HOME/bin/matchbox"
    [[ -x "$matchbox" ]] || return 1
    MVM_HOME="$MVM_HOME" "$matchbox" --version 2>/dev/null | sed -n 's/^[Mm]atch[Bb]ox version[: ]*//p' | head -n 1
}

runtime_runs_modules() {
    # True when the installed runtime has module entry points (matchbox module:<name>), which mx-module's launchers use.
    # Without grep -q, so grep reads all of the help text and pipefail has no closed pipe to report.
    local matchbox="$MVM_HOME/bin/matchbox"
    [[ -x "$matchbox" ]] || return 0
    { MVM_HOME="$MVM_HOME" "$matchbox" --help 2>&1 || true; } | grep 'module:' >/dev/null
}

link_commands() {
    # System installs: small wrappers in /usr/local/bin that point MVM_HOME at the system folder.
    local command wrapper
    for command in mvm mx-module matchbox install-matchbox; do
        wrapper="$LINK_DIR/$command"
        {
            printf '#!/bin/sh\n'
            printf 'MVM_HOME="${MVM_HOME:-%s}"\nexport MVM_HOME\n' "$MVM_HOME"
            printf 'exec "%s/bin/%s" "$@"\n' "$MVM_HOME" "$command"
        } >"$wrapper"
        chmod 0755 "$wrapper"
    done
    # The shared completion files live in the system folder, so they are made here, while the install is privileged.
    mkdir -p "$MVM_HOME/completions"
    local shell_name
    for shell_name in bash zsh fish; do
        MVM_HOME="$MVM_HOME" "$MVM_HOME/bin/mvm" completion "$shell_name" >"$MVM_HOME/completions/mvm.$shell_name" 2>/dev/null \
            || rm -f "$MVM_HOME/completions/mvm.$shell_name"
    done
    if [[ -d "$PROFILE_DIR" && -w "$PROFILE_DIR" ]]; then
        cat >"$PROFILE_DIR/matchbox.sh" <<EOF
# MatchBox: runtime home, the commands modules install, and Bash completions
export MATCHBOX_HOME="\${MATCHBOX_HOME:-\$HOME/.matchbox}"
case ":\$PATH:" in *":\$MATCHBOX_HOME/bin:"*) ;; *) PATH="\$MATCHBOX_HOME/bin:\$PATH" ;; esac
export PATH
if [ -n "\${BASH_VERSION:-}" ]; then
    for __matchbox_completion in "$MVM_HOME/completions"/*.bash; do
        [ -r "\$__matchbox_completion" ] && . "\$__matchbox_completion"
    done
    unset __matchbox_completion
fi
EOF
    fi
}

show_plan() {
    section "Installation plan"
    printf '  Mode       %s\n' "$MODE"
    printf '  Version    MatchBox %s\n' "$TARGET_VERSION"
    printf '  Install to %s\n' "$MVM_HOME"
    if [[ "$MODE" == system ]]; then printf '  Commands   %s\n' "$LINK_DIR"; fi
    printf '  Runtime    %s\n\n' "$MATCHBOX_HOME"
    if [[ "$WITH_RUNTIME" == yes ]]; then printf '  %s+%s  MatchBox runtime, activated\n' "$COLOR_ACCENT" "$COLOR_RESET"; fi
    printf '  %s+%s  MVM version manager and mx-module module manager\n' "$COLOR_ACCENT" "$COLOR_RESET"
    if [[ "$MODE" == user ]]; then
        printf '  %s+%s  Shell integration and PATH for the detected shell\n' "$COLOR_ACCENT" "$COLOR_RESET"
    else
        printf '  %s+%s  Commands in %s for every user\n' "$COLOR_ACCENT" "$COLOR_RESET" "$LINK_DIR"
    fi
}

choose_setup() {
    [[ "$NON_INTERACTIVE" == "no" && -n "$PROMPT_DEVICE" ]] || return 0
    local choice
    if [[ "$MODE" == user ]]; then
        select_option "Where should MatchBox be installed?" choice \
            "For my user (recommended)" "System wide (needs sudo)" || die "Installation cancelled."
        if [[ "$choice" == 1 ]]; then
            note "System wide installs need root. Run: curl -fsSL $SCRIPT_URL | sudo bash -s -- --system"
            exit 1
        fi
    fi
    if [[ "$TARGET_VERSION" == latest ]]; then
        select_option "Which MatchBox version?" choice "Latest stable release (recommended)" "Latest snapshot" || die "Installation cancelled."
        if [[ "$choice" == 1 ]]; then TARGET_VERSION=snapshot; fi
    fi
    return 0
}

download_tools() {
    local tool asset
    mkdir -p "$MVM_HOME/bin"
    for tool in mvm mx-module; do
        asset="$tool-$PLATFORM-$ARCH"
        fetch_with_progress "Downloading $tool" "$(release_url "$asset")" "$TEMP_DIR/$tool"
        verify_checksum "$TEMP_DIR/$tool" "$(release_url "$asset")"
        chmod +x "$TEMP_DIR/$tool"
        mv "$TEMP_DIR/$tool" "$MVM_HOME/bin/$tool"
    done
    info "Installed MVM and mx-module to $MVM_HOME/bin"
    # Keep this installer next to them, so `install-matchbox` works later.
    if [[ -f "${BASH_SOURCE[0]:-}" && "${BASH_SOURCE[0]}" != /dev/fd/* ]]; then
        # Running the saved copy again is the same file: nothing to copy.
        if [[ ! "${BASH_SOURCE[0]}" -ef "$MVM_HOME/bin/install-matchbox" ]]; then cp "${BASH_SOURCE[0]}" "$MVM_HOME/bin/install-matchbox"; fi
    else
        fetch "$SCRIPT_URL" "$MVM_HOME/bin/install-matchbox" || note "Could not save install-matchbox next to MVM"
    fi
    if [[ -f "$MVM_HOME/bin/install-matchbox" ]]; then chmod +x "$MVM_HOME/bin/install-matchbox"; fi
}

download_completions() {
    # Completion scripts for mx-module and install-matchbox are release assets; a miss is a note, not a failure.
    local name ext asset missing=0
    mkdir -p "$MVM_HOME/completions"
    for name in mx-module install-matchbox; do
        for ext in bash zsh fish; do
            asset="completion-$name.$ext"
            if fetch "$(release_url "$asset")" "$TEMP_DIR/$asset" 2>/dev/null; then
                verify_checksum "$TEMP_DIR/$asset" "$(release_url "$asset")"
                mv "$TEMP_DIR/$asset" "$MVM_HOME/completions/$name.$ext"
            else
                missing=$((missing + 1))
            fi
        done
    done
    if ((missing > 0)); then
        note "Could not download $missing completion file(s). Run mvm update to try again."
    else
        info "Installed completions for mx-module and install-matchbox"
    fi
}

install_runtime() {
    section "Installing MatchBox $TARGET_VERSION"
    local force_flag=()
    if [[ "$FORCE" == yes ]]; then force_flag=(--force); fi
    run_task_progress "Downloading MatchBox $TARGET_VERSION" "$MVM_HOME/bin/mvm" install "$TARGET_VERSION" ${force_flag[@]+"${force_flag[@]}"}
    run_command "Activated MatchBox $TARGET_VERSION" "$MVM_HOME/bin/mvm" use "$TARGET_VERSION"
}

profile_source_hint() {
    local shell_name="${SHELL##*/}"
    case "$shell_name" in
        zsh) printf 'source ~/.zshrc' ;;
        fish) printf 'source ~/.config/fish/config.fish' ;;
        *) printf 'source ~/.bashrc' ;;
    esac
}

show_summary() {
    section "MatchBox is ready"
    local version
    version="$(installed_runtime_version || true)"
    if [[ "$WITH_RUNTIME" == yes ]]; then
        info "MatchBox ${version:-$TARGET_VERSION}, MVM and mx-module installed ($MODE) at $MVM_HOME"
    else
        info "MVM and mx-module installed ($MODE) at $MVM_HOME. Install MatchBox with: mvm install latest"
    fi
    if [[ "$WITH_RUNTIME" == yes ]] && ! runtime_runs_modules; then
        note "This MatchBox release cannot run module commands (matchbox module:<name>) yet, so the launchers mx-module installs will not work with it."
        note "Install a build that can: install-matchbox snapshot"
    fi
    if [[ "$MODE" == user ]]; then
        printf '\n  To use MatchBox in this terminal:\n'
        printf '    %s\n' "$(profile_source_hint)"
    else
        printf '\n  Every user can run mvm, mx-module and matchbox. Open a new login shell to get the module launcher\n'
        printf '  folder on PATH and the Bash completions.\n'
    fi
    printf '\n  %sQuick start:%s\n' "$COLOR_BOLD" "$COLOR_RESET"
    printf '    matchbox --version\n    mx-module install <module>\n    mvm list-remote\n'
    printf '\n  %sLearn more: %s%s\n\n' "$COLOR_DIM" "$PRODUCT_URL" "$COLOR_RESET"
}

do_check_update() {
    local latest installed
    latest="$(latest_runtime_version)" || die "Could not reach GitHub to look for MatchBox releases."
    installed="$(installed_runtime_version)" || installed=""
    printf '  Installed  %s\n  Latest     %s\n' "${installed:-none}" "$latest"
    if [[ "$installed" == "$latest" ]]; then info "MatchBox is up to date"; else note "A newer MatchBox is available: install-matchbox latest"; fi
}

do_uninstall() {
    [[ -d "$MVM_HOME" ]] || die "MatchBox is not installed at $MVM_HOME"
    if [[ "$NON_INTERACTIVE" == "no" && -n "$PROMPT_DEVICE" ]]; then
        select_yes_no "Remove MVM, mx-module and every MatchBox version in $MVM_HOME?" "Yes, uninstall" "No, keep them" || { printf '\n  Nothing was removed.\n\n'; exit 0; }
    fi
    section "Uninstalling MatchBox"
    rm -rf "${MVM_HOME:?}"
    info "Removed $MVM_HOME"
    if [[ "$MODE" == system ]]; then
        local command
        for command in mvm mx-module matchbox install-matchbox; do rm -f "${LINK_DIR:?}/${command:?}"; done
        rm -f "${PROFILE_DIR:?}/matchbox.sh"
        info "Removed the commands in $LINK_DIR"
    fi
    printf '\n  %s%s%s is kept: it holds your modules and settings.\n' "$COLOR_DIM" "$MATCHBOX_HOME" "$COLOR_RESET"
    printf '  Remove the MVM lines from your shell profile by hand if you no longer want them.\n\n'
}

show_banner
detect_platform
show_system

if [[ "$ACTION" == check ]]; then do_check_update; exit 0; fi
if [[ "$ACTION" == uninstall ]]; then
    if [[ "$MODE" == system && "$(id -u)" -ne 0 ]]; then die "Uninstalling a system install needs root: sudo install-matchbox --uninstall --system"; fi
    do_uninstall
    exit 0
fi
if [[ "$MODE" == system && "$(id -u)" -ne 0 ]]; then die "A system wide install needs root. Run: sudo install-matchbox --system"; fi

installed=""
installed="$(installed_runtime_version || true)"
if [[ -n "$installed" && "$FORCE" == no ]]; then
    if [[ "$KEEP_EXISTING" == yes ]]; then
        info "MatchBox $installed is already installed. Keeping it."
        exit 0
    fi
    if [[ "$TARGET_VERSION" == "$installed" ]]; then
        info "MatchBox $installed is already installed. Use --force to reinstall."
        exit 0
    fi
    if [[ "$NON_INTERACTIVE" == "no" && -n "$PROMPT_DEVICE" ]]; then
        select_option "MatchBox $installed is already installed" existing_choice \
            "Install MatchBox $TARGET_VERSION over it" "Keep the installed version" "Uninstall MatchBox" || die "Installation cancelled."
        case "$existing_choice" in
            1) printf '\n  Keeping MatchBox %s.\n\n' "$installed"; exit 0 ;;
            2) do_uninstall; exit 0 ;;
        esac
    fi
fi

choose_setup
show_plan
TEMP_DIR="$(mktemp -d)"
INSTALL_LOG="$(mktemp "${TMPDIR:-/tmp}/install-matchbox-log.XXXXXX")"
check_requirements
section "Installing MVM"
mkdir -p "$MVM_HOME"
MVM_HOME="$(cd "$MVM_HOME" && pwd)"
export MVM_HOME
run_command "Detected $PLATFORM-$ARCH" true
download_tools
download_completions
if [[ "$WITH_RUNTIME" == yes ]]; then install_runtime; fi
if [[ "$MODE" == user ]]; then
    export PATH="$MVM_HOME/bin:$PATH"
    run_command "Configured shell integration" "$MVM_HOME/bin/mvm" doctor --fix
else
    run_command "Linked commands in $LINK_DIR" link_commands
fi
show_summary
