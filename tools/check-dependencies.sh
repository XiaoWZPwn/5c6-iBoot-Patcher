#!/usr/bin/env bash
# Exercise dependency install/repair decisions without installing software or USB.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
source "$ROOT/lib/untethered-common.sh"
source "$ROOT/lib/dependencies.sh"
[ "$(uname -s)" = Darwin ] && [ -x /usr/local/bin/brew ] || {
    p5_fail 'This dependency decision check requires an existing Intel Homebrew'; exit 2;
}
test_root=$(mktemp -d "${TMPDIR:-/tmp}/p5-dependency-check.XXXXXX")
trap 'rm -rf -- "$test_root"' EXIT
p5_dependency_missing() {
    case "$1" in
        jq) [ ! -f "$test_root/jq-installed" ] ;;
        openssl@3) [ ! -f "$test_root/openssl-repaired" ] ;;
        *) return 1 ;;
    esac
}
p5_brew_intel() {
    printf '%s\n' "$*" >> "$test_root/brew.log"
    case "$*" in
        'list --versions jq') return 1 ;;
        'list --versions openssl@3') return 0 ;;
        'install jq') touch "$test_root/jq-installed" ;;
        'reinstall openssl@3') touch "$test_root/openssl-repaired" ;;
        *) return 42 ;;
    esac
}
p5_native() { [ "$1" = hex-range ] && printf '23\n'; }
p5_run() { [ "$2" = idevicerestore-nor ] && [ "$3" = --version ]; }
p5_dependencies_ensure
[ "$(< "$test_root/brew.log")" = $'list --versions jq\ninstall jq\nlist --versions openssl@3\nreinstall openssl@3' ]
# A healthy host does not invoke Homebrew.
p5_dependency_missing() { return 1; }
p5_brew_intel() { return 42; }
p5_dependencies_ensure
# Loader failures must stop preparation, even with all packages present.
p5_native() { printf 'fixture loader failure\n' >&2; return 1; }
if p5_dependencies_ensure >/dev/null 2>&1; then
    p5_fail 'Native loader failure was ignored'; exit 2
fi
# Package installation failures must also propagate.
p5_dependency_missing() { [ "$1" = jq ]; }
if p5_dependencies_ensure >/dev/null 2>&1; then
    p5_fail 'Homebrew failure was ignored'; exit 2
fi
p5_log 'Dependency checks passed: install, repair, deduplication, healthy host and failure propagation'
