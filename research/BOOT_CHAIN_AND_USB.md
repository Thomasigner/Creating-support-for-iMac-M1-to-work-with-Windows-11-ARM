# Apple Silicon boot chain, USB boot, and USB staging format (iMac21,2 / J457 / M1)

Research date: 2026-11-30. Research only: no system changes were made (no bputil, csrutil, kmutil,
nvram, diskutil or other disk commands were run). Every command below is documentation for a
later, separately approved step.

Labels used in this file:
- **[V]** verified: read directly from the cited source (web page fetched on 2026-11-30, or source
  code / docs in `upstream/` at the commit noted).
- **[I]** inference: my reasoning from verified facts. Needs a hardware test or a further source
  before anyone relies on it.
- **[C]** conflict: sources disagree. Both sides are given.

Local upstream checkouts cited (paths relative to `bootcamp-imac/upstream/`):

| Repo | Remote | Commit / date |
|---|---|---|
| `m1n1` | github.com/AsahiLinux/m1n1 | 5d915bad, 2026-11-26 |
| `windows-on-m1` | github.com/paulsmir/windows-on-m1 | 6c656732, 2026-11-07 |
| `ntasi-apple_silicon_platforms_mu` | github.com/NT-for-ASi/apple_silicon_platforms_mu | 861dcc49, 2026-09-06 |
| `ntasi-m1n1_windows` | github.com/NT-for-ASi/m1n1_windows | 6dcca476, 2026-08-25 |
| `WatariBoot` | github.com/ZonatedCord/WatariBoot | 806195f8, 2026-11-24 |
| `linux` (Asahi DTs) | n/a | `arch/arm64/boot/dts/apple/t8103-j457.dts` |

---

## Q1. Can an Apple Silicon Mac boot a third-party OS directly from USB, as Intel Macs could?

### Short answer

**No.** No firmware stage on an Apple Silicon Mac will run a third-party bootloader from a USB
disk. The chain always starts on the **internal SSD**:

1. SecureROM
2. LLB/iBoot1, kept in NOR
3. a LocalPolicy stored on the internal SSD
4. iBoot2 and the boot objects in an APFS container that is set up like macOS.

A third-party OS gets control only as a *custom boot object* (fuOS), and that object is enrolled
from 1TR into an APFS "stub" container on the internal SSD. Once that code (m1n1) is running, it
can load a UEFI implementation (U-Boot or Project Mu). That UEFI implementation **can** then boot
EFI binaries from USB mass storage, including Windows Setup media. So "boot from USB" is possible
only as the *last* hop. It can never be the first.

### Verified facts: the Apple boot chain

- **[V]** On a signature-verification error, LLB boots recoveryOS. LLB loads the LocalPolicy and
  checks an anti-replay value against the Secure Storage Component. Under Full Security it checks
  the *personalized* iBoot signature. Under Reduced or Permissive Security it checks the
  *global* signature.
  Source: Apple Platform Security, "Boot process for a Mac with Apple silicon".
  https://support.apple.com/guide/security/boot-process-secac71d5623/web
- **[V]** The LocalPolicy is "signed locally by a private key that's available only within a
  particular computer's Secure Enclave". It records Full, Reduced or Permissive Security.
  Permissive "tells iBoot that it should accept some boot objects being signed by the Secure
  Enclave". (same source)
- **[V]** Security policy is set **per installed OS**. Permissive Security "can be accessed only
  from command-line tools". Lowering security requires entering recoveryOS by holding the power
  button and authenticating. Apple "doesn't provide or support custom XNU kernels".
  Source: Apple Platform Security, "Startup Disk security policy control".
  https://support.apple.com/guide/security/startup-disk-security-policy-control-sec7d92dc49f/web
- **[V]** LocalPolicy fields:
  - `smb0`: a globally signed next stage is allowed.
  - `smb1`: "iBoot allows objects such as a custom kernel collection to be Secure Enclave signed
    with the same key as the LocalPolicy". Requires `smb0`. Set in 1TR.
  - `coih`: the CustomOS manifest hash. "Users change the `coih` value implicitly when they use
    the `kmutil configure-boot` command-line tool in 1TR."
  - Apple's definition of 1TR: "a boot into the paired recoveryOS initiated by a physical power
    button single-press-and-hold."

  Source: Apple Platform Security, "Contents of a LocalPolicy file".
  https://support.apple.com/guide/security/contents-a-localpolicy-file-mac-apple-silicon-secc745a0845/web
