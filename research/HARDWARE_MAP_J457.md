# Hardware map: iMac21,2 / J457AP (M1 T8103, 2x USB-C, 7-core GPU)

What each block on our machine is, how Asahi Linux drives it, and what a native Windows 11 ARM64 driver would need.

Legend used throughout:
- **[V]** = verified fact, with a source given as a file path and line in a pinned checkout, or as a URL.
- **[I]** = inference or engineering judgement. Check it before relying on it.
- **[M]** = measured on our device (the ADT dump provided by the team). Not re-checked here.

## 0. Sources and pinned revisions

| Source | Commit / date | Local path (`upstream/`, git-ignored) |
|---|---|---|
| AsahiLinux/linux (branch `asahi`, sparse, depth 1) | `201be96df5654336bdcbe1da2103f193d7a0b940` (2026-11-16) | `upstream/linux` |
| AsahiLinux/m1n1 | `5d915bad073d11bac9b349a1796155b35ddaf4a5` (2026-11-26) | `upstream/m1n1` |
| AsahiLinux/docs (source of asahilinux.org/docs) | `91f1406b16b0cd0d2ff9c08d9f3cabc041b33e47` (2026-11-24) | `upstream/asahi-docs` |
| AsahiLinux/asahi-installer | `0259acb983e77b1499629c62f96cc690fb8aa9cd` (2026-11-24) | `upstream/asahi-installer` |
| AsahiLinux/speakersafetyd | `a87e6da5627150edd3ac45c622739c5998ebc3a1` (2026-10-28) | `upstream/speakersafetyd` |
| AsahiLinux/asahi-audio | `f8f20535c9af07fe92ec8fc5f11262fb6671d371` (2026-11-19) | `upstream/asahi-audio` |
| iFixit "iMac M1 24-Inch Full Chip ID" (guide 142907) | fetched 2026-11-30 | https://www.ifixit.com/Guide/iMac+M1+24-Inch+Full+Chip+ID/142907 |

Paths below are relative to `upstream/`. No cloned scripts were run.

---

## 1. Platform facts for J457

- **[V]** Linux DT: `linux/arch/arm64/boot/dts/apple/t8103-j457.dts` (152 lines). It includes `t8103.dtsi` and `t8103-jxxx.dtsi`, with `compatible = "apple,j457","apple,t8103"` and `chassis-type = "all-in-one"` (lines 12-18).
- **[V]** The Asahi device list maps iMac21,2 to J457AP / T8103: `asahi-docs/docs/hw/devices/device-list.md:16`.
- **[V]** The Asahi installer supports `j457ap` with a minimum macOS of 11.3, not expert-only (`asahi-installer/src/main.py`, `DEVICES` table). It installs stub OS firmware 12.3.1, 13.5 or 14.8.3 (same file, `IPSW(...)` list). `MIN_MACOS_VERSION = "13.5"` (main.py:21).
- **[V]** The CPU enable method is `spin-table`, with `cpu-release-addr` filled in by the loader (`t8103.dtsi:67-110`, `m1n1/src/kboot.c:620`). There is no PSCI node, because Apple Silicon has no EL3/TrustZone.
- **[V]** Timers are wired to FIQ, not to an interrupt controller: `t8103.dtsi` `timer { interrupts = <AIC_FIQ ...> }` (about line 368), and `asahi-docs/docs/hw/soc/aic.md:71-73`.

### Asahi feature-support status, iMac (2021) column
Source: `asahi-docs/docs/platform/feature-support/m1.md:62-86` [V]. The page does not split J456 from J457.

| Feature | iMac M1 status | Note for J457 |
|---|---|---|
| Installer / Devicetree | yes / 5.17 | |
| Main display | 5.17 (simple-framebuffer from iBoot/m1n1) | internal 4.5K panel |
| Brightness | linux-asahi | through the DCP firmware, not PWM |
| WiFi / Bluetooth | 6.1 / 6.2 | BCM4378, board-type `apple,santorini` |
| 3.5 mm jack | linux-asahi | CS42L83 on i2c1 |
| **Speakers** | **TBA** | disabled by the driver (§4.10) |
| 1 Gbps Ethernet | 5.17 | BCM57762 on PCIe port 2 (§4.7) |
| **Microphones** | **WIP** | `apple,no-beamforming` gates them off (§4.10) |
| Webcam | linux-asahi | ISP + IMX364 |
| TouchID | TBA | iMac Magic Keyboard over BT. Not on the SoC |
| SoC-wide: DCP linux-asahi; GPU linux-asahi; NVMe 5.19; PCIe 5.16; USB2/3 on TB ports 7.0; Thunderbolt base linux-asahi; DP-alt **WIP**; SMC 6.18; SPMI 6.16; RTC 7.0; SEP WIP | | |

The J456 (4-port) and J457 (2-port) DTs are almost identical. `diff t8103-j457.dts t8103-j456.dts` shows only: panel compatible, BT/WiFi board-type (`santorini` vs `capri`), the extra `hpm2/hpm3` CD321x on i2c0, port01 enabled with DART1 on J456, the Ethernet bus number (2 vs 3), USB-C labels and audio names [V]. So the "works on iMac" column applies to us, except for anything tied to port01 or to the extra USB-C ports.

---

## 2. Summary table (per block)

Columns: Linux driver and path · rough Linux size · firmware · reuse of iBoot/m1n1 state · Windows driver model · difficulty (1 = trivial, 5 = research project).

