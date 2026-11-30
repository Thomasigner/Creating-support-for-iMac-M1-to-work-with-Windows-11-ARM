# WINDOWS_IMAGE_REPORT

Status: **Official image downloaded and SHA-256 verified (2026-11-30).** Unmodified. Sourcing research:
[research/WINDOWS_ISO_SOURCING.md](../research/WINDOWS_ISO_SOURCING.md).

## Provenance

| Field | Value |
|---|---|
| Page | https://www.microsoft.com/en-us/software-download/windows11arm64 ("Download Windows 11 for Arm-based PCs") |
| Page banner | Current release: Windows 11 2026 Update, Version 26H2 |
| Selection | "Windows 11 (multi-edition ISO for Arm64)", language English (United States) |
| Download host | `software.download.prss.microsoft.com` (Microsoft CDN; signed link valid 24 h) |
| File | `Windows11_Client_arm64_en-us_26300_9457.iso` |
| Size | 8 528 523 264 bytes (7.94 GiB) |
| Published SHA-256 (row "English 64-bit" on the same page) | `8992F2D2CFD2FA647E579E9EB31FC21F34DA8333C29B6170FDE17D2ED6623E9C` |
| Computed SHA-256 | `shasum -a 256 -c` → **OK (match)** |
| Volume label | `CCCOMA_A64FRE_EN-US_DV9` |
| Stored at | USB `BCSTAGING:/APPLE-SILICON-WINDOWS/01-WINDOWS-ARM64/` (+ `SHA256SUMS.microsoft`). Not committed to git (licensed Microsoft binary, 8 GB) |

## Contents (inspected read-only via `hdiutil attach -readonly`)

| Path | Finding |
|---|---|
| `efi/boot/bootaa64.efi` | PE32+ EFI application, **AArch64**. This is what Project Mu launches from removable media |
| `bootmgfw.efi`, `bootmgr.efi` (root) | AArch64 PE32+ (Windows Boot Manager) |
| `efi/microsoft/boot/bcd` | Boot Configuration Data for the setup media |
| `efi/microsoft/boot/efisys*.bin`, `cdboot*.efi` | El Torito/optical boot images (not used on Apple Silicon) |
| `efi/microsoft/boot/cipolicies`, `winsipolicy.p7b`, `boot.stl` | Code-integrity / Secure Boot policy files. Secure Boot is not available under Mu here, so these do not block a test-signed driver setup |
| `sources/boot.wim` | 630 MB, 2 images: **#1 Microsoft Windows PE (arm64)**, **#2 Microsoft Windows Setup (arm64)**, build **26100.9457** |
| `sources/install.wim` | **7.61 GB** (exceeds the FAT32 4 GB limit), LZX, 3 images, all **ARM64, build 26300.9457**: #1 Windows 11 Home (Core), #2 Home Single Language, #3 **Windows 11 Pro (Professional)** |

Note: WinPE/Setup (boot.wim) reports the 26100 platform build while install.wim reports 26300. Recorded as observed.

## Driver injection requirements (for later stages)

- **No third-party driver is needed for WinPE to start** under the hypervisor stack: CPU, interrupts (vGICv3), timers,
  emulated NVMe (inbox `stornvme`), USB (inbox `usbxhci`) and display (Microsoft Basic Display) all use inbox drivers.
  This is the reason the upstream projects chose emulation [D].
- J457-specific drivers that do not exist yet (USB PHY companion, native AppleAns, Wi-Fi) would be added later via
  `DISM /Add-Driver` into boot.wim index 2 and the applied image, or with `drvload` in WinPE. They must be **test-signed**
  with test signing enabled in the BCD (`bcdedit /set testsigning on`). Nothing is injected now.
- The original ISO stays unmodified. Any injected copies of boot.wim will be separate, documented artifacts.

## Installation media structure for the Apple Silicon chain

Normal PC "bootable USB" assumptions do **not** apply: iBoot cannot boot this stick. The flow is
internal m1n1 stub → Mu (internal ESP) → Mu reads the stick's **FAT32** partition → `\efi\boot\bootaa64.efi` → WinPE →
Setup applies `install.swm` to the internal NTFS partition (through emulated NVMe).

Prepared on USB `WININSTALL` (FAT32): full ISO tree with `sources/install.wim` replaced by split
`install.swm`, `install2.swm`, … (≤ 3800 MB each). Windows Setup accepts split images natively. Verification results:
[USB_PREPARATION_REPORT.md](USB_PREPARATION_REPORT.md).

## Not done / not verified

- Booting this media on the iMac (impossible until the internal stub + J457 Mu package exist).
- Whether Mu auto-boots `bootaa64.efi` from the USB stick or needs the UEFI shell.
- Which Windows build upstream projects validated against (paulsmir docs: WDK 10.0.26100; WinPE 26100 claimed by
  NT-for-ASi). A 26300 install image is not yet proven on any M1 stack by us.
