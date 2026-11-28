#!/usr/bin/env bash
# Verify optional dependency handling without USB or network access.
set -euo pipefail
ROOT=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
source "$ROOT/lib/untethered-common.sh"
source "$ROOT/lib/sshrd.sh"
[ "$#" -ge 1 ] && [ "$#" -le 2 ] || { printf 'Usage: bash tools/check-sshrd.sh N48_COMPONENT_FOLDER [N49_COMPONENT_FOLDER]\n' >&2; exit 2; }
source_dir=$(p5_abs "$1")
p5_sshrd_verify "$source_dir"
generated_profile=$(bash "$ROOT/tools/profile-sshrd.sh" iPhone5,3 11A470a "$source_dir")
jq -e --slurpfile expected "$source_dir/profile.json" '.files==$expected[0].files' <<<"$generated_profile" >/dev/null
test_root=$(mktemp -d "${TMPDIR:-/tmp}/p5-sshrd-check.XXXXXX")
trap 'rm -rf -- "$test_root"' EXIT
if (unset P5_SSHRD_URL; P5_SSHRD_DIR="$test_root/absent-source" p5_sshrd_ensure "$test_root/missing" < /dev/null) >/dev/null 2>&1; then exit 2; fi
P5_SSHRD_DIR=$source_dir p5_sshrd_ensure "$test_root/import"
cache="$test_root/import/saved/iPhone5,3/ramdisk_11A470a/saved"
p5_sshrd_verify "$cache"
# Accept the parent-folder form used by Legacy Kit caches.
mkdir -p "$test_root/prepared"
cp -R "$source_dir" "$test_root/prepared/saved"
P5_SSHRD_DIR="$test_root/prepared" p5_sshrd_ensure "$test_root/parent-import"
p5_sshrd_verify "$test_root/parent-import/saved/iPhone5,3/ramdisk_11A470a/saved"
printf 'bad' > "$cache/iBSS"
if p5_sshrd_verify "$cache"; then exit 2; fi
P5_SSHRD_DIR=$source_dir p5_sshrd_ensure "$test_root/import"
p5_sshrd_verify "$cache"
if P5_SSHRD_DIR="$test_root/absent-source" p5_sshrd_ensure "$test_root/import" >/dev/null 2>&1; then exit 2; fi
p5_sshrd_verify "$cache"
bsdtar -czf "$test_root/ramdisk.tar.gz" -C "$source_dir" iBSS iBEC Ramdisk.dmg DeviceTree.dec Kernelcache.dec profile.json
# Stub the transport only: exercise real extraction, checksums and cache install.
TEST_ARCHIVE=$test_root/ramdisk.tar.gz
curl() {
    local output=
    while [ "$#" -gt 0 ]; do
        if [ "$1" = --output ]; then output=$2; shift 2; else shift; fi
    done
    cp "$TEST_ARCHIVE" "$output"
}
unset P5_SSHRD_DIR
P5_SSHRD_URL=https://example.invalid/ramdisk.tar.gz p5_sshrd_ensure "$test_root/download"
p5_sshrd_verify "$test_root/download/saved/iPhone5,3/ramdisk_11A470a/saved"
if P5_SSHRD_URL=http://example.invalid/ramdisk.tar.gz p5_sshrd_ensure "$test_root/insecure" >/dev/null 2>&1; then exit 2; fi

# Verify the real bundled N49 stack before substituting fixture tree data below.
if [ "$#" = 2 ]; then
    real_n49=$(p5_abs "$2")
    p5_sshrd_verify "$real_n49" iPhone5,4 11A470a
    generated_n49=$(bash "$ROOT/tools/profile-sshrd.sh" iPhone5,4 11A470a "$real_n49")
    jq -e --slurpfile expected "$real_n49/profile.json" '.files==$expected[0].files' <<<"$generated_n49" >/dev/null
    P5_SSHRD_DIR=$real_n49 p5_sshrd_ensure "$test_root/real-n49" iPhone5,4 11A470a
    p5_sshrd_verify "$test_root/real-n49/saved/iPhone5,4/ramdisk_11A470a/saved" iPhone5,4 11A470a
    if p5_sshrd_verify "$real_n49" iPhone5,3 11A470a >/dev/null 2>&1; then exit 2; fi
    if p5_sshrd_verify "$source_dir" iPhone5,4 11A470a >/dev/null 2>&1; then exit 2; fi
    p5_log 'Real N49 cache checks passed: profile, DeviceTree identity, import and cross-model rejection'