| # | Block (ADT / DT compatible) | Linux driver (path in `linux/`) | LoC [V] | Firmware and where it comes from | Can reuse iBoot/m1n1 state? | Windows driver model needed | Difficulty |
|---|---|---|---|---|---|---|---|
| 1 | **AIC** `aic,1` / `apple,t8103-aic` | `drivers/irqchip/irq-apple-aic.c` | 1136 | none | n/a | **No inbox support.** Windows needs a GIC (MADT GICC/GICD). Options: an EL2 shim that emulates a GICv3 distributor and uses M1's GICv3 virtual CPU interface (ICH_*) [I], or a patched HAL (not possible on retail Windows) | 5 (gating) |
| 2 | **Timers** (ARM generic timer, delivered as FIQ) | handled in the AIC driver (`aic_handle_fiq`) | - | none | CNTFRQ is set by iBoot [I] | Windows expects GTDT timer PPIs on the GIC. Needs the same EL2 shim (FIQ to virtual IRQ) [I] | 5 (gating) |
| 3 | **SMP / power** (spin-table, no PSCI) | `arch/arm64` spin-table; m1n1 `src/smp.c` | - | none | m1n1 parks the secondaries | Windows needs PSCI (CPU_ON, SYSTEM_OFF/RESET) or the ACPI parking protocol. Shim must implement PSCI over HVC/SMC [I] | 4 |
| 4 | **DART** x23 `dart,t8020` / `apple,t8103-dart` | `drivers/iommu/apple-dart.c`, `io-pgtable-dart.c` | 1787 | none | display DART is **locked** by iBoot (must keep its TTBR) | Either leave DARTs in bypass where `DART_PARAMS2` allows it, or write a per-device DMA-remapping helper. Windows DMA uses 4 KB pages and DART uses 16 KB, a mismatch [V/I] | 3-4 |
| 5 | **ANS2 NVMe** `apple,t8103-nvme-ans2` + **SART** + ASC mailbox | `drivers/nvme/host/apple.c`, `drivers/soc/apple/sart.c`, `rtkit.c` | 1831 + 383 + 989 | ANS RTKit firmware: **already loaded and running from iBoot** (OS-paired fw). Nothing to extract | yes: iBoot boots ANS (iBoot reads the disk). m1n1 shuts NVMe down cleanly before handoff | **Storport miniport** (boot-start), platform/ACPI-enumerated, not PCI. Also needs an RTKit+mailbox library | 4 |
| 6 | **PCIe** `apcie,t8103` / `apple,t8103-pcie` | `drivers/pci/controller/pcie-apple.c` | 1012 | none | **yes**: m1n1 `pcie_init()` applies ADT tunables and brings up the PHY/refclk (`kboot.c:3080`) | Inbox `pci.sys` works with ECAM described in ACPI MCFG once links are up. MSI goes to AIC (needs the shim to translate to GIC LPIs/SPIs). Per-port PERST/link bring-up in firmware [I] | 3 |
| 7 | **Ethernet BCM57762** (lan0 placeholder "bcm5701", port02) | `drivers/net/ethernet/broadcom/tg3.c` | (large) | none for 57762 (tg3 only loads fw for 57766) [V tg3.c:221,3856] | MAC address from ADT `/chosen` (m1n1 `dt_set_mac_addresses`) | **NDIS miniport**. Broadcom ships x64 NDIS drivers. **No ARM64 build found** [I, web search negative] | 3 (port tg3) |
| 8 | **WLAN BCM4378** `wlan-pcie,bcm4378` (port00) | `drivers/net/wireless/broadcom/brcm80211/brcmfmac/` | (large) | `brcm/brcmfmac4378b?-pcie.apple,santorini-<module>-<vendor>-<ver>.{bin,txt,clm_blob,txcap_blob}`, extracted from the macOS recovery image by the installer. Per-unit `wifi-calibration-msf` and antenna SKU come from the ADT | power-on needs SMC GPIO 13 (`pwren-gpios`) before it enumerates | **WDI (WLAN Device Driver Interface) miniport** (WDF+NDIS). Nothing exists for ARM64. Huge job | 5 |
| 9 | **Bluetooth BCM4378** `bluetooth,n88` (port00 fn1) | `drivers/bluetooth/hci_bcm4377.c` | 2565 | `brcm/brcmbt4378<stepping>-apple,santorini*.bin` + `.ptb` from macOS | same PCIe power as WLAN | KMDF **Bluetooth extensible-transport (BthX) bus driver**. PCIe ring transport, custom | 4 |
| 10 | **DCP** (internal panel) `disp0,t8103`+`dcp` / `apple,t8103-dcp` | `drivers/gpu/drm/apple/` (dcp.c, iomfb*.c, afk.c, ...) | ~9.9k | DCP RTKit fw: **iBoot loads it and re-bootstraps DCP** (OS-paired). ABI depends on the stub version (12.3 / 13.5 / 14.7) | **yes**: iBoot leaves a lit framebuffer. m1n1 keeps or reconfigures it through the DCP "iboot" endpoint | Phase 1: GOP/simple framebuffer, then **BasicDisplay** (watch the 30-bit pixel format). Phase 2: **WDDM display-only (KMDD)** driver talking IOMFB RPC to DCP | 2 (fb) / 5 (full) |
| 11 | **DCPext + display-crossbar + ATC DP** `dispext0`, `display-crossbar,t8103` | same drm/apple + `drivers/phy/apple/atc.c`, `dptx.c` | - | DCPext fw is also OS-paired | no (starts powered down) | Part of the WDDM driver. DP-alt is **WIP even on Linux** | 5 |
| 12 | **AGX GPU** G13G `gpu,t8103` / `apple,agx-t8103` | `drivers/gpu/drm/asahi/` (Rust) + Mesa userspace | ~20.6k Rust | AGX fw: OS-paired, **loaded by iBoot but not started**. Driver supports fw 12.3 and 13.5 only | no (OS starts it) | **Full WDDM (KMD + UMD D3D12/Vulkan)**. Research-scale | 5 |
| 13 | **USB-C x2**: DWC3 `usb-drd,t8103` + **ATC PHY** `atc-phy,t8103` + **CD3217** `usbc,cd3217` (TIPD) | `drivers/usb/dwc3/dwc3-apple.c`, `drivers/phy/apple/atc.c`, `drivers/usb/typec/tipd/` | 523 + 2552 + 2030 | none (ATC tunables from ADT, copied by m1n1 `kboot_setup_atc`) | partially: m1n1 `usb_init()` + tunables | DWC3 host is **xHCI**, so inbox **USBXHCI** can drive it, **plus** a KMDF companion/filter for the PHY and TIPD (UCM-UCSI-like **UcmCx** client) to redo PHY/DWC3 reset on each attach [I] | 3-4 |
| 14 | **USB4/TB** (ACIO, NHI) | `drivers/thunderbolt/nhi.c` + Asahi ACIO | - | none | no | Windows USB4 host router (`Usb4HostRouter.sys`) expects a PCIe NHI. Apple's is a platform device [I] | 5, skip |
| 15 | **SMC** `smc-pmu` / `apple,t8103-smc` | `drivers/mfd/macsmc.c` + `gpio-macsmc.c`, `macsmc-reboot.c`, `macsmc-hwmon.c`, `rtc-macsmc.c`, `macsmc-input.c` | 507 + ~1.5k | SMC RTKit fw from system NOR. Running | yes (always running) | **KMDF** core driver + GpioClx client (WLAN power) + HID (power button) + ACPI TAD/RTC + thermal | 3 |
| 16 | **SPMI** `spmi` + PMU **sera** (nvmem: RTC offset, boot flags) | `drivers/spmi/spmi-apple-controller.c`, `drivers/nvmem/apple-spmi-nvmem.c` | small | none | yes | KMDF. Needed for RTC offset and clean-shutdown flags | 2 |
| 17 | **PMGR** `pmgr1,t8103` (power domains) | `drivers/pmdomain/apple/pmgr-pwrstate.c` | small | none | iBoot/m1n1 leave the boot devices on | ACPI `_PS0/_PS3` AML on an OperationRegion, or a **PEP** [I] | 2-3 |
| 18 | **GPIO/pinctrl** `gpio,t8101` / `apple,t8103-pinctrl` (AP, AOP, NUB, SMC) | `drivers/pinctrl/pinctrl-apple-gpio.c` | small | none | yes | **GpioClx** client driver | 2 |
| 19 | **I2C** `i2c,t8101` (PASemi-derived) | `drivers/i2c/busses/i2c-pasemi-*.c` | small | none | yes | **SpbCx** controller driver | 2 |
| 20 | **SPI** + **NOR** `nvram,nor` | `drivers/spi/spi-apple.c`, `spi1-nvram.dtsi` | small | none | yes | SpbCx controller. UEFI variables via m1n1/U-Boot only [I] | 2 |
| 21 | **Audio**: MCA `mca,t8103` + NCO + ADMAC + CS42L83 (jack) + 4x SSM3515 (speakers) | `sound/soc/apple/mca.c`, `macaudio.c`, `drivers/dma/apple-admac.c`, `sound/soc/codecs/cs42l83-i2c.c`/`cs42l42.c`, `ssm3515.c` | 1351 + 1744 + 985 | none | no | **ACX** (Audio Class eXtension) driver + a speaker-safety solution | 4 |
| 22 | **Mics** `audio-aop-pdm2` via **AOP** | `drivers/soc/apple/aop.rs`, `sound/soc/apple/aop_audio.rs` | 1023 (audio) | AOP fw is OS-paired and running | yes (iBoot boots AOP) | ACX capture endpoint over AOP/EPIC. Needs beamforming DSP | 4 |
| 23 | **ISP camera** `isp,t8103` + IMX364 | `drivers/media/platform/apple/isp/` | ~4k | ISP RTKit fw (OS-paired, reserved by m1n1). Sensor setfiles `apple/isp_8720_01XX.dat`-style from `appleh13camerad` | no | **AVStream / camera MF** driver (KS minidriver) | 5 |
| 24 | **WDT** `wdt,t8101` | `drivers/watchdog/apple_wdt.c` | small | none | **must be fed or disabled**: m1n1 is entered with the WDT armed | ACPI **WDAT** table (simple registers) [I]. Also usable for reboot | 1 |
| 25 | **UART** s5l (serial0/2) | `drivers/tty/serial/samsung_tty.c` (not in sparse checkout) | - | none | yes | SerCx2 driver. KD over this UART needs a custom KD extension [I] | 2 |
| 26 | **SEP**, **NFC**, **AVD**, **ANE** | `sep.rs`, -, `media/platform/apple/avd`, out-of-tree | - | OS-paired | - | not needed for bring-up | skip |

