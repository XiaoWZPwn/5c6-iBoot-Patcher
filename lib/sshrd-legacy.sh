#!/usr/bin/env bash
# Prepare N48/N49 11A470a raw caches using the Legacy iOS Kit SSH payloads.
p5_sshrd_legacy_prepare() (
    set -euo pipefail
    local source=$1 out=$2 model=$3 build=$4 legacy keys name file iv key status
    case "$model/$build" in
        iPhone5,3/11A470a) keys="$P5_ROOT/resources/sshrd-keys/sshrd-11A470a-keys.json" ;;
        iPhone5,4/11A470a) keys="$P5_ROOT/resources/sshrd-keys/sshrd-n49-11A470a-keys.json" ;;
        *) p5_fail 'Raw Legacy cache preparation supports only N48/N49 11A470a'; return 2 ;;
    esac
    legacy=${source%/saved/*}
    jq -e --arg model "$model" --arg build "$build" '.model==$model and .build==$build' "$keys" >/dev/null || { p5_fail 'Raw SSH ramdisk key profile target/build differs'; return 2; }
    for file in sbplist.tar ssh.tar.gz; do
        [ -s "$legacy/resources/sshrd/$file" ] || { p5_fail "Missing Legacy iOS Kit SSH payload: $legacy/resources/sshrd/$file"; return 2; }
    done
    p5_require_tools "$P5_TOOLS" xpwntool hfsplus iBoot32Patcher || return $?
    p5_tool_env "$P5_TOOLS" || return $?
    p5_log "Prepare $model / $build SSH ramdisk from $source"
    for name in iBSS iBEC DeviceTree Kernelcache RestoreRamdisk; do
        file=$(jq -er --arg name "$name" '.components[$name].filename' "$keys") || return $?
        iv=$(jq -er --arg name "$name" '.components[$name].iv' "$keys") || return $?
        key=$(jq -er --arg name "$name" '.components[$name].key' "$keys") || return $?
        [ -s "$source/$file" ] && [ ! -L "$source/$file" ] || { p5_fail "Missing regular raw component: $source/$file"; return 2; }
        "$P5_TOOLS/xpwntool" "$source/$file" "$out/$name.dec" -iv "$iv" -k "$key" -decrypt >&2 || return $?
    done
    "$P5_TOOLS/xpwntool" "$out/RestoreRamdisk.dec" "$out/Ramdisk.raw" >&2 || return $?
    "$P5_TOOLS/hfsplus" "$out/Ramdisk.raw" grow 32000000 >&2 || return $?
    "$P5_TOOLS/hfsplus" "$out/Ramdisk.raw" untar "$legacy/resources/sshrd/sbplist.tar" >&2 || return $?
    gzip -dc "$legacy/resources/sshrd/ssh.tar.gz" > "$out/ssh.tar" || return $?
    "$P5_TOOLS/hfsplus" "$out/Ramdisk.raw" untar "$out/ssh.tar" >&2 || return $?
    "$P5_TOOLS/hfsplus" "$out/Ramdisk.raw" mv sbin/reboot sbin/reboot_bak >&2 || return $?
    "$P5_TOOLS/hfsplus" "$out/Ramdisk.raw" mv sbin/halt sbin/halt_bak >&2 || return $?
    "$P5_TOOLS/hfsplus" "$out/Ramdisk.raw" add "$P5_ROOT/patches/untethered/umount_helper" usr/bin/umount_helper >&2 || return $?
    "$P5_TOOLS/hfsplus" "$out/Ramdisk.raw" chmod 755 usr/bin/umount_helper >&2 || return $?
    "$P5_TOOLS/xpwntool" "$out/Ramdisk.raw" "$out/Ramdisk.dmg" -t "$out/RestoreRamdisk.dec" >&2 || return $?
    for name in iBSS iBEC; do
        "$P5_TOOLS/xpwntool" "$out/$name.dec" "$out/$name.raw" >&2 || return $?
        status=0
        "$P5_TOOLS/iBoot32Patcher" "$out/$name.raw" "$out/$name.patched" --rsa --debug -b 'rd=md0 -v amfi=0xff amfi_get_out_of_my_way=1 cs_enforcement_disable=1 pio-error=0' > "$out/$name-patch.log" 2>&1 || status=$?
        [ "$status" -le 1 ] && grep -q 'main: Quitting' "$out/$name-patch.log" &&
            grep -q 'patch_rsa_check: Patching BL verify_shsh' "$out/$name-patch.log" &&
            [ -s "$out/$name.patched" ] || { p5_fail "$name patch failed; see $out/$name-patch.log"; return 2; }
        if [ "$name" = iBSS ]; then
            # iPwnder's ROM request handler expects encrypted DATA and a
            # production KBAG; the decrypted template has removed those tags.
            file=$(jq -er '.components.iBSS.filename' "$keys") || return $?
            iv=$(jq -er '.components.iBSS.iv' "$keys") || return $?
            key=$(jq -er '.components.iBSS.key' "$keys") || return $?
            "$P5_TOOLS/xpwntool" "$out/$name.patched" "$out/$name" -t "$source/$file" -iv "$iv" -k "$key" >&2 || return $?
        else
            "$P5_TOOLS/xpwntool" "$out/$name.patched" "$out/$name" -t "$out/$name.dec" >&2 || return $?
        fi
    done
    bash "$P5_ROOT/tools/profile-sshrd.sh" "$model" "$build" "$out" > "$out/profile.json"
)