fi

# Exercise the N49 path using fixture bytes and a profile with exact hashes.
# The native tree parser is stubbed only to represent the target DeviceTree.
n49_source="$test_root/n49-source"
mkdir -p "$n49_source"
for name in iBSS iBEC Ramdisk.dmg DeviceTree.dec Kernelcache.dec; do cp "$source_dir/$name" "$n49_source/$name"; done
for name in iBSS iBEC DeviceTree.dec; do printf 'N49 fixture\n' >> "$n49_source/$name"; done
printf 'Darwin Kernel Version 13.4.0: fixture\n' > "$n49_source/Kernelcache.dec"
files='{}'
for name in iBSS iBEC Ramdisk.dmg DeviceTree.dec Kernelcache.dec; do
    files=$(printf '%s' "$files"|jq --arg name "$name" --arg sha "$(p5_sha "$n49_source/$name")" '.[$name]=$sha')
done
jq -n --argjson files "$files" '{model:"iPhone5,4",build:"11A470a",files:$files}' > "$n49_source/profile.json"
if p5_sshrd_verify "$n49_source" iPhone5,4 11A470a >/dev/null 2>&1; then exit 2; fi
p5_native() {
    [ "$1" = tree-json ] || return 2
    printf '%s\n' '{"properties":[{"name":"model","value":"6950686f6e65352c3400"}]}'
}
P5_SSHRD_DIR=$n49_source p5_sshrd_ensure "$test_root/import-n49" iPhone5,4 11A470a
n49_cache="$test_root/import-n49/saved/iPhone5,4/ramdisk_11A470a/saved"
p5_sshrd_verify "$n49_cache" iPhone5,4 11A470a
bsdtar -czf "$test_root/n49-ramdisk.tar.gz" -C "$n49_source" iBSS iBEC Ramdisk.dmg DeviceTree.dec Kernelcache.dec profile.json
TEST_ARCHIVE=$test_root/n49-ramdisk.tar.gz
P5_SSHRD_URL=https://example.invalid/n49-ramdisk.tar.gz p5_sshrd_ensure "$test_root/download-n49" iPhone5,4 11A470a
p5_sshrd_verify "$test_root/download-n49/saved/iPhone5,4/ramdisk_11A470a/saved" iPhone5,4 11A470a
# Every signed NOR base must select the same 11A470a SSH stack, including iBSS.
(
    source "$ROOT/lib/exploit.sh"
    RUN=$test_root KIT=fixture ECID=1
    p5_native() { return 1; }
    p5_recovery_fields() { printf '{}'; }
    p5_check_dfu() { return 0; }
    p5_kit_ramboot() { [ -z "$6" ] && printf '%s\n' "$7"; }
    ex_connect() { return 0; }
    for MODEL in iPhone5,3 iPhone5,4; do
        BOARD=$(p5_target "$MODEL" | jq -r .HardwareModel)
        for P5_EXPECTED_BASE_BUILD in 11A470a 11A501 11B511 11B554a 11B601 11B651 11D167 11D201 11D257; do
            unset SSHRD_BUILD
            ex_ramboot
            [ "$(< "$RUN/ramboot.json")" = 11A470a ]
            SSHRD_BUILD=11A470a
            ex_ramboot
            [ "$(< "$RUN/ramboot.json")" = 11A470a ]
        done
    done
)
if p5_sshrd_verify "$source_dir" iPhone5,3 11D257 >/dev/null 2>&1; then exit 2; fi
if p5_sshrd_ensure "$test_root/wrong-build" iPhone5,3 11D257 >/dev/null 2>&1; then exit 2; fi
if bash "$ROOT/tools/profile-sshrd.sh" iPhone5,3 11D257 "$source_dir" >/dev/null 2>&1; then exit 2; fi
p5_log 'SSH RAM checks passed: all nine NOR bases use 11A470a; N48/N49 identity, imports, archive extraction and HTTPS requirement'
