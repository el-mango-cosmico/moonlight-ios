#!/usr/bin/env bash
# Download the newest green Moonlight Duo build and install it on an iPhone Duo from Arch.
#
# Impactor / plumesign options used here come from the projects' own sources:
#   https://github.com/claration/Impactor/blob/main/apps/plumesign/src/commands/sign.rs
#     (sign --package, --apple-id, --register-and-install, --udid)
#   https://github.com/claration/Impactor/blob/main/apps/plumesign/src/commands/account.rs
#     (account list, account login -u; the password and 2FA code are prompted for)
#   https://github.com/flathub/dev.khcrysalis.PlumeImpactor/blob/master/dev.khcrysalis.PlumeImpactor.json
#     (the Flatpak ships plumesign next to the app and has no home directory access)
# Impactor's README documents the app, not the CLI, so `--help` is checked before use.
#
# This script never reads, stores, logs or passes on an Apple ID, password or 2FA code.

set -euo pipefail

readonly REPO="el-mango-cosmico/moonlight-ios"
readonly BRANCH="duo-layout"
readonly WORKFLOW="build-ipa.yml"
readonly ARTIFACT="Moonlight-unsigned-ipa"
readonly IPA_NAME="Moonlight-unsigned.ipa"
readonly APP_ID="dev.khcrysalis.PlumeImpactor"
readonly FLATHUB_URL="https://dl.flathub.org/repo/flathub.flatpakrepo"
readonly PACKAGES=(usbmuxd libimobiledevice github-cli flatpak)
readonly BUILD_DIR="${HOME}/moonlight-build"
readonly LOG_FILE="${BUILD_DIR}/sideload.log"
readonly DEVICE_WAIT="${DUO_DEVICE_WAIT:-120}"

# Exit codes
readonly E_FAIL=1 E_USAGE=2 E_PREFLIGHT=3 E_DEPS=4 E_GITHUB=5 E_BUILD=6 E_DEVICE=7 E_INSTALL=8

CHECK_ONLY=0
SKIP_DEPS=0
LOCAL_IPA=""
IPA=""
UDID=""

usage() {
    cat <<'EOF'
Usage: scripts/duo-sideload.sh [options]

Installs the newest green Moonlight Duo build on an iPhone connected by USB.

  --check        run steps 1-5 only: no installs, no sideload, nothing on the phone changes
  --skip-deps    don't check or install dependencies
  --ipa <file>   install this .ipa instead of downloading one
  -h, --help     show this help

Environment: DUO_DEVICE_WAIT  seconds to wait for the phone (default 120)

Exit codes: 0 ok, 1 other failure, 2 bad usage, 3 preflight, 4 dependencies,
            5 GitHub sign-in, 6 build download or checksum, 7 no device found, 8 install
Log: ~/moonlight-build/sideload.log
EOF
}

say() {
    printf '%s\n' "$*" | tee -a "$LOG_FILE"
}

step() {
    say ""
    say "==> $*"
}

die() {
    local code=$1
    shift
    say "error: $*" >&2
    exit "$code"
}

confirm() {
    local answer=""
    read -r -p "$1 [y/N] " answer || true
    [[ $answer == [yY] ]]
}

parse_args() {
    while (($#)); do
        case $1 in
            --check) CHECK_ONLY=1 ;;
            --skip-deps) SKIP_DEPS=1 ;;
            --ipa)
                [[ $# -ge 2 ]] || { usage >&2; exit "$E_USAGE"; }
                LOCAL_IPA=$2
                shift
                ;;
            -h | --help)
                usage
                exit 0
                ;;
            *)
                usage >&2
                exit "$E_USAGE"
                ;;
        esac
        shift
    done
}

preflight() {
    step "1/7 Preflight"
    [[ -f /etc/arch-release ]] || die "$E_PREFLIGHT" "this script is for Arch Linux"
    [[ $EUID -ne 0 ]] || die "$E_PREFLIGHT" "run as your normal user, not root (sudo is asked for when needed)"
    command -v curl >/dev/null || die "$E_PREFLIGHT" "curl is missing"
    curl -fsS --max-time 15 -o /dev/null https://github.com || die "$E_PREFLIGHT" "no internet (cannot reach github.com)"
    say "ok"
}

