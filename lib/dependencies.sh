#!/usr/bin/env bash
# macOS host dependencies only; never accesses a connected device.
p5_brew_intel() {
    /usr/bin/arch -x86_64 /usr/local/bin/brew "$@"
}
p5_dependency_missing() {
    local formula=$1 file=$2
    [ -s "/usr/local/opt/$formula/$file" ] || return 0
    return 1
}
p5_dependencies_ensure() (
    set -euo pipefail
    [ "$(uname -s)" = Darwin ] || { p5_fail 'Dependency setup requires macOS'; return 2; }
    local silicon=0 spec formula relative installer output command
    local missing=()
    [ "$(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null || :)" != 1 ] || silicon=1
    if [ "$silicon" = 1 ] && ! /usr/bin/arch -x86_64 /usr/bin/true 2>/dev/null; then
        p5_log 'Install Rosetta 2 for the bundled Intel tools (Apple license acceptance required)'
        /usr/sbin/softwareupdate --install-rosetta --agree-to-license || return $?
    fi
    # These are Intel binaries with /usr/local/opt install names. ARM Homebrew
    # libraries under /opt/homebrew cannot satisfy their dependencies.
    for spec in jq:bin/jq libzip:lib/libzip.5.dylib curl:lib/libcurl.4.dylib openssl@3:lib/libssl.3.dylib openssl@3:lib/libcrypto.3.dylib libxml2:lib/libxml2.16.dylib zlib:lib/libz.1.dylib libarchive:lib/libarchive.13.dylib; do
        formula=${spec%%:*}; relative=${spec#*:}
        if p5_dependency_missing "$formula" "$relative"; then
            case " ${missing[*]:-} " in *" $formula "*) ;; *) missing+=("$formula") ;; esac
        fi
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        if [ ! -x /usr/local/bin/brew ]; then
            p5_log 'Install Intel Homebrew from its official installer; administrator access may be requested'
            installer=$(mktemp "${TMPDIR:-/tmp}/p5-homebrew.XXXXXX") || return $?
            trap 'rm -f -- "$installer"' EXIT
            /usr/bin/curl --fail --location --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 120 \
                https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh -o "$installer" || return $?
            /usr/bin/arch -x86_64 /bin/bash "$installer" || return $?
        fi
        for formula in "${missing[@]}"; do
            if p5_brew_intel list --versions "$formula" >/dev/null 2>&1; then
                p5_log "Repair missing dependency files: $formula"
                p5_brew_intel reinstall "$formula" || return $?
            else
                p5_log "Install missing dependency: $formula"
                p5_brew_intel install "$formula" || return $?
            fi
        done
    fi
    for spec in jq:bin/jq libzip:lib/libzip.5.dylib curl:lib/libcurl.4.dylib openssl@3:lib/libssl.3.dylib openssl@3:lib/libcrypto.3.dylib libxml2:lib/libxml2.16.dylib zlib:lib/libz.1.dylib libarchive:lib/libarchive.13.dylib; do
        formula=${spec%%:*}; relative=${spec#*:}
        if p5_dependency_missing "$formula" "$relative"; then
            p5_fail "Required dependency file is still missing after setup: /usr/local/opt/$formula/$relative"
            return 2
        fi
    done
    for command in jq openssl curl zip unzip bsdtar ssh scp gzip xxd; do
        command -v "$command" >/dev/null 2>&1 || { p5_fail "Required command is unavailable after setup: $command"; return 2; }
    done
    # Exercise the real loader without USB access, including symbol binding.
    output=$(DYLD_BIND_AT_LAUNCH=1 p5_native hex-range "$P5_ROOT/README.md" 0 1 2>&1) || {
        p5_fail "Native helper cannot load after dependency setup: $output"; return 2;
    }
    output=$(p5_run "$P5_TOOLS" idevicerestore-nor --version 2>&1) || {
        p5_fail "NOR host cannot load after dependency setup: $output"; return 2;
    }
    p5_log 'Host dependency checks passed'
)
