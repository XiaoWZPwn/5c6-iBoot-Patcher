# 5c6 iBoot Patcher

An automated script for users of the “5c6” project that uses iOS 7 SHSH blobs to prepare and write iBoot to an iPhone 5c for untethered boot.
(The physical-device path has only been tested on iPhone5,3 with iOS 7.1.2 SHSH blobs.)

## Running

A standalone Untethered Patcher tool. After extracting a browser-downloaded copy on macOS, run `bash tools/prepare-macos.sh` once to restore executable permissions and clear the downloaded app quarantine attribute. Then double-click Start.command or run `bash tools/untethered.sh menu`.

Includes only the Untethered menu: prepare Exploit iBoot/NOR, write boot NOR, install payloads, inspect the installation, and set NVRAM/reboot.
System firmware generation, system flashing, and baseband updating scripts are not included. The original project remains unchanged.

Current interactive menu:

```text
5c6 iBoot Patcher
Use ↑/↓ and Enter (or 1–4); Esc cancels.
  1. Prepare Exploit iBoot / NOR
  2. Write boot NOR
  3. Install, Verify & Reboot
  4. Back
```

## Usage

1. Successfully flash iOS 6.1.4 using another system tool beforehand.
2. The preparation menu automatically reads the ECID and opens dialogs to select an external generated system directory (containing session/restore.json, the four boot components, and their integrity receipts), a native supported iOS 7.x IPSW, and SHSH matching the target device. result.json is not used for validation or device matching, even if present; SHSH is still validated against the actual ECID.
3. Only the four boot components (iBSS/iBEC/kernel/DeviceTree) and integrity receipts are imported into this tool's runtime/Untethered/<decimal ECID>/installed-system directory. RootFS, the system Restore.ipsw, and the bundle are not copied. Subsequent operations no longer depend on the external system directory.
4. Enter physical DFU mode and write boot NOR. After it succeeds, enter DFU again, install the payloads, then set the boot variables and reboot.

## Dependencies and Limitations

The normal N48/11D257 iBoot used as the Boot partition's `iBEC` writes
`firmware-m-perf-states` using dense 32-bit cells for the iOS 6 PMGR consumer.
The original 64-bit stride inserted zero periods and wrote beyond the iOS 6
property. The fix preserves the firmware frequency calculations and voltage
tables. Existing prepared bases are rejected until rebuilt; a matching
tethered iBSS/iBEC alone does not update this separate untethered iBoot. Prepare
into a fresh CLI `--work` directory, then install its Boot partition `iBEC` via
the normal NOR/install workflow. Keep the old workspace for recovery. Verify
CPU frequency after a cold boot under load; run `bash tools/check-pmgr.sh` for
the offline PMGR check. Preparation decrypts iBoot from the selected IPSW;
`resources/profiles/iBoot.n48.11D257.raw` is only an offline regression fixture.
The PMGR writer is located by its complete instruction signature rather than a
fixed file offset. A missing or ambiguous match stops preparation.

Firmware-key retrieval tries AppleWiki first, then The iPhone Wiki. In the
interactive prepare flow, enter a local key JSON path if both sites are
unavailable. Its shape is `{"iBoot":{"iv":"<32 hex chars>","key":"<32 or 64 hex chars>"}}`;
the values must match the selected ProductType and build.

All supported iOS 7.x signed NOR bases use the same **11A470a SSH ramdisk stack**, including its matching iBSS, for install, inspect and finish. The bundled N48 cache is in `resources/kit/saved/iPhone5,3/ramdisk_11A470a/saved`. Its iBSS retains encrypted DATA and a production KBAG for the iPwnder handoff; the ramdisk includes the executable `/usr/bin/umount_helper`. This exact stack completed payload installation, readback verification and reboot on iPhone5,3 with a 7.1.2/11D257 signed NOR base on 2026-11-22; the user also confirmed unplugged cold boot into iOS 6.1.4. The older 11D257 cache is retained but is no longer selected by the SSH ramdisk workflow.

