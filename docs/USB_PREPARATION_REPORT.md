# USB_PREPARATION_REPORT

Status: **Layout prepared and Windows install media staged + verified (2026-11-30).** Boot-infrastructure builds pending.

## Device

| Field | Value |
|---|---|
| Device | Samsung "Type-C" USB flash drive, VID 0x090C / PID 0x1000, USB 3 (5 Gb/s) |
| Capacity | 64.2 GB (the brief said 32 GB; measured 64 GB) |
| macOS identifier at time of erase | `disk4` (identifiers change between plug-ins; always re-check with `diskutil list external physical`) |
| Previous contents | MBR, one exFAT volume `android` (~3.3 GB of Android phone photos/videos). **Owner confirmed the data was not needed.** |

## Why this is not a boot device

Apple Silicon firmware boots only from internal APFS containers (see
[research/BOOT_CHAIN_AND_USB.md](../research/BOOT_CHAIN_AND_USB.md)). The stick is used **only** for:
1. Windows Setup / WinPE media, loaded by Project Mu UEFI *after* the internal m1n1 stub has started.
2. Staging and backup of verified artifacts (ISO, firmware builds, drivers, logs).

## Layout and rationale

| Partition | Size | Type / FS | Label | Purpose |
|---|---|---|---|---|
| disk4s1 | 209.7 MB | EFI / FAT32 | EFI | Created automatically by `diskutil` for GPT. Left empty. A spare ESP if Mu ever needs one on removable media. |
| disk4s2 | 16.0 GB | Microsoft Basic Data / **FAT32** | `WININSTALL` | Windows ARM64 install tree: `efi/boot/bootaa64.efi`, `boot.wim`, and `install.wim` **split into ≤3.8 GB `.swm` parts** (wimlib). Mu only reads FAT (EnhancedFatDxe has no exFAT driver), so anything Mu must load lives here. |
| disk4s3 | 48.0 GB | Microsoft Basic Data / **exFAT** | `BCSTAGING` | `APPLE-SILICON-WINDOWS/` staging tree: original unsplit ISO + checksum, firmware builds, drivers, research, logs. WinPE has a built-in exFAT driver, so DISM can read from here during Setup. |

The FAT32 4 GB file-size limit is the reason for the split. The Windows ARM64 `install.wim` is larger than 4 GB, and the
Microsoft-documented approaches are `.swm` split images or a FAT32 + data-partition stick. We use both.

## Command executed (with owner approval: "Yes, erase it")

```bash
diskutil partitionDisk disk4 GPT FAT32 WININSTALL 16G ExFAT BCSTAGING R
```

Pre-check immediately before: `diskutil info disk4` → Media Name "Type-C", Protocol USB, External, Removable, 64.2 GB.

## Verification (post-erase)

```
/dev/disk4 (external, physical):
   0: GUID_partition_scheme       *64.2 GB  disk4
   1: EFI EFI                     209.7 MB  disk4s1
   2: Microsoft Basic Data WININSTALL 16.0 GB disk4s2   (MS-DOS FAT32, mounted /Volumes/WININSTALL, 16.0 GB free)
   3: Microsoft Basic Data BCSTAGING  48.0 GB disk4s3   (ExFAT, mounted /Volumes/BCSTAGING, 47.9 GB free)
```

Created on `BCSTAGING`: `APPLE-SILICON-WINDOWS/{01-WINDOWS-ARM64 … 08-BUILD-OUTPUT}` (empty).

## Staged contents (2026-11-30)

| Item | Location | Verification |
|---|---|---|
| Official ISO `Windows11_Client_arm64_en-us_26300_9457.iso` (8 528 523 264 B) + `SHA256SUMS.microsoft` | BCSTAGING/APPLE-SILICON-WINDOWS/01-WINDOWS-ARM64 | SHA-256 **matches** Microsoft's published hash (see WINDOWS_IMAGE_REPORT.md) |
| Full ISO tree except `install.wim` (962 files) | WININSTALL (FAT32) | Every file SHA-256-compared against the mounted ISO: **962/962 identical** |
| `sources/install.swm` (3 981 883 451 B) + `sources/install2.swm` (3 604 356 140 B) | WININSTALL | `wimlib-imagex split … 3800`; `wimlib-imagex verify` **OK** on both parts; header: part 1 of 2, 3 images (Home, Home SL, Pro), ARM64, build 26300. Both parts < 4 GiB FAT32 limit. No unsplit install.wim on FAT32 |
| Key-file checksums | BCSTAGING/APPLE-SILICON-WINDOWS/05-INSTALLATION/WININSTALL_KEY_FILES.sha256 | install.swm `090aae40…e990`, install2.swm `f961bc46…3ecf`, bootaa64.efi `fae47d78…54e1`, boot.wim `dcf58a3d…b534` |

WININSTALL usage after staging: 7.9 GiB used, 6.9 GiB free.

## Pending

| Item | Destination | Status |
|---|---|---|
| m1n1 / Mu builds for J457 | BCSTAGING/…/02, 08 | Not built |
| Recovery instructions | BCSTAGING/…/06-RECOVERY | Not written |
| Post-copy checksum verification of every file | all | Not done |

**Caveat:** whether Mu auto-boots `\EFI\BOOT\BOOTAA64.EFI` from this stick or needs the UEFI shell (`map -r`, `FSn:`)
is unknown until a real J457 boot. The windows-on-m1 project itself contradicts on USB media support (exFAT claim vs EXP338 log).
