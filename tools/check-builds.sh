#!/usr/bin/env bash
# Firmware identity mapping checks only; no firmware files or device access.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
source "$ROOT/lib/recoverybase.sh"
while IFS=$'\t' read -r version build; do
    p5_ios7_build_supported "$version" "$build" || { p5_fail "Supported build rejected: $version/$build"; exit 1; }
done <<'BUILDS'
7.0.1	11A470a
7.0.2	11A501
7.0.3	11B511
7.0.4	11B554a
7.0.5	11B601
7.0.6	11B651
7.1	11D167
7.1.1	11D201
7.1.2	11D257
BUILDS
if p5_ios7_build_supported 7.0.0 11A465 || p5_ios7_build_supported 7.1.2 11D201; then
    p5_fail 'Mismatched version/build pair accepted'
    exit 1
fi
fixture=$(mktemp -d "${TMPDIR:-/tmp}/p5-build-check.XXXXXX")
trap 'rm -rf -- "$fixture"' EXIT
P5_TEST_ECID=123456
files='{}'
for index in 1 2 3 4 5 6; do
    name="file$index"
    printf '%s\n' "$index" > "$fixture/$name"
    files=$(printf '%s' "$files"|jq --arg name "$name" --arg sha "$(p5_sha "$fixture/$name")" '.[$name]=$sha')
done
jq -n --arg model iPhone5,3 --argjson ecid "$P5_TEST_ECID" --argjson files "$files" '{schema:1,model:$model,ecid:$ecid,base_version:"7.1.2",base_build:"11D257",files:$files}' > "$fixture/assets.json"
p5_pmgr_iboot_check() { return 0; }
p5_asset_verify "$fixture" iPhone5,3 "$P5_TEST_ECID" 11D257
if p5_asset_verify "$fixture" iPhone5,3 "$P5_TEST_ECID" 11D167 >/dev/null 2>&1; then
    p5_fail 'Mismatched asset build accepted'
    exit 1
fi
jq '.base_version="7.0.1"' "$fixture/assets.json" > "$fixture/assets.json.tmp"
mv "$fixture/assets.json.tmp" "$fixture/assets.json"
if p5_asset_verify "$fixture" iPhone5,3 "$P5_TEST_ECID" 11D257 7.1 >/dev/null 2>&1; then
    p5_fail 'Mismatched expected asset version accepted'
    exit 1
fi
jq -n '{iBoot:{iv:"00000000000000000000000000000000",key:"11111111111111111111111111111111"}}' > "$fixture/keys.json"
mkdir -p "$fixture/local-ipsw/Firmware/all_flash"
printf 'local IPSW IMG3 input\n' > "$fixture/local-ipsw/Firmware/all_flash/iBoot.img3"
p5_native() {
    [ "$1" = img3-data ] && [ "$2" = "$fixture/local-ipsw/Firmware/all_flash/iBoot.img3" ] || { p5_fail 'iBoot decryption did not use the selected IPSW component'; return 2; }
    [ "$4" = 00000000000000000000000000000000 ] && [ "$5" = 11111111111111111111111111111111 ] || return 2
    cp "$2" "$3"
}
p5_decrypt_local_iboot "$fixture/local-ipsw/Firmware/all_flash/iBoot.img3" "$fixture/local-decrypted-iBoot" "$(<"$fixture/keys.json")"
cmp "$fixture/local-ipsw/Firmware/all_flash/iBoot.img3" "$fixture/local-decrypted-iBoot"
if p5_decrypt_local_iboot "$fixture/local-ipsw/Firmware/all_flash/iBoot.img3" "$fixture/no-key-output" '{"iBoot":{}}' >/dev/null 2>&1; then
    p5_fail 'Malformed firmware keys accepted'
    exit 1
fi
p5_log 'iOS 7 firmware build mapping checks passed'
