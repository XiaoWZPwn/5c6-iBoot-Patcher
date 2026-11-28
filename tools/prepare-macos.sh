#!/usr/bin/env bash
# Restore launch permissions and remove the download quarantine attribute.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)

[ "$(uname -s)" = Darwin ] || { printf '[FAIL] This setup helper requires macOS.\n' >&2; exit 2; }
command -v xattr >/dev/null 2>&1 || { printf '[FAIL] macOS xattr utility is unavailable.\n' >&2; exit 2; }

executables=(
    "$ROOT/Start.command"
    "$ROOT/tools/untethered.sh"
    "$ROOT/tools/seal.sh"
    "$ROOT/tools/prepare-macos.sh"
    "$ROOT/tools/setup-dependencies.sh"
    "$ROOT"/bin/macos/*
    "$ROOT"/bin/macos/x86_64/*
    "$ROOT"/resources/kit/bin/macos/*
    "$ROOT"/resources/kit/bin/macos/x86_64/*
)
for file in "${executables[@]}"; do
    [ -f "$file" ] || continue
    chmod +x "$file"
done

xattr -dr com.apple.quarantine "$ROOT"
if xattr -lr "$ROOT" | grep -Fq 'com.apple.quarantine'; then
    printf '[FAIL] Some quarantine attributes remain under %s.\n' "$ROOT" >&2
    exit 2
fi

printf '[OK] Startup and bundled tools are executable; quarantine attributes cleared.\n'
bash "$ROOT/tools/setup-dependencies.sh"
