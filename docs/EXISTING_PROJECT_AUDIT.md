# EXISTING_PROJECT_AUDIT

Inventory of every public project relevant to native Windows 11 ARM64 on our iMac (iMac21,2 / J457 / M1 T8103).
Audit date 2026-11-30. Detailed per-project evidence lives in `research/`:
[AUDIT_windows-on-m1](../research/AUDIT_windows-on-m1.md) ·
[AUDIT_NT-for-ASi](../research/AUDIT_NT-for-ASi.md) ·
[AUDIT_WatariBoot](../research/AUDIT_WatariBoot.md) ·
[ECOSYSTEM_DISCOVERY](../research/ECOSYSTEM_DISCOVERY.md) ·
[HARDWARE_MAP_J457](../research/HARDWARE_MAP_J457.md) ·
[J457_vs_J313_DIFFERENCES](../research/J457_vs_J313_DIFFERENCES.md) ·
[BOOT_CHAIN_AND_USB](../research/BOOT_CHAIN_AND_USB.md).

**Evidence labels.** **[V]** verified by us in source/git/API. **[D]** claimed by the project's own docs, issues or photos.
**[I]** our inference. "Tested" always means *the project's own claim*. **None of these projects has been run on our iMac.**

## Headline findings

1. **No public project supports J457.** Two iMac Mu packages exist (`aurora-silicon/mu` `iMac24Late2021TwoPortPkg`,
   `JamiNeedsSleep` `iMacFamilyPkg`). Both are unbuilt scaffolds; the aurora one is machine-generated and self-contradictory. [V]
2. **Every working stack has the same shape** [V]: iBoot → m1n1 (stage 1 internal, stage 2 on internal ESP) →
   **thin EL2 hypervisor that emulates GICv3 + PSCI over Apple AIC** → Project Mu / EDK2 UEFI → unmodified
   `bootmgfw.efi` → unmodified Windows kernel at EL1 on the real cores. No project uses a HAL extension in practice.