If the project cache is missing, the importer checks `~/Desktop/Legacy-iOS-Kit/saved/<model>/ramdisk_11A470a`. It accepts a prepared `saved/` directory with `profile.json`, or prepares the N48 raw cache using the public keys pinned in `resources/sshrd-11A470a-keys.json` and the Kit's SSH payloads. To import explicitly, run `bash tools/untethered.sh ramdisk --ramdisk-dir PATH`. Explicit imports are validated even if a project cache already exists. SSH ramdisk import, profile generation and boot accept only 11A470a; `--build` selects the SSH stack, not the signed NOR base.

There is no bundled N49 SSH ramdisk binary set. Supply five prepared N49/11A470a components with a matching per-device profile: `bash tools/profile-sshrd.sh iPhone5,4 11A470a COMPONENT_FOLDER > COMPONENT_FOLDER/profile.json`, then `bash tools/untethered.sh ramdisk --model iPhone5,4 --ramdisk-dir COMPONENT_FOLDER`. HTTPS archives must contain the five prepared files and `profile.json`. The importer validates the DeviceTree product identifier. Local SHA-256 profiles do not authenticate firmware provenance or prove that a selected build label matches the files; use independently obtained N49/11A470a components. N48 files are never automatically selected for N49.

Preparation recognizes the nine public iPhone 5c iOS 7 builds from 7.0.1/11A470a through 7.1.2/11D257 on either iPhone5,3/N48 or iPhone5,4/N49. It extracts and decrypts iBoot from the selected IPSW at run time, runs iBoot32Patcher on that local image, then discovers and patches the PMGR writer only when its complete known instruction sequence occurs exactly once. This removes reliance on static patch offsets, but does not invent a profile for other PMGR instruction sequences: a build whose writer differs or is ambiguous is rejected before package creation and still needs an independently verified pattern. The external generated system workspace must match the same device and contain iOS 6.1.4/10B350 boot components. SSH ramdisk selection is independent of the signed NOR base and always uses 11A470a for the target model. Automatic checkm8 is implemented only for Intel macOS; other hosts require a matching preloaded pwned iBSS. Full support for automatic bootstrapping on Apple Silicon is not claimed.

Requires macOS, Bash, jq, openssl, zip, curl, bsdtar, and the Homebrew dynamic libraries linked by the binaries. System dependencies are not installed automatically. Licenses are retained in bin/macos/licenses; upstream projects include Legacy iOS Kit, idevicerestore, and iPwnder32.

Write boot NOR disables system image transfer, baseband updates, and partition recreation. Install adjusts the end of the Data partition, reformats the dedicated exploit/Boot partitions, and writes payloads/NVRAM. Inspect checks the installation but also boots the ramdisk and mounts partitions. Do not use Install as a substitute for inspection.

The `finish` inspection path mounts existing iOS 6 HFS volumes with
`mount_hfs -j -o rdonly` to skip the SSH ramdisk's unavailable journal re-key
check. A failed inspection stops before GPT or payload writes.

This tool does not apply system kernel panic or rotation fixes; use the system tool to install the appropriate fixed version first. A kernel checksum mismatch stops the operation. Select the workspace corresponding to the version actually installed on the device.

`bash tools/untethered.sh verify` validates the distributed resources; `bash tools/check.sh`, `bash tools/check-builds.sh`, `bash tools/check-models.sh`, `bash tools/check-package-models.sh`, and `bash tools/check-sshrd.sh PATH` run offline checks.
The migrated N48/11A470a SSH stack passed physical-device installation and user-confirmed unplugged cold boot with the N48/11D257 signed base in the Internal-Fix workspace. Other signed NOR builds and N49 have not been verified on hardware in this session; build mapping checks alone do not establish full firmware compatibility.

## Credits

- **LukeZGD**: many tools from [Legacy-iOS-Kit](https://github.com/LukeZGD/Legacy-iOS-Kit)
- **MC-XiaoXiao**: Various patches from [5c6](https://github.com/MC-XiaoXiao/5c6)
- **Peterdobby**: Provide reference for "iBoot patches"

## History

- commit 1 Initial commit
- commit 2 Upload files
- commit 3 Submit the GPL-3.0 license
- commit 4 Modify the readme
- commit 5 Fixed the issues existing in iPwnder32
- commit 6 Fix the PMGR frequency-state handoff and SSH ramdisk HFS mounting
