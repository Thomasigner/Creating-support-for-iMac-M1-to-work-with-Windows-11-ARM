# DRIVER_COMPATIBILITY — Windows drivers for iMac21,2 (J457)

Status date: 2026-11-30. Hardware facts: [MACHINE_PROFILE.md](MACHINE_PROFILE.md). Component plan:
[COMPONENT_REUSE_PLAN.md](COMPONENT_REUSE_PLAN.md).

## Classification ladder (from the project brief)

Every driver is placed on the **highest stage with evidence**. Stages are never skipped.

1. Source identified · 2. Source obtained · 3. Successfully compiled · 4. Binary architecture verified ·
5. Driver loaded · 6. Device enumerated · 7. Device functional · 8. Hardware tested successfully (on **this** iMac)

**No Windows driver has been compiled by this project yet.** Every Windows kernel driver needs Visual Studio 2022 +
WDK 10.0.26100 on Windows (see [BUILD_ENVIRONMENT.md](BUILD_ENVIRONMENT.md)), which does not exist here. No binary has been
fabricated, renamed or copied in. Stage 5+ requires booting Windows on the iMac, which has not happened.

## Boot-critical path (inbox Windows drivers behind the hypervisor)

The chosen stack lets Windows boot on **Microsoft inbox drivers** by presenting standard devices from the EL2 hypervisor.
These need no third-party binaries. Their J457 status depends on the hypervisor/firmware work, not on driver code.

| Function | Windows driver | Device presented | Source / provider | Stage | J457 status / blocker |
|---|---|---|---|---|---|
| CPU, interrupts, timers, SMP | inbox HAL + ACPI (GICv3, PSCI) | vGICv3 + PSCI from m1n1 hypervisor; MADT/GTDT/PPTT from Mu | Microsoft (in ISO) | 2 (in verified ISO) | Hypervisor built for J457 (fails closed until launch capture). Not booted |
| Internal storage (first boot) | inbox `stornvme.sys` | **emulated NVMe** (hypervisor vNVMe bridge over Apple ANS) | Microsoft | 2 | SoC-level bridge; same ANS registers on J457 [V]. Not booted |
| USB host (keyboard/mouse, install stick) | inbox `usbxhci.sys` + HID class | DWC3 `usb-drd1` passed through as xHCI (ACPI `XHC1`, IRQ 857) | Microsoft | 2 | **Boot-critical** (no internal keyboard). Port map measured; cables must be swapped for assisted boot |
| Display | inbox Microsoft Basic Display (`BasicDisplay.sys`) | 32-bpp virtual framebuffer (GOP), scanned out by DCP | Microsoft | 2 | Panel path via DCP on J457 untested (DP855 bridge) |
| Debug/serial | inbox `kdcom` (DBG2 PL011) | hypervisor PL011/vUART | Microsoft | 2 | COM0 IRQ corrected to 605 for T8103 |

## Third-party / community drivers