- **[V]** Boot modes:
  - Normal boot: press and release the power button.
  - Paired recoveryOS: press and hold.
  - Fallback recoveryOS: double-press and hold.

  Source: Apple Platform Security, "Boot modes". https://support.apple.com/guide/security/boot-modes-sec10869885b/web
- **[V]** Where iBoot1 finds things:
  - It reads the NVRAM `boot-volume` variable, in the form `<part-type-uuid>:<part-uuid>:<volume-group-uuid>`.
  - It reads the LocalPolicy from the **iSCPreboot** partition at
    `/<volume-group-uuid>/LocalPolicy/<policy-hash>.img4`.
  - It loads `iBoot.img4` from the target container's **Preboot** subvolume.
  - It recognizes an `fuos` linked manifest.
  - SEP boot modes are macOS=0, 1TR=1, recoveryOS=2. Boot-policy edits fail outside 1TR.

  Source: Asahi docs, "Boot". https://asahilinux.org/docs/fw/boot/
- **[V]** "There is no external storage boot support in the bootloader flow on these machines."
  For an external macOS, the boot picker copies the external OS's Preboot structure to internal
  NVMe before booting it. The boot picker itself is a macOS app running in recoveryOS. 1TR "is
  required in order to install a custom OS kernel".
  Source: Asahi docs, "Introduction to Apple Silicon". https://asahilinux.org/docs/platform/introduction/
- **[V]** Third-party summary of the same behaviour (macOS-only): "all Apple silicon Macs always
  start their boot process from their internal SSD". "A complete macOS boot volume group is still
  required on the internal SSD to be able to boot from external disks". The LocalPolicy "is saved
  to the internal SSD".
  Source: Eclectic Light, 2025-02-21.
  https://eclecticlight.co/2025/02/21/how-external-bootable-disks-work-with-apple-silicon-macs/
- **[V]** Per-container boot policy, from Asahi's account of the security model:
  - "The SEP maintains a Boot Policy for each APFS container."
  - The user gives the SEP a kernelcache, and the SEP hashes and signs it.
  - Demoting a container to Permissive can only be done from 1TR.
  - 1TR is entered only from a cold boot by holding the physical power button.
  - Machine Owner credentials are required, and some steps ask for them a second time.
  - Asahi never alters the security settings of any other OS volume. The macOS container stays
    at Full Security.

  Source: Asahi docs, "Apple Silicon platform security". https://asahilinux.org/docs/platform/security/

### Verified facts: how third-party OSes plug in (the Asahi model)

- **[V]** The per-OS layout is:
  1. An APFS **stub macOS container** (about 2.5 GB). It holds iBoot2, firmware, the XNU-paired
     recoveryOS, **m1n1 as the fuOS "kernel"**, and nearly empty root/data subvolumes.
  2. A FAT32 **ESP** (about 512 MB). It holds m1n1 stage 2, device trees, and U-Boot or another
     loader.
  3. The OS's own partitions.

  Every OS gets its own ESP. "USB installers that use the UEFI-only setup mode must boot through
  the standard UEFI protocol from a FAT32 ESP." The installer offers a **UEFI-only** option, and a
  UEFI-only install lets any OS boot from USB.
  Source: Asahi docs, "Open OS Platform Interoperability". https://asahilinux.org/docs/platform/open-os-interop/
- **[V]** The Fedora Asahi standard layout is a 2.5 GB APFS stub (with m1n1 stage 1), a 500 MB ESP
  (m1n1 stage 2, U-Boot, GRUB) and the OS root. **Never touch** the first partition (iBoot System
  Container) or the last one (`Apple_APFS_Recovery`). Use `diskutil`, not the Disk Utility app.
  Source: Asahi docs, "Partitioning cheatsheet". https://asahilinux.org/docs/sw/partitioning-cheatsheet/
- **[V]** Stage 1 is installed from 1TR. You must use *that OS's* recovery:
  `kmutil configure-boot -c m1n1-stage1.bin --raw --entry-point 2048 --lowest-virtual-address 0 -v <path to OS volume>`.
  The raw form needs a macOS 12.1 or newer stub. Stage 1 is configured with
  `chainload=<ESP-PARTUUID>;m1n1/boot.bin`, and the PARTUUID must be lowercase. To revert:
  `csrutil enable`. "do NOT choose to enable full security when prompted, as this will uninstall
  m1n1".
  Source: Asahi docs, "m1n1 user guide". https://asahilinux.org/docs/sw/m1n1-user-guide/
