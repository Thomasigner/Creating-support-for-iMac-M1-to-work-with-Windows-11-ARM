# COMPONENT_REUSE_PLAN

Every component needed for native Windows 11 ARM64 on our iMac (J457), classified against the inventory in
[EXISTING_PROJECT_AUDIT.md](EXISTING_PROJECT_AUDIT.md). Hardware facts come from [MACHINE_PROFILE.md](MACHINE_PROFILE.md).

**Classes:** **A** reuse directly · **B** reuse with configuration changes · **C** reuse with hardware-specific
modifications · **D** requires additional development · **E** not applicable to our hardware · **F** experimental, unsuitable for installation.

**Base stack decision:** the paulsmir/windows-on-m1 lineage at the **reachable** tag `j313-8core-native-input-v1`
(m1n1 `9cd80ac6`, Mu `8b4dc4b4`, MU_BASECORE `dcb182ec`). This is the most complete stack with a documented
standalone (no second Mac) cold boot. It is MIT/BSD-licensed, so a patch series is legally simple. WatariBoot (MIT) is a design
reference for the M1 vGIC erratum and timer/IPI handling. Our work is kept as **patch series against these pins**
(`patches/<upstream>/NNNN-*.patch`), not wholesale forks. NT-for-ASi's maintainer rejects AI-assisted contributions,
so nothing is sent upstream there.

## Boot chain

| # | Component | Source (pin) | Class | Work needed for J457 |
|---|---|---|---|---|
| 1 | m1n1 stage 1 (internal stub container) | AsahiLinux/m1n1 release via Asahi-installer-style flow | **B** | Standard Asahi stub procedure (1TR, Permissive Security, `kmutil configure-boot`). **Owner-run, later stage.** Stub macOS version should be 13.5 (firmware ABI the M1 stacks target) |
| 2 | m1n1 stage 2 + EL2 hypervisor (vGICv3, PSCI, vNVMe, USB pass-through) | paulsmir/m1n1_windows `9cd80ac6` | **C** | Board-target abstraction (J457 = `0x3735344a`); J457 golden launch contract (`ram_size`, `firmware_base`, `boot_args_base` must be **captured from a real m1n1 boot on J457**); guest framebuffer 2560×1440 proposed; USB: debug host on drd0, hub on drd1. Detail: research/J457_HYPERVISOR_DELTA.md |
| 3 | AIC → GIC compatibility | Same hypervisor (vGIC); WatariBoot as reference | **B** | SoC-level and shared by all M1 machines. Config only (route table for J457 IRQ set) |
| 4 | Project Mu UEFI core (`AppleSiliconPkg`) | paulsmir Mu `8b4dc4b4` | **B** | Build config; `AIC_BUILD=FALSE` |
| 5 | **J457 Mu platform package** (`iMac2021TwoPortPkg`) | Template: NT-for-ASi `MacMini2020Pkg` (J274) + paulsmir J313 package | **D** | **New development.** DSC/FDF, SMBIOS (iMac21,2), ACPI DSDT (CPUs, xHCI on correct drd, UART IRQ 605), memory map, GOP framebuffer 4480×2520 |
| 6 | ACPI MADT/GTDT/PPTT (8 CPUs, 4P+4E, GICv3) | NT-for-ASi M1 tables | **A** | Same SoC. Fix possible duplicate GTDT |
| 7 | Windows Boot Manager / WinPE | Microsoft ISO (unmodified) | **A** | None |
| 8 | AIC HAL extension | NT-for-ASi `aic_hal_ext` `d1ba2791` | **F** | Not used. Build-pinned private offsets, untested |
| 9 | TF-A for Apple | NT-for-ASi arm-trusted-firmware-apple | **E** | M1 has no EL3 to use. Not applicable |
| 10 | iMac Mu scaffolds | aurora-silicon `iMac24Late2021TwoPortPkg`, JamiNeedsSleep `iMacFamilyPkg` | **F** | Read only. Machine-generated and contradictory, never built |

## Drivers and devices (ranked by importance)

