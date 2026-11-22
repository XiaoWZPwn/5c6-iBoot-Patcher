#!/usr/bin/env bash
set -euo pipefail
source "$(dirname -- "${BASH_SOURCE[0]}")/untethered-http.sh"
p5_args "$@"; p5_required model version build components
MODEL=$(p5_get model); VERSION=$(p5_get version); BUILD=$(p5_get build); COMPONENTS=$(p5_get components)
case "$MODEL" in iPhone5,1|iPhone5,2|iPhone5,3|iPhone5,4) ;; *) exit 2 ;; esac
case "$BUILD" in
    10B329|10B350) CODENAME=BrightonMaps ;;
    11A470a|11A501) CODENAME=Innsbruck ;;
    11B511|11B554a|11B601|11B651) CODENAME=InnsbruckTaos ;;
    11D167|11D201|11D257) CODENAME=Sochi ;;
    *) p5_fail "No pinned iOS 7 firmware-key profile for build $BUILD"; exit 2 ;;
esac
p5_temp
PAGE="Keys:${CODENAME}_${BUILD}_(${MODEL})"
legacy_keys=no
URL="https://theapplewiki.com/wiki/${PAGE}?action=raw"
FINAL_URL=$(p5_http_fetch keys 'Fetch firmware keys from AppleWiki' "$URL" "$P5_TMP/keys.raw" 0 --location --max-filesize 262144 --user-agent 'Project5C6/1.0 firmware keys client') || {
    p5_log 'AppleWiki key endpoint unavailable; trying The iPhone Wiki mirror'
    URL="https://www.theiphonewiki.com/w/index.php?title=${PAGE// /_}&action=raw"
    FINAL_URL=$(p5_http_fetch keys 'Fetch firmware keys from The iPhone Wiki' "$URL" "$P5_TMP/keys.raw" 0 --location --max-filesize 262144 --user-agent 'Project5C6/1.0 firmware keys client') || {
        p5_log 'The iPhone Wiki mirror unavailable; trying the pinned Legacy iOS Kit key archive'
        URL="https://api.github.com/repos/LukeZGD/Legacy-iOS-Kit-Keys/contents/$MODEL/$BUILD/index.html?ref=033cbc09511de587e1ea4255e26662be543cbb51"
        FINAL_URL=$(p5_http_fetch keys 'Fetch pinned Legacy iOS Kit firmware keys' "$URL" "$P5_TMP/legacy-key-response.json" 0 --location --max-filesize 262144 --user-agent 'Project5C6/1.0 firmware keys client' --header 'Accept: application/vnd.github+json') || {
            p5_fail 'All firmware-key sources are unavailable. Retry later or supply a verified local --keys JSON for the exact model/build.'
            exit 2
        }
        case "$FINAL_URL" in https://api.github.com/*) ;; *) p5_fail 'Legacy iOS Kit key API redirected outside api.github.com'; exit 2 ;; esac
        jq -e --arg model "$MODEL" --arg build "$BUILD" '.path==($model+"/"+$build+"/index.html") and .encoding=="base64" and (.content|type)=="string" and (.size|type)=="number" and .size<=262144' "$P5_TMP/legacy-key-response.json" >/dev/null || { p5_fail 'Pinned Legacy iOS Kit key archive identity/format differs'; exit 2; }
        jq -er '.content|gsub("\\s";"")|@base64d' "$P5_TMP/legacy-key-response.json" > "$P5_TMP/legacy-keys.json" || { p5_fail 'Legacy iOS Kit key archive has invalid base64'; exit 2; }
        jq -e --arg model "$MODEL" --arg build "$BUILD" '.identifier==$model and .buildid==$build and (.keys|type)=="array"' "$P5_TMP/legacy-keys.json" >/dev/null || { p5_fail 'Legacy iOS Kit keys do not match the requested model/build'; exit 2; }
        jq --arg model "$MODEL" --arg version "$VERSION" '. as $keyfile | ([.keys[]|select(.image=="iBoot")|{key:"iBootIV",value:.iv},{key:"iBootKey",value:.key}]|from_entries)+{Device:$model,Version:$version,Build:$keyfile.buildid}' "$P5_TMP/legacy-keys.json" > "$P5_TMP/fields.json"
        legacy_keys=yes
    }
}
if [ "$legacy_keys" != yes ]; then
    case "$FINAL_URL" in https://theapplewiki.com/*|https://www.theapplewiki.com/*|https://theiphonewiki.com/*|https://www.theiphonewiki.com/*) ;; *) p5_fail 'Firmware-key source redirected outside the allowlist'; exit 2 ;; esac
    [ "$(p5_size "$P5_TMP/keys.raw")" -le 262144 ] || exit 2
    awk 'match($0,/^[ \t]*\|[ \t]*[A-Za-z0-9]+[ \t]*=/){s=$0;sub(/^[ \t]*\|[ \t]*/,"",s);key=s;sub(/[ \t]*=.*/,"",key);sub(/^[^=]*=[ \t]*/,"",s);sub(/[ \t\r]+$/,"",s);if(seen[key]++)exit 2;print key "\t" s}' "$P5_TMP/keys.raw" | jq -Rn '[inputs|split("\t")|{key:.[0],value:.[1]}]|from_entries' > "$P5_TMP/fields.json"
fi
jq -e --arg model "$MODEL" --arg version "$VERSION" --arg build "$BUILD" '.Device==$model and .Version==$version and .Build==$build' "$P5_TMP/fields.json" >/dev/null || { p5_fail 'AppleWiki identity differs'; exit 2; }
jq --arg components "$COMPONENTS" --arg rootfs "$(p5_get rootfs no)" '
 def material($name;$sizes): .[$name]//""|if test("^[0-9a-fA-F]+$") and (length as $n|$sizes|index($n)) then ascii_downcase else error("Invalid firmware decryption material") end;
 . as $f|reduce ($components|split(",")[]) as $component ({};($component|if .=="KernelCache" then "Kernelcache" elif .=="RestoreRamDisk" then "RestoreRamdisk" else . end) as $name|.[$component]={iv:($f|material($name+"IV";[32])),key:($f|material($name+"Key";[32,64]))})
 |if $rootfs=="yes" then .rootfs=($f|material("RootFSKey";[72])) else . end' "$P5_TMP/fields.json"