- **[V]** Stage 1 is signed with a machine-specific key and is effectively immutable. It loads
  `<ESP>/m1n1/boot.bin`. **"The ESP must be on internal storage ... no external storage is
  supported"** for that stage-1 to stage-2 hop. USB rescue/installer images are bootable *by the
  installed chain* when the USB has its own ESP containing `/EFI/BOOT/BOOTAA64.EFI`.
  Source: Asahi docs, "Boot process guide". https://asahilinux.org/docs/alt/boot-process-guide/

### What MUST be on the internal SSD vs what CAN be on USB

| Component | Location | Basis |
|---|---|---|
| iBoot System Container (iSCPreboot: LocalPolicies), system recoveryOS, `Apple_APFS_Recovery` | Internal, Apple-owned, never touch | [V] fw/boot, partitioning cheatsheet |
| **Stub APFS container** (about 2.5 GB): Preboot with iBoot2 and firmware, paired recoveryOS, near-empty system/data volumes, **m1n1 stage 1 enrolled as fuOS via `kmutil configure-boot`**, Permissive LocalPolicy | **Internal (required)** | [V] open-os-interop, m1n1 guide, intro ("no external storage boot support") |
| **m1n1 stage 2** (`<ESP>/m1n1/boot.bin`): for Windows this is the m1n1_windows hypervisor plus embedded Mu FD, or U-Boot for the Asahi stock path | **Internal ESP (required by stock stage 1)**, about 500 MB FAT32 | [V] boot-process-guide ("no external storage is supported"). [I] A custom stage-1 `chainload=` could point elsewhere, but stock m1n1 stage 1 only reads an NVMe partition by PARTUUID. |
| UEFI firmware (U-Boot or Project Mu) | Embedded in stage 2 on the internal ESP | [V] windows-on-m1 INSTALL.md §3 |
| Windows Boot Manager plus **installation media** (`\EFI\BOOT\BOOTAA64.EFI`, `boot.wim`, `install.wim`/`.swm`/`.esd`) | **USB is OK.** UEFI loads it through the firmware's USB stack | [V] Asahi U-Boot doc, windows-on-m1 INSTALL.md §5, NT-for-ASi Mu README |
| Installed Windows (MSR, Windows ESP, NTFS) | Internal, in free space left by the Asahi installer (windows-on-m1). [I] External Windows-To-Go would need a working Windows USB storage path after ExitBootServices. Not attempted in the sources. | [V] windows-on-m1 INSTALL.md §7 |

**Minimum internal footprint [V/I].** About 2.5 GB for the stub container and about 0.5 GB for the
ESP, plus whatever space Windows uses. The Asahi installer's "UEFI environment only
(m1n1 + U-Boot + ESP)" option creates exactly the stub and the ESP, and leaves the rest
unpartitioned (windows-on-m1 INSTALL.md, Stage A). Asahi docs give the sizes. The installer prints
the exact minimum at run time.

### Can U-Boot or UEFI on Apple Silicon boot from USB mass storage? Which iMac ports?

- **[V]** Asahi U-Boot boots from USB. Interrupt autoboot, then `run bootcmd_usb0`. If USB fails,
  use `usb start` / `usb reset`. Keep only one USB storage device attached.
  Known exclusions: USB-A ports, **"the two USB Type-C ports furthest from the power cable on the
  iMacs"**, and the front ports on the M1 Max Mac Studio. Multi-function devices (hubs with NICs,
  some keyboards) do not work. A hub with an empty SD-card slot can hard-reset the Mac.
  Source: https://asahilinux.org/docs/sw/u-boot/
- **[V]** Those failing iMac ports belong to the **4-port J456**. The PCI xHCI controller is
  listed as "J456 (4-port iMac) only" in https://asahilinux.org/docs/platform/introduction/, and
  that controller "requir[es] firmware which we cannot redistribute". The DT for
  **`t8103-j457.dts` is "Apple iMac (24-inch, 2x USB-C, M1, 2021)"**. It has no extra hpm2/hpm3
  USB-PD controllers. The J456 DT adds `hpm2@3b` and `hpm3@3c` (cd321x).