LoC counts are `wc -l` on the pinned tree.

---

## 3. Boot and firmware environment (applies to every block)

1. **[V] Firmware layering.** iBoot1 loads system-global firmware from NOR (SMC and others). iBoot2 loads the **OS-paired firmware** (DCP, AGX, ANS, AOP, ISP, ...) from the stub-macOS Preboot volume, "loads and locks some of that firmware, re-bootstraps display coprocessor", then jumps to the OS kernel, which for us is m1n1 (`asahi-docs/docs/platform/introduction.md:104-130`).
   - So the RTKit firmware for ANS, DCP, SMC, AOP and ISP is already **in memory when Windows boots**. Nothing needs extracting.
   - That firmware ABI has "no stability guarantees" across macOS versions (same file:104). Any Windows driver must target one stub version. Asahi supports **12.3 and 13.5** for AGX (`drm/asahi/driver.rs:183-195`) and **12.3 / 13.5 / 14.7** for DCP (`drm/apple/dcp.c:581-677, 960-973`).
   - **Recommendation [I]:** pin our Windows boot container's stub OS to the version the Asahi installer uses (13.5). That lets us reuse Asahi's struct layouts directly.
2. **[V] Blobs that are *not* preloaded** and must be extracted from macOS (the Asahi installer does this in `src/stub.py:446-482` and `asahi_firmware/*.py`):
   - Broadcom WiFi: `recovery/usr/share/firmware/wifi`
   - Broadcom BT: `.../bluetooth`
   - ISP setfiles: from `/usr/sbin/appleh13camerad`
   - ALS calibration: from FactoryData
   - ASMedia xHCI firmware: from the kernelcache. This is for J274 and J456 only. **J457 has no ASM3142.**

   They are packaged as `vendorfw/firmware.cpio` on the ESP (`asahi-docs/docs/platform/open-os-interop.md:131-176`). A Windows build would ship them as INF-copied files, extracted on-device. They are not redistributable.
