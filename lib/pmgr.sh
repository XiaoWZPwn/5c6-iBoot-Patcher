#!/usr/bin/env bash
# The 7.1.2 N48 PMGR writer stores u64 firmware-m-perf-states cells;
# the iOS 6 DeviceTree/PMGR consumer expects dense u32 period cells instead.
# Locate its complete instruction sequence in the locally decrypted image;
# do not rely on a file offset that changes with iBoot build/layout.
p5_pmgr_iboot_pattern() {
    printf '%s\n' 4ff04a4043f69a31002313f0fef9009941f83500009800ebc5000135a542c0f80480e9d3
}
p5_pmgr_find_unique() {
    local input=$1 pattern=$2 hexfile matches first position count status=0
    hexfile=$(mktemp "${TMPDIR:-/tmp}/p5-pmgr-signature.XXXXXX") || return $?
    xxd -p "$input" | tr -d '\n' > "$hexfile" || { rm -f "$hexfile"; return 2; }
    matches=$(grep -aboF "$pattern" "$hexfile") || status=$?
    rm -f "$hexfile"
    [ "$status" = 0 ] || return 1
    count=$(printf '%s\n' "$matches" | wc -l | tr -d '[:space:]')
    [ "$count" = 1 ] || { p5_fail 'PMGR writer signature is ambiguous'; return 2; }
    first=${matches%%:*}
    [ "$((first%2))" = 0 ] || { p5_fail 'PMGR signature starts at a non-byte boundary'; return 2; }
    position=$((first/2))
    printf '%s\n' "$position"
}
p5_pmgr_iboot_check() {
    local original patched offset
    original=$(p5_pmgr_iboot_pattern)
    patched="${original:0:32}41f82500${original:40:20}00bf00bf${original:68}"
    offset=$(p5_pmgr_find_unique "$1" "$patched") || {
        p5_fail 'Prepared iBoot lacks the iOS 6 PMGR u32 handoff fix; rebuild base/NOR and reinstall the Boot partition iBEC'; return 2;
    }
}
p5_pmgr_iboot_patch() {
    local input=$1 output=$2 signature offset
    signature=$(p5_pmgr_iboot_pattern)
    offset=$(p5_pmgr_find_unique "$input" "$signature") || {
        p5_fail 'No unique, verified PMGR writer signature in the locally generated iBoot'; return 2;
    }
    [ "$input" = "$output" ] || cp "$input" "$output" || return $?
    printf '%s' 41f82500 | xxd -r -p | dd of="$output" bs=1 seek=$((offset+0x10)) conv=notrunc 2>/dev/null || return $?
    printf '%s' 00bf00bf | xxd -r -p | dd of="$output" bs=1 seek=$((offset+0x1e)) conv=notrunc 2>/dev/null || return $?
    p5_pmgr_iboot_check "$output"
}
