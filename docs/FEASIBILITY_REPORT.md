# FEASIBILITY_REPORT — Windows 11 ARM64 on iMac21,2 (J457)

Date: 2026-11-30. Inputs: [MACHINE_PROFILE](MACHINE_PROFILE.md), [EXISTING_PROJECT_AUDIT](EXISTING_PROJECT_AUDIT.md),
[COMPONENT_REUSE_PLAN](COMPONENT_REUSE_PLAN.md), research/*.md.

## Short answer

**Feasible in principle, not available today.** The same SoC (M1 T8103) has reached a Windows desktop on other Macs
(MacBook Air J313, Mac mini J274, per those projects' own claims). **No one has done it on a J457 iMac.** Every
J457-specific layer has to be built by this project, and the result can only be proven on this machine after
an owner-run internal boot-stub installation.

## Is it "native"?

Windows runs **unmodified on the real M1 cores at EL1**. A thin EL2 layer (m1n1-based hypervisor) sits underneath and
presents what Windows expects but the M1 lacks: a GICv3, PSCI, and timer interrupts as PPIs. Some devices are
also mediated (emulated NVMe, framebuffer hand-off). It is not a conventional VM: no virtual CPU, no emulated PC,
one guest with direct hardware ownership of most devices. It is still a **hypervisor-assisted** boot, and every
report in this project says so. No public project boots Windows on M1 without this layer. The only
alternative (AIC HAL extension) is an untested draft tied to private offsets of one Windows build.

## Boot architecture (what actually has to happen)

```
Power on → SecureROM → iBoot (internal SSD; reads LocalPolicy)
  → [internal] APFS stub container (~2.5 GB): macOS 13.5 stub + m1n1 stage 1   ← Permissive Security, set in 1TR (owner, physical)
  → [internal] ESP (~500 MB): m1n1 stage 2 + EL2 hypervisor + Project Mu (J457 package)
  → Mu UEFI → \EFI\Microsoft\Boot\bootmgfw.efi (installed Windows)  or  BOOTAA64.EFI on USB (Setup)
  → Windows 11 ARM64 kernel at EL1
```

- **USB cannot be the boot device.** Apple Silicon only boots from internal APFS containers. The USB stick can carry
  the Windows installer/WinPE (loaded by Mu) and staging files only.
- Choosing macOS vs Windows: hold the power button → Startup Options. macOS keeps full security, while the stub
  container is Permissive. This is the "Boot Camp" selector.
- Reversible: delete the stub container + ESP, return to macOS (no firmware change). Worst case: DFU revive from a
  second Mac with Apple Configurator.

## Component feasibility (J457)

| Component | Exists for M1? | Exists for J457? | Feasibility | Blocker type |
|---|---|---|---|---|
| CPU 4P+4E, SMP, timers, IPIs | Yes (hypervisor vGIC/PSCI) [D] | No (SoC-level, should carry over) [I] | **High** | J457 config/validation |
| Interrupt controller | Yes (vGICv3 over AIC) | SoC-level | **High** | — |
| UEFI firmware (Mu) | J313/J274/J293 packages | **No** | **High** (template J274) | **Development: J457 package** |
| Hypervisor launch on J457 | J313 identity + exact "golden" checks | **No** | **High** | Development + one real J457 capture |
| Internal storage (emulated NVMe) | Yes [D] | SoC-level | **High** | Validation |
| Internal storage (native AppleAns) | Source, status contradictory [D] | — | **Medium** | Needs Windows WDK build + test |
| USB keyboard/mouse | One port via inbox xHCI [D] | Port mapping unknown | **Medium-High** | J457 port map; **boot-critical (no internal keyboard)** |
| USB hot-plug / both ports | No | No | **Medium** | New companion driver |
| Display (Basic Display) | 2560×1600 32-bpp only | Panel is 4480×2520 **30-bpp** | **Medium** | Format/size work in Mu + hypervisor |
| GPU acceleration | WDDM + D3D12 in assisted mode only [D] | No | **Low-Medium** (long) | Large; contract pinned to J313 |
| Wi-Fi BCM4378 | One unlicensed implementation (J274) [D] | No | **Low-Medium** | Licence + PCIe bring-up + WiFiCx driver |
| Bluetooth | Partial, unlicensed | No | **Low** | Large |
| Headphone audio | No | No | **Medium** (new driver) | Development |
| Speakers | No | **Unsafe** (no V/I sense) | **Not now** | Hardware-protection risk |
| Microphones, camera, sleep | No | No | **Low** | Large |

## Blockers, by kind

**Physical / owner actions (later stage, not done by this project):**
1. Free internal space and create partitions (deferred by owner). **Updated 2026-11-30 (verified in
   asahi-installer `src/main.py:14,19`):** the installer only offers a resize if macOS keeps > 38 GB free and ≥ 10 GB is
   released, so **~50 GB free is needed just to install the boot stub**. ~125–145 GB free to also reserve Windows space.
   Today: ~30 GB free. See docs/BOOT_TEST_PROCEDURE.md §2.1.
2. Install the boot stub: boot to 1TR (hold power), set Permissive Security for the stub only, enter credentials.
3. **Second machine for bring-up (strongly recommended):** every upstream project brought up new hardware in
   *assisted mode*: a second computer runs the m1n1 proxy over a USB-C cable and captures logs. Without one,
   a failed boot on J457 shows a black screen with no diagnostics. (Standalone boot exists for J313 [D], but a first J457
   boot cannot realistically be debugged blind.)
   **Owner update 2026-11-30: a MacBook Pro is available as the second machine** (first reported as a MacBook Air,
   corrected by the owner): **13-inch MacBook Pro M1, 2020 = board J293 (MacBookPro17,1)**, per the owner.
   J293 is the board WatariBoot reached Windows Setup on, and NT-for-ASi has a `J293` Mu package, so it could also serve as
   a *known-supported reference target* to separate "our build is broken" from "J457 differs". Installing anything on it
   would be a separate owner decision. Nothing is planned for it now. It enumerates on the iMac as Apple 05AC:1902 "MacBook Pro" with
   USB NCM networking at 480 Mb/s (USB 2 link, not Thunderbolt), so the cable carries data. **Verified working.**
   **Port budget:** the iMac has only 2 USB-C ports. Upstream passes one controller to Windows and keeps the other for the
   debug cable, so during an assisted boot the keyboard, mouse dongle and USB install stick must all share **one** port
   through a hub. Which physical port is which controller must be mapped before the first boot test. A USB stick is not
   needed for build work, only at the boot-test stage.

**Engineering (this project):**
4. J457 Mu platform package. 5. Hypervisor J457 identity/golden contract. 6. 30-bpp 4480×2520 display path.
7. USB port mapping. 8. Windows driver builds need a Windows + WDK environment (cannot be done on macOS).

**Upstream risk:**
9. paulsmir `main` is unbuildable, so we pin to tag `j313-8core-native-input-v1`. That pinned m1n1 fork's firmware table
   ends at macOS 15.0 (`src/firmware.c:43`), while this iMac's system firmware is mBoot-20457.41.3 (macOS 27). Display
   handling after chainload on this firmware is **unvalidated** and may need an upstream m1n1 backport. 10. Most claims are single-developer
self-reports with no third-party reproduction.

## Realistic milestones

| Milestone | Content | Prerequisites |
|---|---|---|
| M0 (now) | Toolchain builds upstream J313 checkpoint on this Mac | Build env (Phase 5) |
| M1 | J457 Mu package + hypervisor patches **compile** | M0 + development |
| M2 | First J457 boot to Mu UEFI shell with USB keyboard | Owner installs stub; second machine advised |
| M3 | WinPE from USB, Windows Setup on internal partition via vNVMe | Owner partitions; ISO |
| M4 | Windows desktop: 8 cores, Basic Display, USB HID, internal storage | M3 |
| M5+ | Native storage, Wi-Fi (or USB dongle meanwhile), headphones, GPU stages | Windows/WDK build env |

A **usable** Windows (M4 + USB network dongle) is a realistic engineering target. A **Boot-Camp-equivalent** experience
(GPU acceleration, built-in Wi-Fi/BT, speakers, sleep) is a long-term, multi-month effort, and parts of it (speakers)
may stay unsafe without further reverse engineering.

## Verdict for this phase

Not a final readiness verdict (that is PREINSTALLATION_READINESS). Today's state:
**NOT READY — BOOT OR DRIVER INFRASTRUCTURE INCOMPLETE.** Not "not feasible": the architecture is proven on
sibling M1 machines and the gaps for J457 are specific and buildable.