3. **[V] m1n1 does real hardware init** before the next stage, in `kboot_boot` (`m1n1/src/kboot.c:3073-3082`):
   - `mcc_enable_cache()`, `tunables_apply_static()`, `clk_init()`
   - `usb_init()`, `pcie_init()`, `dapf_init_all()`
   - SMP WFE mode.

   It also builds the FDT from the ADT (`kboot.c:2986-3040`): MAC addresses, WiFi cal blob and antenna SKU, BT cal, ATC/ACIO/PCIe tunables, display carveouts with **DART locking**, GPU power tables, NVRAM, ISP firmware reservation, PMGR.

   Before vectoring onward it shuts down NVMe, the USB iodev and the display (sleeps DCP only if external) (`m1n1/src/main.c:198-210`).

   **[I]** The cheapest Windows path is m1n1 → U-Boot (UEFI) or a custom UEFI → Windows bootmgr. A UEFI layer must translate the FDT into **ACPI** tables (MADT/GTDT/MCFG/DSDT/DBG2/WDAT), because Windows ARM64 does not consume a DT. Asahi already uses U-Boot's UEFI to boot GRUB (`asahi-docs/docs/sw/u-boot.md:15-21`).
4. **[V] Watchdog.** "The initial macho (usually m1n1) is booted with the watchdog timer enabled". The registers are at `0x23d2b0000` (+0x10 count, +0x14 compare, +0x1c ctrl; write 0 to disable, 4 to enable) (`asahi-docs/docs/hw/soc/wdt.md`).
5. **[V] Framebuffer format is 30-bit.** m1n1 sets surfaces as `FMT_w30r` (`m1n1/src/display.c:381`) and exports the FB as `x2r10g10b10` when depth is 30 (`m1n1/src/kboot.c:218-236`).
   - **[I] Risk:** Windows BasicDisplay and the GOP consumer expect 32-bpp 8:8:8:8 BGRX. The UEFI layer must describe the FB with a PixelBitMask, or ask DCP (through the iboot endpoint) for an 8-bpc mode. Check what Asahi U-Boot's `simplefb` exposes, and whether bootmgr accepts a 10-bit GOP mask.

---

## 4. Per-block detail

### 4.1 AIC (Apple Interrupt Controller), the biggest blocker for Windows
- **[V] Hardware** (`linux/drivers/irqchip/irq-apple-aic.c:10-43`; `asahi-docs/docs/hw/soc/aic.md`):
  - 896 level-triggered HW IRQs, one mask bit each, per-IRQ CPU target, auto-mask on ack.
  - Single per-CPU event register (`IRQ_REASON` at 0x2004).
  - 2 HW IPIs (self/other).
  - Register blocks: SW_GEN_SET/CLR at 0x4000/0x4080, MASK_SET/CLR at 0x4100/0x4180, IPI send/ack/mask at 0x2008/0x200c/0x2024/0x2028.
