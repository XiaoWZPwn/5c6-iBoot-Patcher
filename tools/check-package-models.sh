#!/usr/bin/env bash
# Build a stubbed N49 NOR package to verify device-specific filenames/plist data.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
source "$ROOT/lib/exploit.sh"
fixture=$(mktemp -d "${TMPDIR:-/tmp}/p5-package-models.XXXXXX")
trap 'rm -rf -- "$fixture"' EXIT
WORK="$fixture/work"
SYSTEM="$fixture/system"
MODEL=iPhone5,4
ex_set_target
mkdir -p "$SYSTEM/session" "$WORK/base/nor"
for key in kernel devicetree ibss ibec; do
    printf '%s fixture\n' "$key" > "$SYSTEM/session/$key"
done
jq -n \
    --arg kernel "$(p5_sha "$SYSTEM/session/kernel")" \
    --arg tree "$(p5_sha "$SYSTEM/session/devicetree")" \
    --arg ibss "$(p5_sha "$SYSTEM/session/ibss")" \
    --arg ibec "$(p5_sha "$SYSTEM/session/ibec")" \
    '{target:"N49AP",source_version:{ProductVersion:"6.1.4",ProductBuildVersion:"10B350"},components:{kernel:"kernel",devicetree:"devicetree",ibss:"ibss",ibec:"ibec"},integrity_receipts:{kernel:$kernel,devicetree:$tree,ibss:$ibss,ibec:$ibec}}' \
    > "$SYSTEM/session/restore.json"
printf 'LLB fixture\n' > "$WORK/base/nor/LLB.img3"
printf '{"BaseVersion":"7.1.2","BaseBuild":"11D257"}\n' > "$WORK/base/meta.json"

p5_native() {
    case "$1" in
        img3-data) cp "$2" "$3" ;;
        img3-wrap) cp "$3" "$4" ;;
        *) p5_fail "Unexpected native operation in package fixture: $1"; return 2 ;;
    esac
}
p5_write_plist() { local output=$1; cat > "$output"; }
p5_hfs_run() {
    local operation=$4 source=$5 destination=$6
    case "$operation" in
        add) : ;;
        extract) cp "$WORK/nor/options.plist" "$destination" ;;
        *) p5_fail "Unexpected HFS operation in package fixture: $operation"; return 2 ;;
    esac
}

ex_package
out="$WORK/nor"
jq -e '.ProductType=="iPhone5,4" and .SupportedProductTypes==["iPhone5,4"] and .DeviceMap[0].BDID==14 and .DeviceMap[0].BoardConfig=="n49ap" and .KernelCachesByTarget.n49.Release=="kernelcache.release.n49" and .Project5CNOROnly==true' \
    "$out/Restore.plist" >/dev/null
unzip -Z1 "$out/NOR.ipsw" | jq -Rse 'split("\n") as $files | ["Firmware/dfu/iBSS.n49ap.RELEASE.dfu","Firmware/dfu/iBEC.n49ap.RELEASE.dfu","Firmware/all_flash/all_flash.n49ap.production/DeviceTree.n49ap.img3","kernelcache.release.n49"] as $needed | all($needed[]; . as $name | $files|index($name)!=null)' >/dev/null
p5_log 'NOR package checks passed: N49 identity, board ID and component paths'
