# MACHINE_PROFILE — Source of truth for all hardware decisions

Collected 2026-11-30 on the target machine with read-only commands
(`system_profiler`, `sysctl`, `ioreg -p IODeviceTree`, `diskutil`, `networksetup`, `csrutil`, `fdesetup`).
Serial number, hardware UUID, provisioning UDID, Wi-Fi/BT addresses and the computer/user name are
deliberately omitted (this repository may be public).

## 1. Identity — corrections to the original brief

| Item | Brief said | Measured | Consequence |
|---|---|---|---|
| Model year | "2023" | **2021 iMac 24-inch (M1)** — `iMac21,2` | M1 research applies directly. **Not M3** — no strategy reset needed. |
| SoC | "believes M1" | **Apple M1, T8103, chip-id 0x8103, chip-revision 0x11 (B1)** | Same SoC as MacBook Air M1 (J313), MacBook Pro 13" M1 (J293), Mac mini M1 (J274). |
| Board | — | **J457AP** (`target-type` = J457, board-id 0x2A) | iMac **two-port** variant. Any J313-specific code (panel, battery, keyboard/trackpad, ports) must be re-targeted. |
| USB stick | Samsung 32 GB | **Samsung "Type-C", 64.2 GB** (VID 0x090C, PID 0x1000), MBR, one exFAT volume labelled `android` | Larger than expected. Owner confirmed 2026-11-30 that its data is not needed (erase deferred until the target layout is decided, see USB_PREPARATION_REPORT). |

## 2. Core platform

| Field | Value | Source |
|---|---|---|
| Model Identifier | iMac21,2 | SPHardwareDataType / `hw.model` |
| Model Number | MJV93LL/A | SPHardwareDataType |
| Device-tree compatible | `J457AP`, `iMac21,2`, `AppleARM` | IODeviceTree root |
| SoC platform name | `t8103` | IODeviceTree `platform-name` |
| CPU architecture | ARMv8.5-A (arm64), `hw.optional.arm64=1` | sysctl |
| CPU topology | 8 cores: **4× Firestorm (P, `apple,firestorm`) + 4× Icestorm (E, `apple,icestorm`)**, two clusters | sysctl `hw.perflevel0/1`, cpu nodes |
| GPU | Apple M1 **7-core** (`gpu,t8103`, AGX G13G), Metal 4 | SPDisplaysDataType |
| Unified memory | **8 GB** (8 589 934 592 B) | `hw.memsize` |
| Interrupt controller | **AIC v1** (`aic,1`) — not a GIC | IODeviceTree |
| IOMMU | `dart,t8020` ×23 instances (+ `iommu-mapper,gfx`) | IODeviceTree |
| Kernel | Darwin 27.2.0, `RELEASE_ARM64_T8103` | `uname -a` |

## 3. Firmware, OS and boot security

| Field | Value |
|---|---|
| macOS | 27.2.1 (build 26B131) |
| System firmware (iBoot) | mBoot-20457.41.3 (OS Loader 20457.41.3) |
| SIP | Enabled |
| FileVault | **On** |
| Activation Lock | Enabled |
| Boot mode | Normal |
| Boot security policy (LocalPolicy) | **Not inspected.** `bputil -d` requires root and was not run. Presumed *Full Security* (factory default). Verify later with `sudo bputil -d` (read-only display). |
| Third-party boot objects present | None found (no Asahi/m1n1 stub container in `diskutil list`). |

## 4. Internal storage

| Field | Value |
|---|---|
| Controller | Apple ANS (NVMe over "Apple Fabric"), ANS firmware 591.40.3, AES-XTS inline encryption |
| NAND | Toshiba, TLC (3 bits/cell), `itlc_3d_g4_2p_256` |
| Capacity | 251.0 GB disk0 (256 GB marketing), 4096-byte blocks |
| Layout (disk0, GPT) | s1 Apple_APFS_ISC 524 MB · s2 Apple_APFS (macOS container disk3) 245.1 GB · s3 Apple_APFS_Recovery 5.4 GB |
| Free space in macOS container | **~30 GB** (Data volume 184 GB used) |

**Partitioning is deferred to a later stage** (owner decision 2026-11-30: not in scope now; the owner will handle
it later). Sizing guidance only: Windows 11 needs ≥ 64 GB (realistically 80–100 GB),
and the Asahi-style boot stub needs ~2.5 GB APFS container + ~500 MB ESP. With ~30 GB free today, space must be freed first.
Local build work is limited to about 28 GB of free space too.

## 5. Display

| Field | Value |
|---|---|
| Panel | Built-in Retina LCD, **4480 × 2520** ("Retina 4.5K"), internal connection |
| Display engine | `disp0,t8103` + `dcp-expert-v1` (DCP coprocessor), `dispext0,t8103`, `display-crossbar,t8103` |
| Bridge | `parade,DP855` node present (role on J457 under investigation, see research/HARDWARE_MAP_J457.md) |
| Brightness | Auto-brightness enabled. Backlight path TBD (iMac has no PWM-backlight laptop path; see research). |

## 6. USB / Thunderbolt

