#!/usr/bin/env bash
# Emit a local hash profile for a prepared, device-specific SSH ramdisk folder.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
source "$ROOT/lib/untethered-common.sh"

[ "$#" = 3 ] || { printf 'Usage: bash tools/profile-sshrd.sh MODEL BUILD COMPONENT_FOLDER\n' >&2; exit 2; }
model=$1 build=$2 dir=$(p5_abs "$3")
case "$model" in iPhone5,3|iPhone5,4) ;; *) p5_fail "Unsupported model: $model"; exit 2 ;; esac
[ "$build" = 11A470a ] || { p5_fail "SSH ramdisk requires 11A470a, got $build"; exit 2; }
[ -d "$dir" ] && [ ! -L "$dir" ] || { p5_fail 'Component folder must be a real directory'; exit 2; }

for name in iBSS iBEC Ramdisk.dmg DeviceTree.dec Kernelcache.dec; do
    [ -f "$dir/$name" ] && [ ! -L "$dir/$name" ] && [ -s "$dir/$name" ] || { p5_fail "Missing regular component: $name"; exit 2; }
done
model_hex=$(printf '%s\0' "$model"|od -An -v -tx1|tr -d '[:space:]')
p5_native tree-json "$dir/DeviceTree.dec" | jq -e --arg model "$model_hex" '.properties|map({key:.name,value:.value})|from_entries|.model==$model' >/dev/null || { p5_fail 'DeviceTree model does not match the requested product'; exit 2; }

files='{}'
for name in iBSS iBEC Ramdisk.dmg DeviceTree.dec Kernelcache.dec; do
    files=$(printf '%s' "$files"|jq --arg name "$name" --arg sha "$(p5_sha "$dir/$name")" '.[$name]=$sha')
done
jq -n --arg model "$model" --arg build "$build" --argjson files "$files" '{model:$model,build:$build,files:$files}'