- **[V] FIQ path.** Fast IPIs, all four architected timers (HV/guest x phys/virt) and the CPU/uncore PMCs arrive as **FIQ**. There is no FIQ status register, so the handler polls each source (`irq-apple-aic.c:557-604`). Only the guest timers have real mask bits (`VM_TMR_FIQ_ENA_EL2`). The timer FIQs are masked through `CNTx_CTL.IMASK`.
- **[V] M1 specifics.** `apple,t8103-aic` uses `aic1_local_fipi_info`, with fast IPI and local fast IPI enabled. These are IPIs through IMP-DEF sysregs `S3_5_C15_C0_0/1` (`IPI_RR_LOCAL/GLOBAL`) and `IPI_SR_EL1` (`irq-apple-aic.c:171-192, 281-312`).
- **[V] M1 implements the GICv3 *virtual* CPU interface** (ICH_HCR_EL2, ICH_MISR_EL2, list registers). AIC reports it to KVM with `no_maint_irq_mask` and `no_hw_deactivation` (`irq-apple-aic.c:423-440, 922-925, 1117`). There is no GIC distributor or redistributor.
- **Windows impact [I]:**
  - Retail Windows ARM64 requires a GICv2/v3 (MADT GICC/GICD, GTDT with PPI timer GSIVs) and PSCI. It has no AIC HAL extension, and Microsoft-signed HAL extensions cannot be added by third parties.
  - Realistic option: a resident **EL2 shim**. This is how the m1n1 hypervisor already runs macOS/Linux as guests (`asahi-docs/docs/sw/m1n1-hypervisor.md`). The shim would:
    - (a) run Windows at EL1 with HCR_EL2.IMO/FMO set;
    - (b) take AIC IRQs and timer FIQs at EL2 and inject them as virtual interrupts through ICH list registers, so Windows' `ICC_*` sysreg accesses hit the virtual CPU interface;
    - (c) emulate GICD/GICR MMIO (trap and emulate, like KVM's vgic);
    - (d) implement PSCI via HVC/SMC traps.
  - Caveat: `no_hw_deactivation` means the shim must handle EOI for HW-backed interrupts in software (maintenance or trap). That costs latency but has precedent in KVM on M1.
  - M1 is VHE-only (no nVHE), so the shim must be VHE-style [I].
- **Reusable state:** none. AIC must be programmed by whoever owns EL2.

### 4.2 DART IOMMU (x23)
- **[V]** `apple,t8103-dart` = DART_T8020 layout: TCR, TTBR at 0x200 (4 TTBRs per stream), 16 streams, OAS 36 (`apple-dart.c:1604-1630`). Page size and bypass support are read at runtime from `DART_PARAMS1/2` (`apple-dart.c:1494-1498`).
- **[V]** If the DART page size is larger than the kernel's PAGE_SIZE (16 KB vs a 4 KB kernel), Linux forces an **identity (bypass) domain** (`apple-dart.c:1290-1300`) and refuses paging domains (`apple-dart.c:785-786`). **Windows always uses 4 KB pages**, so we are in the same situation as a 4 KB Linux kernel.
- **[V]** Display DARTs are **locked** by iBoot. The `display-subsystem` node comment reads "disp_dart0 must be 1st since it is locked". m1n1 calls `dart_lock_adt("/arm-io/dart-disp0")` and carves out the existing mappings (`t8103.dtsi:686-692`; `m1n1/src/kboot.c:2176`).
- **[I]** Bypass support per DART (PCIe, USB, DCP, ISP, ...) must be **measured on our unit** by reading `DART_PARAMS2` bit `BYPASS_SUPPORT` for each of the 23 instances. The m1n1 proxy can do this.
  - Any device whose DART cannot bypass needs a Windows driver that manages its own 16 KB-granular page tables. That is fine inside a custom function driver, since we own the DMA API. It is not fine for inbox drivers (USBXHCI, pci.sys children) unless bypass works or the UEFI layer pre-builds identity mappings.
  - Windows' DMA remapping (IORT/SMMU) model does not apply. Do not expose DART as an IOMMU in IORT.
- **Windows model:** none as a standalone driver. Fold it into each function driver, plus firmware-time setup (identity map or bypass) for inbox-driven devices.

### 4.3 ANS2 NVMe (+ SART + RTKit), why stock `stornvme` cannot drive it
- **[V] Hardware differences** (`linux/drivers/nvme/host/apple.c:13-150`):
  - It is **not a PCI device**. It is a platform MMIO block (`reg-names = "nvme","ans"`, `t8103.dtsi:1574-1590`) with power domains `ps_ans2` + `ps_apcie_st` and a reset. So there is no PCI config space and no BARs for `stornvme`'s PnP binding.
  - **"Linear SQ"**: the submission queue is an array **indexed by command tag**. Commands are started by writing the tag to a doorbell (`APPLE_ANS_LINEAR_SQ_CTRL 0x24908`, ASQ/IOSQ doorbells at 0x2490c/0x24910), not by advancing a tail.
  - The **NVMMU** (embedded IOMMU) must have a TCB per tag, programmed before every command (`NUM_TCBS 0x28100`, `ASQ/IOSQ_TCB_BASE 0x28108/0x28110`, `TCB_INVAL 0x28118`). The TCB struct is at lines 108-125.
  - Admin and IO queues share a single tag space of at most 64 tags. There is one admin queue (depth 2), one IO queue, a single shared interrupt, and no AEN (lines 41-54, 127-134).
  - `MAX_PEND_CMDS_CTRL 0x1210` must be programmed on t8103. Boot status at 0x1300 should read `0xde71ce55`.
  - The controller is driven by an **RTKit coprocessor** (ASC). The CPU-control register is at 0x44 bit 4. The driver must wake or boot RTKit and serve its shared-memory buffer requests. Those buffers must be allow-listed in the **SART** (`apple_sart_add_allowed_region`, apple.c:273-305). Apple vendor admin commands (opcode 0xD8) also need SART entries.
- **[V] m1n1 has a compact reference implementation** (`m1n1/src/nvme.c`, about 550 lines, t8103 path uses reg[3], `nvme_init` at line 303). It is usable as a spec for a UEFI driver and a Windows miniport.
- **[V]** iBoot itself reads the SSD, so ANS firmware is loaded and the coprocessor has been running. m1n1 performs `nvme_shutdown()` before handing off (`m1n1/src/main.c:200`). The Linux driver handles both "CPU running" (wake) and "stopped" (soft reset + boot) states (`apple.c:1080-1145`).
- **[M]** Model "Apple Fabric", Toshiba/Kioxia NAND, ANS fw 591.40.3.
- **Windows model [I]:**
  - A **Storport miniport** (physical, ACPI-enumerated `_HID`, boot-start). It translates SCSI to NVMe internally, the way `stornvme` does, but with linear-SQ, TCB and RTKit/SART handling.
  - It must be injected into WinPE/boot media.
  - The UEFI layer also needs a BlockIo driver, so bootmgr can load winload from NVMe. U-Boot already has an Apple NVMe driver [I: per u-boot.md "ls nvme 0:4"].
- **Difficulty:** 4. Protocol is fully documented by two open implementations. The risk is Storport plumbing plus RTKit.

### 4.4 RTKit / ASC mailbox (shared by ANS, DCP, SMC, AOP, ISP, AGX)
- **[V]**
  - Mailbox at +0x8000. Send with two 64-bit writes to +0x8800/+0x8808. Receive by reading +0x8830/+0x8838. Status at +0x8110/+0x8114. Four AIC IRQs per mailbox (`asahi-docs/docs/hw/soc/asc.md:54-68`).
  - RTKit protocol: management endpoint with HELLO (versions 11-12 supported), EPMAP, STARTEP, power-state messages, then crashlog/syslog/ioreport/oslog endpoints and buffer requests (IOVA + size). App endpoints start at 0x20 (`linux/drivers/soc/apple/rtkit.c:9-75`, `rtkit-internal.h:22-23`).
- **Windows [I]:** write once as a **static KMDF library** shared by all coprocessor drivers. About 1k lines.

### 4.5 PCIe controller (apcie)
- **[V]**
  - ECAM-compliant once initialised (`pcie-apple.c:5`, `pci_ecam_ops` at line 919).
  - 3 ports. Config space at 0x6_9000_0000, ranges 0x6_A000_0000 (64-bit pref) and 0x6_C000_0000 (32-bit) (`t8103.dtsi:1916-1989`).
  - MSIs are routed to AIC IRQs 704..735 (`msi-ranges`). Each port has its own INTx interrupt-controller.
  - The RID→SID table (`PORT_RID2SID 0x828`, 64 entries) must map each endpoint to a DART stream.
- **[V] Port bring-up sequence** (`pcie-apple.c:557-640`):
  1. Enable APPCLK.
  2. Assert PERST# (GPIO).
  3. Raise PWREN.
  4. Request and ack refclk on the PHY lanes.
  5. Wait 100 ms when powered, or 100 µs otherwise.
  6. Set `PORT_PERST_OFF` and deassert the PERST# GPIO.
  7. Wait 100 ms.
  8. Poll `PORT_STATUS_READY`.
  9. Start LTSSM.
- **[V] J457 ports** (`t8103-jxxx.dtsi:284-301`, `t8103-j457.dts:39-85`):
  - **port00** (PERST GPIO AP 152, **PWREN = SMC GPIO 13**): BCM4378 WiFi (fn0, `pci14e4,4425`) and BT (fn1, `pci14e4,5f69`), bus 1.
  - **port01**: **disabled on J457**. The iommu-map is rewritten to skip DART1. On J456 this port hosts the ASM3142 xHCI for the 2 extra USB-C ports [V iFixit step 5 lists ASM3142 on the 4-port interconnect board; I that J457 lacks it].
  - **port02** (PERST GPIO AP 33): Ethernet BCM57762 at bus 2 (`reg = <0x20000 ...>`).
- **[V]** The SMC GPIO `gP0d` "controls the WiFi/BT chips. Without enabling this, the PCI devices for WiFi and BT don't show up" (`asahi-docs/docs/hw/soc/smc.md`).
- **[V]** m1n1 `pcie_init()` applies `apcie-axi2af/common/phy/phy-ip-pll/auspma` tunables and enables PHY clocks (`m1n1/src/pcie.c:261-548`). `dt_set_pcie_tunables` passes per-port tunables to the OS.
- **Windows [I]:**
  - In firmware (UEFI layer): do the full root-complex and port bring-up, including the SMC GPIO for WLAN power, before `ExitBootServices`. Then expose a standard **MCFG/ECAM** host bridge in ACPI so inbox `pci.sys` enumerates.
  - MSI: Windows programs MSI address/data assuming a GIC ITS/v2m frame. The shim must present a GICv2m-style MSI frame whose doorbell target matches what Apple's port MSI logic expects (`PORT_MSIADDR`), and translate to AIC 704+n. This needs a design spike.
  - Hot-reset and power-off of port00 (airplane mode) requires an SMC driver.

### 4.6 SMC (System Management Controller)
- **[V]** RTKit coprocessor with SRAM key buffer (`t8103.dtsi:1236-1266`). Sub-functions:
  - GPIO (`apple,smc-gpio`; pin 13 = WLAN/BT power)
  - reboot/shutdown, with nvmem cells `shutdown_flag`, `boot_stage`, `boot_error_count`, `panic_count`, `pm_setting` on the SPMI PMU
  - hwmon
  - RTC (`rtc_offset` in SPMI nvmem)
  - input (power button: `macsmc-input.c`)

  Key format: 4-char keys with types (flt, ui8..ui64, flag, ...). `gP0d`/`gP??` are GPIOs (`asahi-docs/docs/hw/soc/smc.md`). hwmon-common keys used on all M1 machines: PSTR, PDTR, PMVR, TH0x, VD0R, ID0R (`hwmon-common.dtsi`).
- **[V]** J457 includes **no fan hwmon** (unlike J293 `hwmon-fan.dtsi`) and **no laptop hwmon or battery**. The SMC firmware controls fans autonomously. iFixit shows a TI DRV10975 BLDC driver [V iFixit step 11]. [I] The 2-port/7-core iMac has a single fan. Verify in macOS: `ioreg`/SMC key `FNum`.
- **Windows [I]:** KMDF SMC driver exposing:
  - a GpioClx bank (WLAN power)
  - power-button HID (`System Control` usage) or ACPI power-button notify
  - an ACPI TAD-equivalent for RTC, or UEFI GetTime/SetTime implemented in the UEFI runtime layer
  - optional thermal zone

  Shutdown and reboot must go through **UEFI ResetSystem / PSCI in the shim**. Both end up writing SMC/PMU keys or the WDT.

### 4.7 Ethernet (BCM57762)
- **[V]** J457 DT declares `ethernet0` on **port02**, bus 2, with `local-mac-address` filled by the loader (`t8103-j457.dts:73-85`). Asahi lists 1 Gbps Ethernet on iMac as mainline 5.17. Linux uses `tg3` (PCI ID `TG3PCI_DEVICE_TIGON3_57762`, tg3.c:338). No firmware is loaded for 57762 (only 57766 loads `tigon/tg357766.bin`).
- **[V]** The iFixit chip ID shows a Broadcom BCM57762 on the logic board (step 3). The guide does not name the variant. **[I]** The 8-core SoC and the ASM3142 on the interconnect board suggest it was a 4-port J456.
- **[M]** The ADT has `lan0` "bcm5701 placeholder" on apcie port 2. That is consistent with the DT.
- **[I]** On the 2-port model, Gigabit Ethernet in the power adapter was a configure-to-order option. Check whether the controller actually enumerates on our unit by looking for a `14e4:1682`-class device on bus 2 under Linux or the m1n1 proxy, or `system_profiler SPEthernetDataType` in macOS.
- **Windows [I]:** NDIS 6.x miniport. Broadcom's NetXtreme (b57nd60a) driver is x86/x64 only, and no ARM64 build was found. Porting `tg3` logic to NDIS is a moderate, well-understood job. A USB-C Ethernet dongle (inbox `UsbNcm`/vendor ARM64 drivers) is the pragmatic fallback once USB works.

### 4.8 WLAN / BT (BCM4378, module "santorini")
- **[V]** `brcm,board-type = "apple,santorini"` for both (`t8103-j457.dts:47-53`). J313 uses "shikoku", J456 "capri".
- **[V]** m1n1 copies the per-unit `wifi-antenna-sku-info` and `wifi-calibration-msf` from ADT `/arm-io/wlan` into the DT (`m1n1/src/kboot.c:1016-1070`). It also copies BT calibration (`dt_set_bluetooth_cal`).
- **[V]** brcmfmac Apple-specific handling:
  - reads OTP for module/vendor/version to build the firmware name (`pcie.c:2274-2356`)
  - downloads a 256-byte random seed (magic `0xfeedc0de`) before boot (`pcie.c:1912-1972`)
  - chip 4378 rev B1 → `brcmfmac4378b1-pcie`, rev B3 → `b3` (`pcie.c:71-72,114-115`)
- **[V]** Installer naming: `brcm/brcmfmac{chip}{rev}-pcie.apple,{board}-{module}-{vendor}-{version}.{bin|txt|clm_blob|txcap_blob}` (`asahi_firmware/wifi.py:119-131`) and `brcm/brcmbt{chip}{stepping}-{board_type}.{bin,ptb}` (`asahi_firmware/bluetooth.py:109-121`). The source is the macOS recovery ramdisk (`src/stub.py:446-456`).
- **[V]** BT is a **PCIe** function with a custom ring protocol (`hci_bcm4377.c`, chip enum 4377/4378/4387, device ID 0x5f69). It is not UART/USB.
- **Windows [I]:**
  - No Broadcom ARM64 FullMAC driver exists. Boot Camp drivers were x64 and for other chips. Apple's NVRAM/OTP/cal scheme is non-standard.
  - WLAN needs a **WDI** miniport over the brcmfmac FullMAC (firmware-offloaded) protocol (msgbuf rings). That is a very large job.
  - BT needs a KMDF bus driver implementing the Bluetooth extensible transport DDI (`IOCTL_BTHX_*`) over the 4377-style rings.
  - Fallback: USB WiFi/BT dongles with ARM64 drivers.

### 4.9 DCP display (internal panel) and the DP855 question
- **[V] Panel.** `apple,panel-j457`, 522 x 294 mm, max brightness 525 nits (`t8103-j457.dts:25-32`).
  - Brightness is via DCP (`drivers/gpu/drm/apple/dcp_backlight.c`). There is no PWM backlight node on any M1 iMac or Air DT. On J313 `fpwm1` drives only the *keyboard* backlight.
- **[V] DP855.** iFixit identifies "Parade Technologies DP855A: DisplayPort timing controller" on the iMac display board (guide 142907 step 8).
  - **[I]** On J457 the DCP drives the panel over an (e)DP link to this **TCON**, which drives the 4480x2520 panel through the level shifter and gamma buffer (SW50024, BUF18830).
  - The OS never talks to DP855 directly. DCP firmware owns link training and power sequencing.
  - Linux has no driver or DT node for it (`grep -ri dp855` over the linux/m1n1 trees: no hits).
  - So the ADT `parade,DP855` node is informational for us.
- **[V] DCP protocol** (`drivers/gpu/drm/apple/`):
  - RTKit endpoints: SYSTEM 0x20, TEST 0x21, DCP_EXPERT 0x22, DISP0 0x23, DPAVSERV 0x28, AV 0x29, DPTX 0x2a, HDCP 0x2b, REMOTE_ALLOC 0x2d, **IOMFB 0x37** (`dcp-internal.h:33-42`).
  - IOMFB is a marshalled RPC over shared memory, version-specific (`iomfb_v12_3.c / v13_3.c / v14_7.c`). Other endpoints use **AFK/EPIC** (`afk.c`, `epic/`).
  - Linux attaches to the already-running DCP with `apple_rtkit_wake` (`dcp.c:1083-1088`).
- **[V] What m1n1 does** (`m1n1/src/display.c:616-672`):
  - Keeps the iBoot-initialised internal framebuffer ("Display is already initialized").
  - Reconfigures through the DCP **iBoot endpoint** (`dcp_iboot.c`: set_power, get_hpd, get_timing_modes, get_color_modes, set_mode, set_surface) in these cases: a dummy 640x1136 FB, an external display, the non-retina "Sonoma bug", or on t8103 with Sequoia+ system firmware and an older OS firmware (power cycle).
  - The framebuffer is **x2r10g10b10** (§3.5).
- **[V] M1 routing:** `dcp` drives the internal panel or HDMI. `dcpext` drives USB-C (`asahi-docs/docs/hw/soc/display-controllers.md:18-23`). J457 has no HDMI, so external displays come only through `dcpext` + ATC DP-alt or USB4 DP tunnel. That path is WIP on Linux.
- **Windows [I]:**
  - **Phase 1:** framebuffer from the UEFI GOP + inbox BasicDisplay. This gives an internal panel at native resolution with no driver work, if the 10-bit format issue is solved.
  - **Phase 2:** WDDM display-only driver (KMDD) speaking IOMFB swap and modeset plus brightness.
  - **Phase 3:** external displays (dcpext + dptx + ATC PHY), very hard.

### 4.10 Audio (MCA + NCO + ADMAC + CS42L83 + 4x SSM3515 + AOP mics)
- **[V] Jack.** CS42L83 at i2c1 addr 0x48, reset on NUB GPIO 11, IRQ AP GPIO 183. Sound link "Headphone Jack" uses `mca` cluster 2 (`t8103-j457.dts:87-142`).
  - J313 puts the jack codec on i2c3 (`t8103-j313.dts:110-131`).
- **[V] Speakers are not described in the J457 DT at all.** Only the jack link exists. `macaudio.c` lists J456/J457 as `AMP_SSM3515`, `SPKR_1W1T` ("2x 1W+1T"), gain 9 "TODO: gain??", with **`enable_speakers = false`** (`macaudio.c:1579-1581, 1631-1633`).
  - The probe refuses speaker links unless `please_blow_up_my_speakers` is set ("driver can't assure safety on this model", `macaudio.c:605-607`).
  - SSM3515 has **no V/I sense** feedback to the SoC (`macaudio.c:609-610`: `has_sense` only for non-SSM3515).
  - `speakersafetyd/conf/apple/j457.conf` exists but is marked "NO VISENSE! TODO". It models 8 channels with 4 speakers in two groups:
    - group 0 (A_ch2/ch3): z=7.0 Ω, t_limit 120 °C, tau_magnet 391 s
    - group 1 (B_ch0/ch1): z=5.5 Ω, headroom 40 °C
  - There are no FIR/DSP profiles for J457 in asahi-audio (`asahi-audio/firs/` has no j45x).
  - iFixit lists SSM3515B amps on both the logic board and the interconnect board (steps 3, 5). The ADT reports 4 instances [M].
- **[V] Mics.** AOP audio with `apple,no-beamforming`. The Rust driver returns `-ENODEV` unless the `mic_check_123` module parameter is set (`sound/soc/apple/aop_audio.rs:989-992`), so mics are off by default. This matches the feature page's "WIP".
- **Windows [I]:**
  - **ACX** driver for MCA (I2S/TDM serialiser) + ADMAC DMA + NCO clocks, plus SpbCx-attached codec drivers (CS42L83, SSM3515).
  - Speakers need a speaker-protection strategy, because there is no IV sense. Either a conservative fixed limiter/thermal model in an APO, or leave speakers disabled and ship jack/USB/BT audio only.
  - Mics need AOP/EPIC plus a beamforming APO.
  - Jack-only is a reasonable first milestone.

### 4.11 USB-C (2 ports): DWC3 + ATC PHY + CD3217 (TIPD)
- **[V]** Two `apple,cd321x` PD controllers on i2c0 at 0x38 and 0x3f, IRQ AP GPIO 106. Each connector is graph-linked to DWC3 (HS), ATC PHY (SS lanes) and USB4 ACIO (`t8103-jxxx.dtsi:72-148`).
  - J457 labels: typec0 "Back-right", typec1 "Back-left" (`t8103-j457.dts:59-65`).
  - No USB-A (that is J274 only), no ASM3142.
- **[V] Bring-up order is strict** (`drivers/usb/dwc3/dwc3-apple.c:14-60`):
  1. PHY mode/orientation (from TIPD via `typec_mux_set`).
  2. DWC3 core up, without starting xHCI.
  3. `phy_set_mode` switches the PIPE interface to the USB3 PHY.
  4. Start xHCI.

  On every CC attach/detach the eUSB2 repeater is reset out of band by the CD321x, so the **PHY + DWC3 must be reset per connection**. Otherwise only the first device ever works.
- **[V]** ATC PHY needs calibration/tunables copied from Apple's firmware by m1n1; "Without these only USB2 operation is possible" (`drivers/phy/apple/atc.c:16-19`; `m1n1 kboot_setup_atc`).
- **[V]** CD321x specifics: DP SID, Intel VID (TBT) and USB4 status reads (`tipd/core.c:473-503`), mode switching at lines 573-650.
- **Windows [I]:**
  - DWC3 in host mode exposes a standard **xHCI** register file, so inbox `USBXHCI.sys` can drive it if described in ACPI (with `_DSD`/quirks) and the PHY is pre-configured.
  - A KMDF companion is still required:
    - a **UcmCx** (or UcmUcsiCx-style) client for the CD3217 over I2C (SpbCx), for role, orientation and alt-mode
    - an ATC PHY driver
    - coordination that tears down and restarts the xHCI controller on each attach
  - **Bootstrap shortcut:** have the UEFI layer bring both ports up in host USB2/USB3 mode and keep a hub permanently attached. This gives working keyboard, mouse and storage for installation, without hotplug robustness.
  - USB4/TB tunnelling is out of scope.

### 4.12 AGX GPU (G13G, 7 cores on J457)
- **[V]** `apple,agx-t8103` (`t8103.dtsi:478`).
  - Firmware ABI properties `apple,firmware-version/compat = <12 3 0>` are overridden by m1n1 from the actual OS firmware (`t8103.dtsi:~490-500`; `m1n1/src/kboot_gpu.c dt_set_gpu`, which also fills core counts and leakage).
  - `hw/t8103.rs`: G13, variant G, 1 cluster, max 8 cores. Our unit has 7 cores enabled [M].
  - **J457 overrides `apple,perf-base-pstate = <3>`** (default is 1) (`t8103-j457.dts:144-146`).
  - The driver is about 20.6k lines of Rust, plus Mesa (Gallium/Vulkan "Honeykrisp") userspace. Firmware is GPU-specific and "not running when the OS boots (the OS must explicitly start it)" (`asahi-docs/docs/platform/introduction.md:67`).
- **Windows [I]:** full WDDM 2.x KMD plus a D3D12 UMD (or Vulkan + Dozen/Mesa D3D12 layering in reverse) is a multi-person-year research effort. Plan on BasicDisplay/WARP software rendering.

### 4.13 ISP camera
- **[V]** J457 uses `isp-imx364.dtsi` with `apple,platform-id = <2>` (J313 uses imx248, id 1).
  - ISP RTKit firmware is reserved by m1n1 (`dt_reserve_asc_firmware("/arm-io/isp")`).
  - Sensor setfiles for IMX364 (`0x364`, `8720_01XX` / `8723_01XX`) are extracted from `appleh13camerad` (`asahi_firmware/isp.py:17-18`).
- **Windows [I]:** AVStream camera minidriver + MF. Large. Defer, and use a USB UVC webcam as the fallback.

### 4.14 Small blocks
- **[V] GPIO.** Four pinctrl instances (AP, AOP, NUB, SMC-backed) (`t8103.dtsi:1069,1199,1281,1332`).
- **[V] I2C.** PASemi-derived, i2c0-i2c4; i2c2 is disabled ("not used in all devices") and i2c4 is J293-only.
- **[V] SPI.** spi1 hosts NVRAM NOR (`spi1-nvram.dtsi`).
- **[V] UART.** s5l serial0/serial2.

Windows needs GpioClx, SpbCx and SerCx2 drivers. Each is small (difficulty 2). The I2C controller is needed early for TIPD and the jack codec.

- **[V] SPMI.** `apple,t8103-spmi` with PMU "sera" exposing nvmem cells used by SMC reboot/RTC (`t8103.dtsi:1142-1199`).
- **[V] WDT.** See §3.4. Expose it through ACPI WDAT [I].
- **[V] NFC.** NXP SN210V is present per iFixit (step 4). It is not used by Linux and not needed.
- **SEP, AVD, ANE:** not needed.

---

## 5. Recommended bring-up order (inference)
1. **EL2 shim, which gates everything else.** vGICv3 on M1's ICH interface, timer FIQ → vIRQ, PSCI, AIC driver, and WDT handling. Prototype it in the m1n1 hypervisor (Python proxy) first.
2. **UEFI layer** (U-Boot EFI or EDK2 port) that generates ACPI from m1n1's FDT: MADT/GTDT/MCFG/DBG2/WDAT/DSDT. GOP from the iBoot framebuffer (fix the 10-bit format). BlockIo over ANS.
3. **ANS Storport miniport** (boot-start) and the RTKit library.
4. **PCIe in firmware** + inbox `pci.sys` (needs the MSI translation design).
5. **USB host** via inbox USBXHCI with firmware-preconfigured PHYs. Then the TIPD/ATC companion.
6. **SMC/SPMI/GPIO/I2C** drivers (power button, RTC, WLAN power).
7. Ethernet (tg3 → NDIS), then audio jack (ACX).
8. Stretch goals: DCP KMDD, WLAN/BT, speakers (safety), camera, GPU.