3. **The most complete stack is paulsmir/windows-on-m1**, which is MacBook Air (J313)-only, and its `main` is
   **unbuildable** from public sources (MU_BASECORE pin `636ae5d` not on GitHub, issue #4) [V]. Tag
   `j313-8core-native-input-v1` is fully reachable [V].
4. **SoC-level code is shared across all M1 machines** (AIC, DART, ANS, PCIe, DWC3, AGX). Board-level code
   (identity checks, ACPI/DSDT, SMBIOS, panel, input, golden launch contracts) is per-machine and must be written for J457. [V/I]
5. **Licensing matters:** NWOAS (the only public BCM4378 Windows Wi-Fi code) has **no licence** → cannot be reused as-is [V].

## Inventory

### 1. paulsmir/windows-on-m1 — primary technical reference
| Field | Value |
|---|---|
| URL | https://github.com/paulsmir/windows-on-m1 |
| Commit | `main` `6c656732118a7222249590b5073f6489445714d3` (2026-11-07). **Reachable checkpoint:** tag `j313-8core-native-input-v1` → root `7f8492ed`, m1n1 `9cd80ac6`, mu `8b4dc4b4`, MU_BASECORE `dcb182ec`. GPU work: branch `integration/ad04-windows-compiler` `4eb0b0e7`. Newest branch `gpu/memory-latency` `12c8e708` (2026-11-28). |
| Purpose | End-to-end Windows 11 ARM64 on M1: m1n1-based EL2 hypervisor (vGICv3 `hv_vgic.c`, PSCI `hv_psci.c`, vNVMe bridge, USB pass-through), Project Mu firmware, Windows drivers (AppleAns StorPort, AppleInput, AppleAgx WDDM + Mesa UMD) |
| Architecture | ARM64 (EL2 C + Rust in m1n1; Mu AArch64; drivers ARM64 WDK 10.0.26100) |
| Target hardware | **MacBook Air M1 (J313) only**, one developer unit. Identity `HV_J313_TARGET`, J313 ADT digest, exact RAM size checks |
| Build status | `main`: **cannot build** (unreachable pin) [V]. Tag checkpoint: pins reachable [V]; build documented as macOS-native m1n1 (Homebrew clang **exactly 22.1.8** + Rust `aarch64-unknown-none-softfloat`) + Mu in Ubuntu 24.04 arm64 Docker [D]. Not built by us yet. Windows drivers need Visual Studio + WDK on Windows [V]. |
| Testing | [D] 8 cores + vNVMe + USB + OOBE + desktop + RDP validated in assisted (second Mac) and standalone cold boot on the dev J313. GPU assisted-only. No external reproduction (issue #4 is the only third-party report, and it is a build failure). |
| Reusability | **Highest of all projects** for SoC-level pieces. Board-level pieces must be replaced. |
| Modifications for J457 | New Mu platform package; new golden launch contract (`hv_launch_golden_j313.c` exact RAM/ADT checks will fail); framebuffer 2560×1600 → 4480×2520 (and 30-bpp scanout handling); remove AppleInput/`APPL0001`; SMBIOS; map which rear port is `usb-drd0`/`usb-drd1`; regenerate GPU contract `j313-agx.json` from J457 ADT. **Correction (2026-11-30):** the hard-coded dev-disk ESP LBA/GUID and the DCP `J313AP` gate (`dcp.c:601`) exist only on `main`, **not at our pinned tag** (verified by grep). See research/J457_HYPERVISOR_DELTA.md |
| Limitations | No Wi-Fi/BT (no real PCIe in guest), no audio, camera, sleep, Secure Boot. One USB port to Windows (other kept for debug). Docs internally inconsistent (LIMITATIONS.md stale; AppleAns README says native path read-only) |
| Licence | MIT [V] |

### 2. paulsmir/m1n1_windows and paulsmir/apple_silicon_platforms_mu (submodules of #1)
| Field | m1n1_windows | apple_silicon_platforms_mu |
|---|---|---|
| Commit | main pin `882985fb` (only on `exp/*` branches); tag pin `9cd80ac6` | main pin `4ffc4744`; tag pin `8b4dc4b4` |
| Purpose | Hypervisor (vGIC, PSCI, vNVMe, USB pass-through, DCP hand-off) | Mu fork with `MacBookAirMid2020Pkg` |
| Target | J313 | J313 (no iMac package) |
| Licence | MIT (forked from pre-GPL m1n1) [V] | BSD-2-Clause-Patent (EDK2/Mu) |

### 3. NT-for-ASi/apple_silicon_platforms_mu
| Field | Value |
|---|---|
| URL / Commit | https://github.com/NT-for-ASi/apple_silicon_platforms_mu · `861dcc490c56` (2026-09-06) |
| Purpose | Project Mu UEFI for Apple Silicon: `AppleSiliconPkg` + board packages; parses Apple ADT passed by m1n1 (x4 boot-args); static ACPI (8-CPU GICv3 MADT, PPTT, GTDT; DSDT with CPUs + xHCI + UART) |
| Architecture | AArch64 |
| Target hardware | M1: **J274 Mac mini (`MacMini2020Pkg`)**, J313, J293. No iMac (PR #17 iMacFamilyPkg closed, stub) [V] |
| Build status | Linux-only documented; macOS untested; open issue #22: recent Mu bumps broke build → HEAD expected not to build [D/I] |
| Testing | [D] WinPE boots / full Windows "mostly boots" from USB on J274 and J313 (site 2025-12-30); FAQ 2026 "barely booting", needs second machine |
| Reusability | `MacMini2020Pkg` (J274) is the **best template** for J457 (desktop, no internal input, same SoC, DCP display) |
| Modifications | New J457 package; `AIC_BUILD=FALSE` (use hypervisor vGIC); fix UART IRQ (DSDT uses 1097 = T600x value; T8103 is 605 per Asahi DT) [I]; fix `AIC_MASK_BIT` bug (upstream issue #23, by another user) |
| Limitations | Internal NVMe is a stub; PCIe commented out on M1; USB 2.0 only on `usb-drd1`; native AICv1 driver is a stub on main |
| Licence | BSD-2-Clause-Patent (EDK2-derived) |

### 4. NT-for-ASi/m1n1_windows
| Field | Value |
|---|---|
| Commit | `6dcca4760cd5` (2026-08-25); forked from Asahi m1n1 2026-08-17, 180 commits behind upstream; ~6 600 lines added |
| Purpose | vGICv3 at 0xF00000000/0xF10000000/0xF20000000 using M1 hardware vGIC CPU interface; AIC IRQs passed through; timers → PPI; PSCI via SMC trap; PMU emulation (Python) |
| Target | T8103 + others; driven from host via `run_guest.py --raw <FD>` (tethered) |
| Testing | [D] real J274/J313 |
| Known bugs [V] | Python PSCI CPU_ON drops args; possible double GTDT on M1 |
| Licence | MIT |

### 5. NT-for-ASi/apple_silicon_nt_drivers
| Field | Value |
|---|---|
| Commit | main `5fc3fe63a889` (README only); branch `aic_hal_ext` `d1ba2791`; branch `ans_driver` |
| Purpose | AIC **HAL extension** draft; ANS NVMe driver skeleton |
| Status | Untested. HAL ext calls private HAL functions at fixed offsets valid only for build 26100.1; expects a CSRT AIC entry M1 tables don't have. ANS = resource mapping only [V] |
| Build | Visual Studio + WDK on Windows; no binaries |
| Classification | Experimental (F) |

### 6. NT-for-ASi/arm-trusted-firmware-apple, nt-for-asi.github.io, .github
Untouched 2023 TF-A snapshot (`d557aaec`, no Apple code) → **not applicable**. Website (`76abd81d`) lists J274/J313/J293 only.

### 7. ZonatedCord/WatariBoot
| Field | Value |
|---|---|
| URL / Commit | https://github.com/ZonatedCord/WatariBoot · main `806195f83db0f25b91899265e2bfd584eacf71ae` (2026-11-24); newest `marco/m3a-night1` `4c7ecf00071b` (2026-11-29, PR #96) |
| Purpose | From-scratch thin EL2 hypervisor (m1n1 only as loader) + own EDK2 platform + ACPI generator |
| Architecture | AArch64 EL2. Software GICD/GICR emulation; HW vGIC CPU interface in trap mode (M1 SEIS erratum); timer FIQ gating via `VM_TMR_FIQ_ENA_EL2` → PPI 27/30; SGIs → Apple fast IPIs; PSCI over HVC backed by spin-table; PMU emulated via `HACR_EL2[56]` |
| Target / Testing | **J293** MacBook Pro M1: [D] reached Windows Setup first page with 1 and 8 cores (2026-11-24), tethered, RAM-disk boot, wrong colours. **Desktop only in QEMU (not hardware evidence).** |
| Limitations | `drivers/*`, `halext-aic/` are `.gitkeep` placeholders; no storage/USB/Wi-Fi/GPU; ACPI for J293 only |
| Reusability | Clean, well-documented reference for erratum handling and timer/IPI design; less complete than #1 |
| Licence | MIT |

### 8. cornch-k/NWOAS (+ cornch-k/m1n1_windows, cornch-k/apple_silicon_platforms_mu)
| Field | Value |
|---|---|
| Commit | NWOAS `a781b732deee` (2026-11-26); m1n1 fork main `b7912250` / `nwoas-stage8-instrumentation` `bddf7f06`; Mu `nwoas-native-windows` `35034bea` |
| Purpose | J274 Mac mini port: **BCM4378 Wi-Fi (WiFiCx, derived from OpenBSD bwfm)**, partial BT, PortCls speaker driver, GPU (port of paulsmir WDDM), HV-owned DCP scanout with HDMI |
| Testing | [D] desktop on 8 cores (J274), Wi-Fi WPA2 (re-associates every ~250 s), emulated NVMe ~11k IOPS, second Mac required |
| Reusability | Technically **very high** (J274 is J457's closest sibling) but **no licence file** → all rights reserved; we can only read it as reference, or ask the author to license it. Ships prebuilt binaries (untrusted, not run) |

### 9. iMac scaffolds
| Project | Commit | Status |
|---|---|---|
| aurora-silicon/mu `iMac24Late2021TwoPortPkg` | `j813-windows` `ae9d28dd` | Machine-generated; sets two SoC IDs; copied M2 Pro notes; never built or booted. **Unsuitable (F)** |
| JamiNeedsSleep `iMacFamilyPkg` | `1932807b` | FADT + framebuffer settings only. Reference at most |

### 10. Asahi Linux (hardware knowledge base)
| Repo | Commit read | Use to us |
|---|---|---|
| AsahiLinux/m1n1 | `5d915bad073d` (2026-11-26) | Stage-1 loader (installed via asahi-installer flow); `src/nvme.c` (~550 lines) = compact ANS reference; TIPD power-up `src/usb.c`. **GPL-2.0 for post-relicense code; older code MIT** [V] |
| AsahiLinux/linux (asahi) | `201be96df565` (2026-11-16) | `t8103-j457.dts` (board truth: PCIe port 1 disabled, Wi-Fi module "santorini", no speaker amps declared), AIC/DART/ANS/DWC3/ATC/DCP/AGX drivers as protocol documentation. GPL-2.0, **read for understanding only** |
| AsahiLinux/asahi-installer | `0259acb983e7` | Reference implementation of the stub-container + 1TR + `kmutil configure-boot` flow; firmware extraction. MIT |
| AsahiLinux/speakersafetyd, asahi-audio | `a87e6da5`, `f8f20535` | J457 config: "NO VISENSE! TODO" → **speakers disabled even on Linux** |
| AsahiLinux/docs | `91f1406b` | Boot process, partitioning, feature-support (both M1 iMacs: speakers TBA, mics WIP) |

## Cross-cutting conclusions
- **Interrupt controller:** use the existing hypervisor vGICv3 (paulsmir/NT-for-ASi lineage, WatariBoot as reference).
  Do **not** use the HAL-extension route (untested, build-pinned private offsets). No new compatibility layer is needed.
- **Storage:** vNVMe bridge (exists) for first boot; AppleAns StorPort (paulsmir) as the native path.
- **J457 board support is the critical missing piece** and is the first development item for this project.
