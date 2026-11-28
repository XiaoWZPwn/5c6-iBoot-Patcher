#!/usr/bin/env bash
# Optional, verified SSH RAM cache. No USB access in these functions.
source "$(dirname -- "${BASH_SOURCE[0]}")/sshrd-legacy.sh"
p5_sshrd_verify() {
    local dir=$1 model=${2:-iPhone5,3} build=${3:-11A470a} name sha profile
    [ "$build" = 11A470a ] || { p5_fail "SSH ramdisk requires 11A470a, got $build"; return 2; }
    case "$model" in iPhone5,3|iPhone5,4) ;; *) p5_fail "Unsupported SSH ramdisk model: $model"; return 2 ;; esac
    profile="$dir/profile.json"
    [ -f "$profile" ] && [ ! -L "$profile" ] || { p5_fail "Missing per-device SSH ramdisk profile: $profile"; return 2; }
    jq -e --arg model "$model" --arg build "$build" '.model==$model and .build==$build and (.files|type)=="object" and ((.files|keys|sort)==(["DeviceTree.dec","Kernelcache.dec","Ramdisk.dmg","iBEC","iBSS"]|sort))' "$profile" >/dev/null || { p5_fail 'SSH ramdisk profile target/build or component list differs'; return 2; }
    while IFS=$'\t' read -r name sha; do
        [ -f "$dir/$name" ] && [ ! -L "$dir/$name" ] && [ "$(p5_sha "$dir/$name")" = "$sha" ] || { p5_fail "SSH ramdisk component differs: $name"; return 2; }
    done < <(jq -r 'if has("files") then .files else . end|to_entries[]|[.key,.value]|@tsv' "$profile")
    p5_native tree-json "$dir/DeviceTree.dec" | jq -e --arg model "$(printf '%s\0' "$model"|od -An -v -tx1|tr -d '[:space:]')" '.properties|map({key:.name,value:.value})|from_entries|.model==$model' >/dev/null || { p5_fail 'SSH ramdisk DeviceTree identity differs'; return 2; }
}
p5_sshrd_ensure() (
    local kit=$1 model=${2:-iPhone5,3} build=${3:-11A470a} dest source=${P5_SSHRD_DIR:-} url=${P5_SSHRD_URL:-} stage name legacy board
    [ "$build" = 11A470a ] || { p5_fail "SSH ramdisk requires 11A470a, got $build"; return 2; }
    dest="$kit/saved/$model/ramdisk_$build/saved"
    if [ -z "$source$url" ] && [ -d "$dest" ] && p5_sshrd_verify "$dest" "$model" "$build"; then return 0; fi
    legacy="$HOME/Desktop/Legacy-iOS-Kit/saved/$model/ramdisk_$build"
    if [ -z "$source$url" ] && [ -d "$legacy" ]; then source=$legacy; fi
    if [ -z "$source$url" ] && [ -t 0 ]; then
        local choice
        choice=$(bash "$P5_ROOT/lib/menu.sh" 'SSH ramdisk dependency' 'Import prepared component folder' 'Download verified archive from HTTPS URL' 'Back') || return $?
        case "$choice" in
            0) printf 'Component folder (iBSS/iBEC/Ramdisk.dmg/DeviceTree.dec/Kernelcache.dec): ' >&2; IFS= read -r source || return 2 ;;
            1) printf 'HTTPS archive URL: ' >&2; IFS= read -r url || return 2 ;;
            *) return 2 ;;
        esac
    fi
    if [ -z "$source$url" ]; then
        p5_fail "SSH ramdisk missing or changed. Put the five verified components in $dest, use --ramdisk-dir PATH, or configure --ramdisk-url HTTPS_URL. See README.md."
        return 2
    fi
    if [ -n "$source" ]; then
        source=$(p5_abs "$source") || return $?
        if [ -f "$source/saved/profile.json" ]; then source="$source/saved"; fi
    fi
    mkdir -p "${dest%/*}"
    stage=$(mktemp -d "${dest%/*}/.download.XXXXXX") || return $?
    trap 'rm -rf -- "$stage"' EXIT
    if [ -n "$source" ]; then
        board=$(p5_target "$model" | jq -r '.HardwareModel|ascii_downcase') || return $?
        if [ ! -f "$source/iBSS" ] && [ -f "$source/iBSS.$board.RELEASE.dfu" ]; then
            p5_sshrd_legacy_prepare "$source" "$stage" "$model" "$build" || return $?
            source=$stage
        fi
        p5_sshrd_verify "$source" "$model" "$build" || { p5_fail 'Imported SSH ramdisk failed target/build identity validation'; return 2; }
        if [ "$source" != "$stage" ]; then
            for name in iBSS iBEC Ramdisk.dmg DeviceTree.dec Kernelcache.dec; do cp "$source/$name" "$stage/$name" || return $?; done
        fi
    else
        case "$url" in https://*) ;; *) p5_fail 'SSH ramdisk URL must use HTTPS'; return 2 ;; esac
        p5_log 'Download optional SSH ramdisk archive'
        curl --fail --location --proto '=https' --proto-redir '=https' --connect-timeout 15 --max-time 300 --max-filesize 134217728 --retry 2 --output "$stage/archive.tar" "$url" || return $?
        # Extract only named regular files to stdout; never unpack archive paths,
        # permissions, links or extra entries into the project.
        for name in iBSS iBEC Ramdisk.dmg DeviceTree.dec Kernelcache.dec; do
            (ulimit -f 131072; bsdtar -xOf "$stage/archive.tar" "$name") > "$stage/$name" || return $?
        done
        (ulimit -f 16; bsdtar -xOf "$stage/archive.tar" profile.json) > "$stage/profile.json" || { p5_fail 'SSH ramdisk archive must include profile.json'; return 2; }
    fi
    if [ -n "$source" ] && [ "$source" != "$stage" ]; then
        cp "$source/profile.json" "$stage/profile.json" 2>/dev/null || { p5_fail 'SSH ramdisk profile is required'; return 2; }
    fi
    p5_sshrd_verify "$stage" "$model" "$build" || { p5_fail 'SSH ramdisk SHA-256 validation failed; cache not installed'; return 2; }
    # Keep an existing incomplete cache for inspection; only replace known files.
    mkdir -p "$dest"
    for name in iBSS iBEC Ramdisk.dmg DeviceTree.dec Kernelcache.dec; do mv "$stage/$name" "$dest/$name" || return $?; done
    if [ -f "$stage/profile.json" ]; then mv "$stage/profile.json" "$dest/profile.json" || return $?; fi
    p5_sshrd_verify "$dest" "$model" "$build"
)
