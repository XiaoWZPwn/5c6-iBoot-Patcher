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

### macOS dependencies

The launcher checks dependencies before entering the menu or starting an operation. It automatically installs missing Homebrew packages: `jq`, `libzip`, `curl`, `openssl@3`, `libxml2`, `zlib` and `libarchive`. If an installed package is missing a required file, setup attempts to reinstall it. Bash and standard macOS tools, including OpenSSL, zip/unzip, bsdtar, SSH/SCP, gzip and xxd, must also be available.

The bundled native tools require Intel libraries under `/usr/local`. If Intel Homebrew is missing, setup runs the official Homebrew installer. On Apple Silicon, it also installs Rosetta 2 when needed and uses Intel dependencies separately from ARM Homebrew. Installation requires Internet access and may request administrator credentials or confirmation. Setup checks that the native helper and NOR host can load; a failure stops the operation before device access.

To check or install dependencies manually, run:

```bash
bash tools/setup-dependencies.sh
```

For browser-downloaded copies, run `bash tools/prepare-macos.sh` first. It restores executable permissions, clears download quarantine attributes and runs dependency setup. **Full automatic bootstrapping on Apple Silicon remains unverified.** The tested automatic checkm8 path uses Intel macOS; other hosts may require a matching preloaded pwned iBSS.

### Firmware and device compatibility

Preparation recognizes these signed NOR bases for iPhone5,3/N48 and iPhone5,4/N49:

| iOS | Build | iOS | Build | iOS | Build |
| --- | --- | --- | --- | --- | --- |
| 7.0.1 | 11A470a | 7.0.4 | 11B554a | 7.1 | 11D167 |
| 7.0.2 | 11A501 | 7.0.5 | 11B601 | 7.1.1 | 11D201 |
| 7.0.3 | 11B511 | 7.0.6 | 11B651 | 7.1.2 | 11D257 |

**Build recognition does not guarantee full compatibility.** Preparation decrypts iBoot from the selected IPSW, applies iBoot32Patcher and requires exactly one match for the verified PMGR instruction signature. A missing or ambiguous match stops package creation. The bundled `resources/profiles/iBoot.n48.11D257.raw` is an offline regression fixture; preparation uses the selected IPSW.

The external system workspace must match the target model and the installed iOS 6.1.4/10B350 boot components. This tool does not apply system kernel panic or rotation fixes; install the appropriate fixed system version beforehand. A component checksum mismatch stops the operation.

Firmware-key retrieval tries AppleWiki, The iPhone Wiki and then the pinned Legacy iOS Kit key archive. If these sources are unavailable, supply a local `--keys` JSON or select it in the interactive preparation flow:

```json
{"iBoot":{"iv":"<32 hex chars>","key":"<32 or 64 hex chars>"}}
```

The keys must match the selected ProductType and build.

### PMGR fix and existing workspaces

The N48/11D257 iBoot installed as the Boot partition's `iBEC` includes the dense 32-bit `firmware-m-perf-states` fix required by iOS 6. The original 64-bit stride inserted zero periods and wrote beyond the property. The patch preserves frequency calculations and voltage tables and locates the writer by its complete instruction signature.

Prepared bases without this fix are rejected. Rebuild into a fresh `--work` directory, then complete the NOR/install workflow to replace the Boot partition's `iBEC`. Updating tethered iBSS/iBEC alone does not replace this separate untethered iBoot. Keep the previous workspace for recovery and verify CPU frequency under load after a cold boot.

### SSH ramdisk: 11A470a for both models

Install, inspect and finish always use **11A470a SSH components for the target model**, independently of the selected signed NOR base. Both N48 and N49 caches are bundled at:

```text
resources/kit/saved/<model>/ramdisk_11A470a/saved/
```

Each cache contains `iBSS`, `iBEC`, `Ramdisk.dmg`, `DeviceTree.dec`, `Kernelcache.dec` and `profile.json`. The iBSS preserves encrypted DATA and a production KBAG for the iPwnder handoff; the ramdisk includes executable `/usr/bin/umount_helper`. The importer checks component hashes and the DeviceTree model. N48 components are never automatically selected for N49.

If a bundled cache is missing, the importer checks `~/Desktop/Legacy-iOS-Kit/saved/<model>/ramdisk_11A470a`. It can import prepared components with a profile or rebuild raw Kit components using the model-specific keys in `resources/sshrd-keys/` and the Kit's SSH payloads. Explicit imports are validated even when a cache already exists. Import, profile generation and boot accept only 11A470a; `--build` controls the SSH stack.

The bundled N49 cache was prepared without a device using Legacy iOS Kit v26.11.86 (`7b7b6c2`), Apple's iPhone5,4 7.0.1 firmware and the pinned Kit key archive. To reproduce it on macOS:

```bash
bash ~/Desktop/Legacy-iOS-Kit/restore.sh \
  --no-device --device=iPhone5,4 --sshrd --build-id=11A470a \
  --bootargs='rd=md0 -v amfi=0xff amfi_get_out_of_my_way=1 cs_enforcement_disable=1 pio-error=0'

# Run from this project's root to apply the iBSS and umount_helper fixes.
bash tools/untethered.sh ramdisk --model iPhone5,4 \
  --ramdisk-dir ~/Desktop/Legacy-iOS-Kit/saved/iPhone5,4/ramdisk_11A470a
```

These preparation commands require no connected device, ECID or SHSH. For externally prepared components, generate a profile with `bash tools/profile-sshrd.sh iPhone5,4 11A470a COMPONENT_FOLDER > COMPONENT_FOLDER/profile.json`. HTTPS archives must include the five components and `profile.json`. A local hash profile records integrity; it does not authenticate firmware provenance or establish that the build label matches the files.

### Device writes and verification status

| Operation | Device changes |
| --- | --- |
| Write boot NOR | Writes boot NOR; disables system image transfer, baseband updates and partition recreation. |
| Install | Adjusts the end of Data, reformats the dedicated exploit/Boot partitions and writes payloads and NVRAM. |
| Inspect | Boots the SSH ramdisk and mounts partitions to check the installed state. |
| Finish | Installs payloads, verifies the installation, sets boot variables and reboots. |

Use Inspect to check an existing installation. The inspection path mounts iOS 6 HFS volumes with `mount_hfs -j -o rdonly` to avoid the ramdisk's unavailable journal re-key check; a failed preflight inspection stops installation before GPT or payload writes.

**Hardware verified:** iPhone5,3 with a 7.1.2/11D257 signed NOR base and the N48/11A470a SSH stack completed installation, readback verification and reboot in the Internal-Fix workspace on 2026-11-22. The user confirmed unplugged cold boot into iOS 6.1.4. **N49 and other signed NOR bases have only offline checks in this project; N49 boot, SSH access, installation and cold boot remain untested on hardware.**

Run the following from the project root to verify resources and the main offline checks:

```bash
bash tools/untethered.sh verify
bash tools/check.sh
bash tools/check-dependencies.sh
bash tools/check-sshrd.sh \
  resources/kit/saved/iPhone5,3/ramdisk_11A470a/saved \
  resources/kit/saved/iPhone5,4/ramdisk_11A470a/saved
```

The dependency decision test requires existing Intel Homebrew and simulates package installation. Offline checks do not establish device boot or cold-boot compatibility. Bundled tool licenses are in `bin/macos/licenses`; upstream projects include Legacy iOS Kit, idevicerestore and iPwnder32.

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
- commit 7 Update iOS 7 boot fixes and 11A470a SSH ramdisk
- commit 8 Add dependency setup and N49 SSH ramdisk support
- commit 9 Modify the readme