| Field | Value |
|---|---|
| Ports | **2× Thunderbolt 3 / USB4 USB-C** (Receptacle 1 and 2, 40 Gb/s). No USB-A ports (two-port model). |
| Host controllers | 2× `usb-drd,t8103` (Synopsys DWC3, macOS driver AppleT8103USBXHCI), 2× `atc-phy,t8103` (Apple Type-C PHY), 2× `usbc,cd3217` (TI USB-PD controller), 2× `acio` (Thunderbolt NHI) |
| Currently attached | Realtek USB 3.1/2.1 hub (0BDA:0411/5411) → 2.4 GHz wireless dongle (1D57:FA60), Logitech G435 headset (046D:0ACB), Evision RGB keyboard (320F:505B); Samsung USB stick (090C:1000, 5 Gb/s) |

**Measured port → controller mapping (2026-11-30, via `ioreg` parent chain):**

| Controller | MMIO (ioreg unit) | Device plugged in at measurement | Note |
|---|---|---|---|
| `usb-drd0` | `@82280000` | Realtek hub with keyboard, 2.4 GHz dongle, G435 headset (USB bus Location 0x00…) | |
| `usb-drd1` | `@2280000` (with `atc-phy1`, `dart-usb1`) | MacBook Pro debug host (USB bus Location 0x01…) | Upstream hypervisor passes **drd1** to Windows → hub must move to this port for assisted boots |

Which *physical* receptacle (left/right from the rear) corresponds to drd0/drd1 is still to be recorded by the owner.

The keyboard and mouse are **USB HID through a hub on a USB-C port**, so Windows needs USB host support on
the DWC3 / ATC PHY / CD3217 path before input works. The keyboard is also needed for Windows Boot Manager and Setup.

## 7. Audio

| Function | Hardware (device tree) |
|---|---|
| Speakers | 4× `ssm3515` amplifiers (`audio-control,ssm3515`) |
| Headphone jack | Cirrus `cs42l83` codec |
| Microphones | 3-mic array via AOP (`audio-aop-pdm2` ×3, `aop-audio`, `audio-aop-lp-mic-in`) |
| Audio DMA / I²S | `admac,t8103` ×2, `mca,t8103` ×4, `mcaCluster,t8103` ×3 |

## 8. Networking and wireless

| Function | Hardware |
|---|---|
| Wi-Fi | **Broadcom BCM4378** on PCIe (`wlan-pcie,bcm4378`, PCI 14E4:4378), Wi-Fi 6 (802.11ax), firmware 18.20.511.0.7.8.207 |
| Bluetooth | **BCM4378** (`bluetooth,n88`), **PCIe transport** (not UART/USB), firmware 24.2.551.4120 |
| Ethernet | **Not fitted** (owner confirmed 2026-11-30: no Ethernet, Wi-Fi only). The device tree still has `lan0-placeholder` on `apcie` port 2, driven only by `AppleBCM5701Placeholder` (unregistered, unmatched); en0 is a phantom interface. **Out of scope.** |
| Thunderbolt networking | en2/en3 (TB bridge), not relevant for Windows |

## 9. Other integrated hardware

| Block | Device tree |
|---|---|
| FaceTime HD camera (1080p) | `isp,t8103` (Image Signal Processor coprocessor) |
| SMC / power | `smc-pmu`, `smc-tempsensor`; SPMI PMUs `pmu,sera`, `pmu,simetra` |
| Power manager | `pmgr1,t8103` |
| Thermal | `tempsensor,t8020` ×17, `mtrtempsensor` ×2 |
| Fans | iMac M1 has fans (two-port model: one). Controlled by SMC. |
| GPIO / I²C / SPI | `gpio,t8101` ×4, `i2c,t8101` ×3, `spi-1,spimc` ×2 |
| NVRAM / firmware flash | `nvram,nor`, `nor-flash,spi` |
| Watchdog / clocks | `wdt,t8101`, `nco,t8101` |
| Secure Enclave | `iop-sep` (no Windows relevance; Touch ID only via Magic Keyboard) |
| Coprocessors (RTKit) | `iop,ascwrap-v4` ×8 (ANS, DCP, AOP, SMC, SIO, GPU ASC, …) |
| Neural Engine | `ane,t8020` (out of scope) |
| Media | `avd,t8103` decoder, `ave2` encoder, `jpeg` ×2, `scaler` |

## 10. Decision rules derived from this profile

1. **SoC = T8103.** Code written for M1 Macs is relevant at the SoC level (AIC, DART, ANS, PCIe, DWC3, AGX,
   DCP). Board-level code written for J313 (MacBook Air) is **not** automatically valid on J457.
2. **Interrupts:** AIC v1 with FIQ-delivered timers. Windows ARM64 natively expects GICv2/v3 + Generic Timer
   PPIs. This is the core boot-architecture problem (see FEASIBILITY_REPORT).
3. **Input path = USB.** No internal keyboard on the iMac, so USB host must work from the bootloader (UEFI) onwards.
4. **Storage = ANS.** Stock Windows `stornvme.sys` cannot drive Apple ANS (RTKit + non-standard queues), so a
   dedicated storage driver is boot-critical.
5. **Partitioning is deferred.** Docs give sizes and layout only; no partition commands are run in the current stage.
6. **Network = Wi-Fi/BT only (BCM4378 on PCIe).** No Ethernet fallback exists, so Windows networking depends on
   PCIe bring-up + a BCM4378 Windows driver, or a USB network adapter on the one passed-through USB port.