has_impactor() {
    command -v flatpak >/dev/null && flatpak info "$APP_ID" >/dev/null 2>&1
}

dependencies() {
    step "2/7 Dependencies"
    if ((SKIP_DEPS)); then
        say "skipped (--skip-deps)"
        return
    fi

    local package missing=()
    for package in "${PACKAGES[@]}"; do
        pacman -Qq "$package" >/dev/null 2>&1 || missing+=("$package")
    done
    local need_impactor=0
    has_impactor || need_impactor=1

    if ((${#missing[@]} == 0 && need_impactor == 0)); then
        say "all installed"
    else
        ((${#missing[@]})) && say "missing (pacman): ${missing[*]}"
        ((need_impactor)) && say "missing (Flathub): Impactor ($APP_ID)"
        ((CHECK_ONLY)) && die "$E_DEPS" "dependencies missing; --check installs nothing"
        confirm "Install them now?" || die "$E_DEPS" "not installed"

        if ((${#missing[@]})); then
            sudo pacman -S --needed "${missing[@]}" || die "$E_DEPS" "pacman failed"
        fi
        if ((need_impactor)); then
            flatpak remote-add --user --if-not-exists flathub "$FLATHUB_URL" || die "$E_DEPS" "could not add Flathub"
            flatpak install --user flathub "$APP_ID" || die "$E_DEPS" "could not install Impactor"
        fi
    fi

    if ((!CHECK_ONLY)) && ! systemctl is-active --quiet usbmuxd; then
        say "starting usbmuxd"
        # Arch's usbmuxd unit may not be enableable (udev starts it), so fall back to start
        sudo systemctl enable --now usbmuxd || sudo systemctl start usbmuxd ||
            say "warning: could not start usbmuxd; it usually starts when the phone is plugged in"
    fi
}

github_signin() {
    step "3/7 GitHub sign-in"
    command -v gh >/dev/null || die "$E_GITHUB" "gh is not installed (pacman package github-cli)"
    if ! gh auth status >/dev/null 2>&1; then
        ((CHECK_ONLY)) && die "$E_GITHUB" "not signed in to GitHub; run: gh auth login"
        # Interactive, straight to the terminal: nothing from it is logged
        gh auth login || die "$E_GITHUB" "GitHub sign-in failed"
    fi
    say "ok"
}

verify_checksum() {
    local dir=$1
    (cd "$dir" && sha256sum -c "${IPA_NAME}.sha256" >/dev/null 2>&1)
}

fetch_build() {
    step "4/7 Build"
    if [[ -n $LOCAL_IPA ]]; then
        [[ -f $LOCAL_IPA ]] || die "$E_BUILD" "no such file: $LOCAL_IPA"
        # Impactor's sandbox is only given the build folder, so work from a copy there
        IPA="${BUILD_DIR}/local.ipa"
        if [[ ! $LOCAL_IPA -ef $IPA ]]; then
            cp -- "$LOCAL_IPA" "$IPA"
        fi
        say "using local file (no checksum to verify)"
        return
    fi

    local run
    run=$(gh run list -R "$REPO" -w "$WORKFLOW" -b "$BRANCH" -s success -L 1 \
        --json databaseId -q '.[0].databaseId') || die "$E_BUILD" "could not list builds"
    [[ -n $run ]] || die "$E_BUILD" "no successful build on $BRANCH yet"

    local dir="${BUILD_DIR}/run-${run}"
    if [[ -f "${dir}/${IPA_NAME}" ]] && verify_checksum "$dir"; then
        say "build $run already downloaded, checksum ok"
    else
        rm -rf -- "$dir"
        gh run download "$run" -R "$REPO" -n "$ARTIFACT" -D "$dir" || die "$E_BUILD" "download failed"
        if ! verify_checksum "$dir"; then
            rm -rf -- "$dir"
            die "$E_BUILD" "SHA-256 check failed; the download was deleted, do not install it"
        fi
        say "downloaded build $run, checksum ok"
    fi
    IPA="${dir}/${IPA_NAME}"
}

wait_for_device() {
    step "5/7 Device"
    command -v idevice_id >/dev/null || die "$E_DEVICE" "idevice_id is not installed (pacman package libimobiledevice)"
    say "Plug the Duo in by USB, unlock it and tap Trust (waiting up to ${DEVICE_WAIT}s)"

    local deadline=$((SECONDS + DEVICE_WAIT)) version=""
    while true; do
        UDID=$(idevice_id -l 2>/dev/null | head -n 1 || true)
        if [[ -n $UDID ]]; then
            # Fails until the phone is unlocked and trusts this computer
            version=$(ideviceinfo -u "$UDID" -k ProductVersion 2>/dev/null || true)
            [[ -n $version ]] && break
        fi
        if ((SECONDS >= deadline)); then
            if [[ -n $UDID ]]; then
                die "$E_DEVICE" "the phone is connected but not trusted; unlock it and tap Trust"
            fi
            die "$E_DEVICE" "no device found"
        fi
        sleep 2
    done
    say "found a device on iOS $version"

    if [[ $(printf '%s\n' 27.1 "$version" | sort -V | head -n 1) != "27.1" ]]; then
        say "warning: the Duo layout needs iOS 27.1 or later"
    fi

    local devmode=""
    if command -v idevicedevmodectl >/dev/null; then
        devmode=$(idevicedevmodectl -u "$UDID" list 2>/dev/null || true)
    fi
    if [[ $devmode != *[Ee]nabled* ]]; then
        say "warning: could not confirm Developer Mode is on (Settings > Privacy & Security > Developer Mode)"
    fi
}

impactor_run() {
    flatpak run --filesystem="${BUILD_DIR}:ro" "$@"
}

plumesign() {
    impactor_run --env=RUST_LOG=info --command=plumesign "$APP_ID" "$@"
}

# The CLI can sign and install without any credential from us only when an account is
# already saved. `account login` needs the email as an argument, so we never run it.
cli_ready() {
    plumesign sign --help 2>/dev/null | grep -- --register-and-install >/dev/null || return 1
    # The list holds account emails: match it, never keep or log it
    plumesign account list 2>&1 | grep -F '(selected)' >/dev/null
}

print_finish() {
    step "7/7 Finish"
    say "First time only, on the Duo: Settings > General > VPN & Device Management,"
    say "tap your Apple ID and choose Trust."
    say "A free Apple ID install stops opening after 7 days: $(date -d '+7 days' '+%A %-d %B %Y') if installed today."
}

install_app() {
    step "6/7 Install"
    has_impactor || die "$E_INSTALL" "Impactor is not installed (flatpak install flathub $APP_ID)"

    if cli_ready; then
        say "installing with plumesign, using the account Impactor already has saved"
        # Not logged: anything the tool prints or asks stays on the terminal
        if plumesign sign --package "$IPA" --apple-id --register-and-install --udid "$UDID"; then
            say "installed"
            print_finish
            return
        fi
        say "plumesign failed (the saved sign-in may have expired); opening the app instead"
    else
        say "no saved account for the command line, so use the app this once."
        say "Optional, for next time, run yourself:"
        say "  flatpak run --command=plumesign $APP_ID account login -u <your sideload Apple ID>"
        say "  (it shows the password as you type it)"
    fi

    say ""
    say "Impactor is opening. Sign in with your sideload Apple ID, pick this file and click Install:"
    say "  $IPA"
    print_finish
    say ""
    say "Close Impactor when you are done."
    impactor_run "$APP_ID" || die "$E_INSTALL" "could not start Impactor"
}

main() {
    parse_args "$@"
    mkdir -p "$BUILD_DIR"
    say "--- duo-sideload $(date '+%F %T')"

    preflight
    dependencies
    github_signin
    fetch_build
    wait_for_device

    if ((CHECK_ONLY)); then
        step "Check complete"
        say "Ready to install $IPA. Nothing was installed and the phone was not changed."
        return
    fi
    install_app
}

trap 'printf "\ninterrupted\n" >&2; exit '"$E_FAIL" INT TERM

main "$@"