| Rank | Device (J457) | Source | Class | Windows driver model | Notes |
|---|---|---|---|---|---|
| 1 | CPU topology / SMP / timers / IPIs | Hypervisor PSCI + vGIC (item 2) | **B** | Inbox (HAL + ACPI) | Same T8103. Validate 8 cores and E/P classes on J457 |
| 2 | **Internal storage (ANS)**, stage 1 | Hypervisor vNVMe bridge | **C** | Inbox `stornvme` sees an emulated NVMe | ~300 MB/s [D]. Needed so Windows can reach its partition |
| 2b | Internal storage, native | paulsmir AppleAns StorPort (**upstream `main` only**) | **F** (was C) | StorPort miniport (boot-start) | **Corrected 2026-11-30:** not present at our pinned tag; its own `NATIVE_PATH.md` says "native read-only V1 … not hardware qualified" and it depends on a hypervisor ANS broker ABI that exists only on `main`. Reuse requires porting that broker into our hypervisor branch. See DRIVER_COMPATIBILITY.md |
| 3 | **USB host (keyboard/mouse!)** | Hypervisor passes `usb-drd1` to inbox USBXHCI | **C** | Inbox USBXHCI + HID | J457 has no internal keyboard, so this is boot-critical. Map physical port ↔ drd. Upstream gives Windows 1 port; plan to keep the other port for the proxy during bring-up |
| 3b | USB PHY / CD3217 hot-plug companion | none for Windows | **D** | KMDF filter / ACPI device | Re-init PHY on plug events. Without it only devices present at boot work |
| 4 | Display (internal panel) | Mu GOP + Microsoft Basic Display over the hypervisor's virtual framebuffer, scanned out by DCP | **B/C** | Inbox MSBDD | **Revised 2026-11-30:** the 30-bpp iBoot buffer is used only by m1n1's console. The guest gets a 32-bpp virtual framebuffer that DCP scales to the panel. Proposed J457 guest size 2560×1440 (16:9, fits the existing slot); native 4480×2520 needs a relocated, larger region. DCP on J457 (DP855 bridge) is untested |
| 4b | Brightness / DCP | none | **D** | KMDF (DCP RTKit/EPIC) | Brightness lives in DCP. Later |
| 5 | Networking: Wi-Fi BCM4378 | NWOAS (no licence); OpenBSD `bwfm` (ISC) | **D** | WiFiCx (NetAdapterCx) | Needs PCIe bring-up (SMC GPIO 13 power, MSI design) + firmware blobs from macOS. Interim: **USB Wi-Fi/Ethernet dongle with ARM64 inbox driver** (e.g. USB CDC-NCM or Realtek RTL8153 class) |
| 6 | Bluetooth BCM4378 (PCIe transport) | NWOAS partial (no licence) | **D** | BT transport driver (KMDF) | Large job, after Wi-Fi |
| 7 | GPU acceleration (AGX G13G, 7-core) | paulsmir AppleAgx WDDM + Mesa UMD | **C** (staged) | WDDM KMD + D3D12 UMD | Assisted-mode only upstream; contract pinned to J313 ADT hash. Stages: framebuffer → enumeration → driver load → command submission → D3D |
| 8 | Headphone jack (CS42L83 on i2c1) | Asahi DT/Linux driver as protocol reference | **D** | ACX / PortCls + I²C + MCA/ADMAC | Lower risk than speakers |
| 8b | **Speakers (4× SSM3515, no V/I sense)** | none safe | **D** (blocked) | ACX | **Disabled on purpose.** Asahi keeps them off because there is no speaker protection. Driving them without it risks hardware damage |
| 8c | Microphones (PDM via AOP) | Asahi WIP | **D** | ACX + AOP RTKit | Later |
| 9 | Power management / sleep / thermal / fan | none | **D** | ACPI + KMDF (SMC) | Fan is SMC-managed autonomously, so it is not boot-critical |
| 10 | Camera (ISP + IMX364) | none | **D** | AVStream / camera driver | Lowest priority |
| — | Ethernet (BCM57762) | — | **E** | — | **Not fitted** on this unit (owner confirmed) |
| — | AppleInput (SPI keyboard/trackpad) | paulsmir | **E** | — | MacBook-only hardware |
| — | Battery / lid / keyboard backlight | — | **E** | — | Not present on iMac |

## Development order (Phase 6/7)

1. **Build the upstream checkpoint unmodified** (m1n1 + Mu for J313) on macOS to prove the toolchain (BUILD_ENVIRONMENT).
2. **J457 Mu platform package** (item 5). This is the single biggest missing piece.
3. **Hypervisor J457 adaptation** (item 2) as a minimal patch series.
4. Display format fix for the 30-bpp 4480×2520 panel (item 4).
5. USB port mapping + PHY companion (items 3/3b).
6. Only then: AppleAns native storage, Wi-Fi, GPU, audio (headphones), in that order.

Items 2–5 cannot be **validated** without running on the iMac, which needs the internal stub (owner-run, later).
Items 1–2 can be developed and compiled now.