| Device (J457) | Driver | Model | Source (exact) | Stage reached | Hardware target of source | Licence | J457 assessment |
|---|---|---|---|---|---|---|---|
| Apple ANS native storage | **AppleAns** | StorPort miniport | `paulsmir/windows-on-m1` **`main`** `6c656732` (also `gpu/memory-latency`), `drivers/storage/appleans/` | **2. Source obtained** (local clone). **Not present at our pinned tag** | J313 | MIT | Its own `NATIVE_PATH.md`: "Native read-only V1 … not hardware qualified", and it depends on a hypervisor **ANS broker ABI that exists only on upstream `main`**. Incompatible with our pinned hypervisor as-is. Class **F** (experimental) for now |
| Apple GPU (AGX G13G, 7-core) | **AppleAgx** (WDDM KMD) + D3D12/D3D11 UMD + Mesa | WDDM | `paulsmir/windows-on-m1` `main` / `integration/ad04-windows-compiler` `4eb0b0e7`, `drivers/apple-agx/` | **2. Source obtained** | J313 (assisted mode only, [D]) | MIT (Mesa: MIT) | Contract pinned to the J313 ADT hash. Hypervisor brokers GPU page tables (`hv_agx_*`), so it needs a matching hypervisor branch. Staged plan in COMPONENT_REUSE_PLAN rank 7 |
| MacBook SPI keyboard/trackpad | AppleInput | KMDF / HID | `paulsmir/windows-on-m1` tag `j313-8core-native-input-v1` `drivers/apple-input/` | 2 | J313 | MIT | **E: not applicable** (iMac has no SPI input; removed from J457 DSDT) |
| Wi-Fi BCM4378 | `nwoa4378` | WiFiCx | `cornch-k/NWOAS` `a781b732`, `NWOAS/port-j274/wifi/bcm4378-wificx/` | **2. Source obtained** (read-only reference) | J274 Mac mini | **None (no licence file)** | Cannot be reused or redistributed. Clean-room path: OpenBSD `bwfm` (ISC). Needs real PCIe in the guest (not provided by the hypervisor today) + firmware from macOS. Interim: USB network adapter |
| Bluetooth BCM4378 (PCIe) | `nwbt4378` | BT transport (KMDF) | `cornch-k/NWOAS` `a781b732`, `NWOAS/port-j274/bt/bcm4378-bthx/` | 2 (reference only) | J274 | **None** | As Wi-Fi |
| AIC interrupt controller (alternative to vGIC) | `aic_hal_ext` | HAL extension | `NT-for-ASi/apple_silicon_nt_drivers` branch `aic_hal_ext` `d1ba2791` | 2 | none (untested) | (repo) | **F / not used**: calls private HAL functions at build-26100.1 offsets; vGIC route chosen instead |
| ANS (alternative) | `ans_driver` skeleton | StorPort | `NT-for-ASi/apple_silicon_nt_drivers` branch `ans_driver` | 2 | none | (repo) | **F**: resource mapping only |
| USB PHY / CD3217 hot-plug companion | — | KMDF filter / ACPI | none exists | **1. Identified (need)** | — | — | **D: to develop.** Without it only devices present at boot work |
| Headphone jack (CS42L83) | — | ACX + I²C + MCA/ADMAC | none for Windows; Asahi Linux driver as protocol reference only (GPL, not copied) | 1 | — | — | D |
| Speakers (4× SSM3515, no V/I sense) | — | ACX | none | 1 | — | — | **Blocked on safety**: Asahi keeps J457 speakers disabled ("NO VISENSE! TODO"). Not to be driven without speaker protection |
| Microphones (PDM via AOP) | — | ACX + AOP RTKit | none | 1 | — | — | D (late) |
| Brightness / DCP control | — | KMDF (DCP EPIC) | none | 1 | — | — | D |
| Camera (ISP + IMX364) | — | AVStream | none | 1 | — | — | D (lowest priority) |
| SMC (thermal, fan, power) | — | KMDF | none | 1 | — | — | Fan is SMC-autonomous. Not boot-critical |
| Ethernet BCM57762 | — | — | — | — | — | — | **E: not fitted on this unit** (owner confirmed) |

## Device identifiers (J457, measured)

| Device | Identifier | Source |
|---|---|---|
| Wi-Fi | PCI 14E4:4378, `wlan-pcie,bcm4378` | system_profiler / ADT |
| Bluetooth | `bluetooth,n88` (BCM4378, PCIe transport) | ADT |
| xHCI (Windows port) | `usb-drd1`, MMIO 0x502280000, AIC IRQ 857 → ACPI `XHC1` `PNP0D15` | ADT / J457 DSDT |
| Debug UART | `uart0` 0x235200000, IRQ 605 → ACPI `COM0` `APPL8900` | ADT / J457 DSDT |
| GPU | `gpu,t8103` | ADT |
| Audio codec / amps | `audio-control,cs42l83`; 4× `audio-control,ssm3515` | ADT |

## Signing

All community drivers above are unsigned or test-signed. On this stack Secure Boot is not available under Mu, so loading
them requires `bcdedit /set testsigning on` in the installed BCD. **Nothing is signed or injected yet**
([WINDOWS_IMAGE_REPORT.md](WINDOWS_IMAGE_REPORT.md) "Driver injection requirements").

## What happens next for drivers

1. Boot path first (no third-party driver needed): finish the J457 capture → assisted boot → WinPE.
2. Set up a **Windows ARM64 build host** for WDK builds: a separate Windows-on-ARM PC, or a Windows ARM64 VM used *only as a
   compiler*. That is an owner decision, since it needs a Windows licence/environment.
3. Then, in order: USB PHY companion → native storage (requires porting/adopting the ANS broker into our hypervisor, or a
   different design) → network (USB adapter, then BCM4378 clean-room) → headphone audio → GPU stages.