- **[I]** On **J457 (iMac21,2), both USB-C ports are SoC-native Thunderbolt/USB4 ATC ports**, with a
  DWC3 controller, an ATC PHY and a TI TIPD (cd321x) USB-PD controller each. Both should work in
  U-Boot and Mu. Verify on hardware. (Model mapping: iMac21,2 = J457 two-port, iMac21,1 = J456
  four-port. This matches the task brief and the Asahi device naming. Check with
  `sysctl hw.model` / `ioreg`, read-only.)
- **[V]** m1n1 powers up the TIPD controllers itself before handing off. `src/usb.c` iterates the
  `hpmX` nodes and calls `tps6598x_powerup()` (`usb_init_one`). It contains a DWC3 driver
  (`src/usb_dwc3.c`) and copies ATC/USB4 PHY tunables into the DT (`src/kboot_atc.c`,
  `src/kboot.c`). Asahi U-Boot needed a fix that forces DWC3 into host mode when the DT says
  `dr_mode = "otg"` (github.com/AsahiLinux/u-boot/pull/3, from search results).
- **[V]** NT-for-ASi Mu: "can boot off a external mass storage device off a USB-C port (note: not
  without hacks...)" (`ntasi-apple_silicon_platforms_mu/README.md`, Status). The windows-on-m1
  Mu fork does its own "Apple USB Type-C bring-up [that] initializes PHY, power, xHCI, and DART
  state". In assisted mode one controller stays with the m1n1 proxy and the other goes to Windows
  (`windows-on-m1/documentation/ARCHITECTURE.md`, "USB xHCI handoff"). So **in assisted/debug
  mode only one of J457's two ports is usable for media, keyboard or hubs**.
- **[V]** Windows Boot Manager needs **ACPI** (plus GIC and PSCI). It is therefore launched by
  **Project Mu**, not by U-Boot. U-Boot's EFI provides a device tree. WatariBoot's experiments show
  that Windows requires a GIC distributor (README V2, F-14). That is why m1n1_windows / Watari EL2
  run an EL2 layer that emulates GICv3.

### How the Windows-on-Apple-Silicon chain reaches Windows Boot Manager

Validated by the windows-on-m1 project on J313 (M1 MacBook Air). Not yet done on any iMac.

```
power on -> SecureROM -> LLB/iBoot1 (NOR) -> LocalPolicy (iSCPreboot, Permissive, coih=m1n1)
 -> iBoot2 from the stub container's Preboot -> m1n1 stage 1 (fuOS, SEP-signed, internal)
 -> m1n1 stage 2 = <internal ESP>/m1n1/boot.bin  (m1n1_windows EL2 hypervisor + embedded Mu FD)
 -> Project Mu UEFI at EL1 (ACPI, GOP, USB xHCI, NVMe bridge; vGICv3 provided by EL2)
 -> \EFI\BOOT\BOOTAA64.EFI = Windows Boot Manager (bootmgfw.efi)
      - on the USB installer: WinPE/Setup from sources\boot.wim (RAM disk)
      - after install: the Windows ESP on internal NVMe -> BCD -> winload.efi -> ntoskrnl
```

Sources:
- [V] `windows-on-m1/README.md` ("How it works", "Two operating modes")
- [V] `windows-on-m1/documentation/INSTALL.md` §3, §5, §10, §11

- **[V]** The installed-system policy of the windows-on-m1 Mu searches internal block devices for
  `\EFI\BOOT\BOOTAA64.EFI`. It "does not depend on persistent UEFI `BootOrder`", because there is
  no EFI variable store. (INSTALL.md §10. The same limitation for U-Boot is noted in Asahi
  open-os-interop.)
- **[V]** Physical interactions in the windows-on-m1 procedure (INSTALL.md Stage B):
  1. Fully shut down and wait about 15 s.
  2. **Press and hold the power button** until "Loading startup options" appears.
  3. Select the new volume (for example "Windows"). This enters its paired 1TR and launches
     "Finish Installation".
  4. **Enter the Machine Owner admin credentials.** They may be asked for more than once.
  5. **Accept the reduced/permissive security change** and the m1n1 stage 1 install.
  6. Later, choose the "Windows" entry in Startup Options, or make it the default startup disk.

  The Asahi installer itself runs from macOS: `curl https://alx.sh | sh`.
