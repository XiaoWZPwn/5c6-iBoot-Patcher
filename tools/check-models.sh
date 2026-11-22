#!/usr/bin/env bash
# Offline device mapping checks. No USB access or firmware writes.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
source "$ROOT/lib/untethered-common.sh"

jq -e '.ProductType=="iPhone5,3" and .HardwareModel=="N48AP" and .board_id==10' \
    <<<"$(p5_target iPhone5,3)" >/dev/null
jq -e '.ProductType=="iPhone5,4" and .HardwareModel=="N49AP" and .board_id==14' \
    <<<"$(p5_target iPhone5,4)" >/dev/null
jq -e '.ibss=="Firmware/dfu/iBSS.n49ap.RELEASE.dfu" and .ibec=="Firmware/dfu/iBEC.n49ap.RELEASE.dfu" and .devicetree=="Firmware/all_flash/all_flash.n49ap.production/DeviceTree.n49ap.img3" and .kernel=="kernelcache.release.n49"' \
    <<<"$(p5_components N49AP)" >/dev/null
if p5_target iPhone5,5 >/dev/null 2>&1; then
    p5_fail 'Unsupported product type unexpectedly mapped'
    exit 1
fi
p5_log 'Device mapping checks passed: N48 and N49 board/product paths'
