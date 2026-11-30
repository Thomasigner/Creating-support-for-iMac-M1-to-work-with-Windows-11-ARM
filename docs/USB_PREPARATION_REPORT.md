# USB_PREPARATION_REPORT

Status: **Layout prepared (2026-11-30). Contents not yet staged** (ISO and build outputs pending).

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

## Pending

| Item | Destination | Status |
|---|---|---|
| Official Windows 11 ARM64 ISO (26H2) + SHA-256 | BCSTAGING/…/01-WINDOWS-ARM64 | Not downloaded |
| Extracted install tree with split `install.wim` | WININSTALL | Not done |
| m1n1 / Mu builds for J457 | BCSTAGING/…/02, 08 | Not built |
| Recovery instructions | BCSTAGING/…/06-RECOVERY | Not written |
| Post-copy checksum verification of every file | all | Not done |

**Caveat:** whether Mu auto-boots `\EFI\BOOT\BOOTAA64.EFI` from this stick or needs the UEFI shell (`map -r`, `FSn:`)
is unknown until a real J457 boot. The windows-on-m1 project itself contradicts on USB media support (exFAT claim vs EXP338 log).