- **[V]** Does Windows Setup need its media internal or external? **External USB works.** The
  validated path booted the USB's `\EFI\BOOT\BOOTAA64.EFI` into WinPE, then used **manual DISM**
  (`dism /Apply-Image` from the USB's `install.wim` to an internal NTFS partition, then `bcdboot`).
  It did not use GUI Setup's install path (INSTALL.md §4–§10). Requirements:
  1. The UEFI firmware must read the USB filesystem in order to load `BOOTAA64.EFI` and
     `boot.wim`.
  2. After ExitBootServices, **Windows itself** must see the USB through xHCI routing or a driver,
     to read `install.wim`.
  3. Windows must see the **internal SSD**. In windows-on-m1 this happens through a hypervisor
     NVMe bridge or the AppleAns driver, because Apple ANS is not a standard PCIe NVMe device.

  [I] Staging the install image on the internal SSD instead does not help. WinPE could not read
  the internal SSD without the same storage path anyway.
- **[C] exFAT media.** INSTALL.md §4 says the USB was GPT + **exFAT** and that "the J313 Mu build
  used here can read that exFAT device". The project's own lab log contradicts this.
  `windows-on-m1/investigation/EXPERIMENTS.md` (EXP338, 2026-09-02) says: "the physical USB
  appeared as block media but its exFAT partition had no SimpleFS mapping. Current Mu contains
  EnhancedFatDxe and no exFAT filesystem driver ... This rejects direct UEFI loading from this
  exFAT volume, NOT its use from Windows PE". In that run WinPE was then loaded as an 800 MiB
  **RAM image pushed from the host Mac** (EXP340). Once WinPE was running it read the exFAT stick,
  because `exfat.sys` is in WinPE.
  NT-for-ASi Mu platform FDFs include only `FatPkg/EnhancedFatDxe/Fat.inf`, which handles
  FAT12/16/32 only. See for example `Platform/MacMini2020Pkg/MacMini2020.fdf:214` and
  `Silicon/Apple/AppleSiliconPkg/AppleSiliconPkg.dsc.inc:674`.
  **Conclusion [I]: for a standalone (no host Mac) boot, the files the firmware loads must be on
  FAT32.** See Q2.

### Reversibility and recovery

| Situation | Action | Source |
|---|---|---|
| Undo only a custom stage 2 (`m1n1/boot.bin`) | Boot macOS through Startup Options and restore the original `boot.bin` on the ESP. windows-on-m1 has `scripts/install-esp.sh restore --disk diskXsY`, which keeps a backup. | [V] INSTALL.md §3, "Recovery" |
| Make macOS the default again | System Settings > General > Startup Disk, or hold the power button, select Macintosh HD and hold **Option** to "Always Use". If Startup Options won't appear, use the **double-press-and-hold** (fallback recovery). | [V] partitioning cheatsheet. Boot modes guide. |
| Remove the whole third-party install | 1. Set macOS as default. 2. `diskutil apfs deleteContainer <stub>`. 3. `diskutil eraseVolume free free <ESP>` (and any other partitions). 4. `diskutil apfs resizeContainer disk0s2 0` to give the space back to macOS. Never touch the iSC container or `Apple_APFS_Recovery`. The stub's LocalPolicy dies with its container. The macOS LocalPolicy (Full Security) is never changed. | [V] partitioning cheatsheet, security doc |
| Undo stage 1 only | In the stub's 1TR: `csrutil enable` (do not accept Full Security unless you want m1n1 removed), or re-run `kmutil configure-boot` | [V] m1n1 user guide |
| Mac won't boot at all | DFU **revive** (keeps data if recoverable: firmware and recoveryOS only). If that fails, DFU **restore** (erases all internal data). Needs a **second Mac** running macOS 14 or later, with Finder or Apple Configurator, internet access (allow Apple 17.0.0.0/8), and a **USB-C cable that supports data and charging. Not a Thunderbolt 3 cable.** iMac (24-inch, M1, 2021): **disconnect power, hold the power button while reconnecting power, keep holding about 3 s**. Use the rightmost Thunderbolt port as shown in Apple's illustration; Apple points to "How to identify the DFU port on Mac". | [V] https://support.apple.com/guide/platform-support/mac-firmware-revive-and-restore-supba4c7d7cc/web , https://support.apple.com/en-nz/guide/apple-configurator-mac/apdd5f3c75ad/2.16/mac/12.4 |
| Bricking risk | "AS Macs are designed to be brick-proof". DFU from ROM works even if NOR and NVMe are destroyed (the NOR case is untested). DFU "requires phoning home". | [V] Asahi intro |

**[I] Risk notes specific to this machine:**
1. **FileVault on.** The Asahi installer resizes the macOS APFS container. Asahi documents this
   as supported, but it was not re-verified here. Keep a full backup.
2. **macOS 27.2.1 / mBoot-20457.41.3.** Compatibility of the Asahi installer and the stub IPSW with
   this newer host and system firmware was not checked. Newer system firmware generally boots
   older stub OSes; that is the Asahi design premise. Confirm against the installer's current
   release notes before running it.
3. windows-on-m1 supports **J313 only**. J457 (same T8103 SoC) needs its own Mu platform package
   (DSDT, display, ports). NT-for-ASi has packages for MBA/MBP/Mini but **no iMac platform**
   (`ntasi-apple_silicon_platforms_mu/Platform/`).

---

## Q2. USB staging format

### Verified constraints

- **[V]** The UEFI firmwares involved read FAT only.
  - NT-for-ASi Mu and the windows-on-m1 Mu use EDK2 `EnhancedFatDxe` (FAT12/16/32) and have
    **no exFAT driver** (FDF grep, EXP338 above).
  - Asahi: installer media "must boot through the standard UEFI protocol from a FAT32 ESP"
    (open-os-interop).
  - Microsoft: "FAT32 is required to boot many modern (UEFI-based) PCs, but has a maximum file
    size of 4GB" (https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/split-a-windows-image--wim--file-to-span-across-multiple-dvds).
- **[V]** The FAT32 limits Microsoft cites are a 4 GB file maximum and a 32 GB partition maximum.
  The 32 GB figure is a Windows format-tool limit. Microsoft's workaround is a **multi-partition
  USB**: a FAT32 boot partition plus an NTFS partition for large images. This is supported by
  Windows 10 1703 and later and by WinPE.
  Source: https://learn.microsoft.com/en-us/windows-hardware/manufacture/desktop/winpe--use-a-single-usb-key-for-winpe-and-a-wim-file---wim
- **[V]** Split WIM:
  - Command: `Dism /Split-Image /ImageFile:...\install.wim /SWMFile:...\install.swm /FileSize:4000`.
  - Output files are named `install.swm`, `install2.swm`, ...
  - For Setup: "copy the set of .swm files into the Sources folder on the installation media and
    then run Windows Setup". For DISM: `/ImageFile:install.swm /SWMFile:install*.swm`.
  - A .swm set cannot be modified, and all parts must be in one folder.

  (same Microsoft split-image page)
- **[V]** WinPE in the Windows 11 ARM64 media includes `exfat.sys`, `fastfat` and `ntfs`, so it
  reads exFAT/FAT32/NTFS on MBR or GPT once it is running (windows-on-m1 EXPERIMENTS.md EXP340 and
  around line 58652).
- **[V]** The Windows 11 26H2 ARM64 ISO is about 8.0 GB (third-party listing; see
  WINDOWS_ISO_SOURCING.md). **[I]** So `sources/install.wim` is well over 4 GB and cannot sit on
  FAT32 unsplit.
- **[I]** In BCD, Windows Boot Manager loads `\sources\boot.wim` from the **same partition** it
  booted from (ramdisk `[boot]`). So `EFI\`, `boot\` and `sources\boot.wim` plus `boot.sdi` must
  sit together on the FAT32 partition. `boot.wim` is under 1 GB, so this is fine.

### Comparison

| Option | Firmware loads BOOTAA64.EFI? | install image >4 GB | macOS can write it natively | Verdict |
|---|---|---|---|---|
| Single FAT32, `install.wim` split to `.swm` (wimlib) | Yes | Yes, split | Yes (`newfs_msdos`, `diskutil`) | **Best for standalone boot** |
| Single FAT32, `install.esd` (wimlib export `--solid`) | Yes | Only if the ESD is under 4 GB. Uncertain for the multi-edition ARM64 image. A single exported edition is more likely to fit. [I] | Yes | Fallback |
| Single exFAT (windows-on-m1 INSTALL.md) | **No on stock Mu or EDK2** [V EXP338]. U-Boot exFAT support is unverified. | Yes | Yes | Only with a host-pushed RAM WinPE |
| Single NTFS (Rufus default + UEFI:NTFS) | Needs an NTFS driver in firmware. Rufus's UEFI:NTFS is an extra EFI app. Untested on Mu or ARM64. | Yes | No (macOS NTFS is read-only) | Avoid |
| MBR vs GPT | EDK2 PartitionDxe and U-Boot read both | n/a | both | **GPT** (matches internal layout, no 2 TB issues). MBR also works. [I] |

### Recommended 64 GB stick layout [I, built on the verified constraints]

```
GPT
 p1  EFI System Partition (diskutil creates this automatically, ~200 MiB FAT32, label EFI). Leave empty.
 p2  FAT32  "WIN11ARM"  16 GiB  Microsoft Basic Data
       \EFI\BOOT\BOOTAA64.EFI, \EFI\Microsoft\..., \boot\..., \bootmgr.efi, \setup.exe
       \sources\boot.wim + all other ISO files
       \sources\install.swm, install2.swm[, install3.swm]   (install.wim split to <=3800 MB parts)
 p3  exFAT  "STAGE"     remainder (~43 GiB)
       \win\install.wim          (unsplit copy, for DISM /Apply-Image from WinPE)
       \drivers\...              (iMac/Apple drivers, INF packages for dism /Add-Driver)
       \fw\                      (m1n1/Mu build artefacts + SHA256SUMS, for staging only; the firmware never boots from here)
       \logs\                    (WinPE / DISM / setupact logs written back)
       \scripts\                 (diskpart/DISM scripts, e.g. adapted reinstall-windows.cmd)
```

Why this layout:
1. **FAT32 holds everything the firmware must load**, because Mu has only EnhancedFatDxe. Splitting
   `install.wim` keeps Windows Setup working unattended or GUI. Setup reads `install.swm` from
   `sources\` per Microsoft.
2. **exFAT holds the large, mutable material.** macOS can write it natively, and WinPE reads it
   with `exfat.sys`. It also keeps an **unsplit `install.wim`** for the validated
   `dism /Apply-Image` path, which avoids `.swm` restrictions (you cannot modify them).
3. **16 GiB for FAT32** is far below the 32 GB Windows-format limit and is plenty for an ISO of
   about 8 GB. That keeps the volume portable to Windows tools as well.
4. **The empty diskutil-created ESP at p1 is harmless.** EDK2 BDS enumerates every FAT SimpleFS
   on removable media and looks for `\EFI\BOOT\BOOTAA64.EFI`.
   - [I] If you plan to use U-Boot `bootcmd_usb0`, note that U-Boot's distro boot may scan only
     "bootable" GPT partitions, meaning ESP type or the legacy-BIOS-bootable attribute. Either
     put the Windows files on an ESP-type partition, or set attribute bit 2 on p2 with `sgdisk`.
     For the Windows path this doesn't matter, because Mu, not U-Boot, launches Windows Boot
     Manager.
5. **Basic Data type (not ESP type) on p2** means WinPE and Setup assign it a drive letter.
   [I] Windows usually does not mount ESP-type partitions with a letter, and Setup needs to find
   `sources\`.

Commands for later (not run; need approval, and must target the verified USB `diskN`, **never**
`disk0`):

```sh
diskutil list external physical                    # identify the stick
diskutil partitionDisk diskN GPT FAT32 WIN11ARM 16G ExFAT STAGE R
hdiutil attach Win11_26H2_*_Arm64.iso              # mount ISO (read-only)
rsync -av --exclude=sources/install.wim /Volumes/<ISO>/ /Volumes/WIN11ARM/
brew install wimlib                                # wimlib-imagex
wimlib-imagex split /Volumes/<ISO>/sources/install.wim /Volumes/WIN11ARM/sources/install.swm 3800
cp /Volumes/<ISO>/sources/install.wim /Volumes/STAGE/win/
wimlib-imagex info /Volumes/STAGE/win/install.wim  # list edition indexes
```

ESD alternative (optional):
`wimlib-imagex export install.wim <index> install.esd --solid` exports one edition with LZMS
solid compression. Use it only if the result is under 4 GB, and test that Setup accepts it.

---

## Open items to verify on hardware or in later research

1. Read-only check that this iMac is J457/iMac21,2 (`sysctl hw.model`) and that both rear USB-C
   ports enumerate under U-Boot and Mu.
2. A Mu platform package for J457: DSDT, display (DCP), and USB ports with their TIPD i2c
   addresses from `t8103-j457.dts`.
3. Whether Mu BDS auto-selects the USB `BOOTAA64.EFI` on p2, or whether the UEFI Shell
   (`map -r`, `FSn:`) is needed (windows-on-m1 INSTALL.md §5).
4. The Asahi installer's behaviour on macOS 27.2.1 with FileVault on.
