#!/usr/bin/env bash
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
export PATH="/usr/local/bin:/opt/homebrew/bin:$PATH"
source "$ROOT/lib/untethered-common.sh"
source "$ROOT/lib/dependencies.sh"
p5_dependencies_ensure
