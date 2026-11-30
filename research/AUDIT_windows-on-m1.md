# Audit: paulsmir/windows-on-m1 (vs. target iMac21,2 / J457)

Audit date: 2026-11-30. Auditor: source audit, read-only (no build scripts or binaries executed).
Legend: **[V]** = verified by me from source / git objects / GitHub API; **[D]** = stated in the project's own docs or ledgers (claimed, not independently reproducible here); **[I]** = my inference.

## 1. Identity

| Item | Value |
|---|---|
| Repo | https://github.com/paulsmir/windows-on-m1 (not a fork; created 2026-08-03; 63 stars, 5 forks; MIT) [V] |
| Default branch / HEAD | `main` @ `6c656732118a7222249590b5073f6489445714d3`, 2026-11-07 16:50 +0100, "README: native SSD driver (AppleAns) and the GPU memory-latency finding" [V] |
| Last push | 2026-11-28 (branch `gpu/memory-latency` @ `12c8e7080`) [V] |
| History | 8,761 commits on main, 11,355 across all refs, 2026-08-03 → 2026-11-28; effectively one author ("pavel"), "developed with substantial help from AI coding assistants" (README) [V] |
| Branches | main + 29 remote work branches (`integration/ad04-windows-compiler`, `gpu/memory-latency`, `pkg/next`, `ans/bounce-t3`, `arch/*`, `exp/*`, …) [V] |
| Tags | `j313-8core-native-input-v1` (7f8492ed, 2026-08-25), `j313-native-input-v1` (f0066ed1), `stable-j313-4e-apple-input-scaffold-20260823` (aba4549d), ~45 `archive/exp/*`/`archive/build/*` [V] |
| Releases | **none** (GitHub API returns 0 releases; no prebuilt boot.bin or driver packages published) [V] |
| Submodules | `m1n1_windows` → github.com/paulsmir/m1n1_windows @ `882985fb47bc` ; `mu` → github.com/paulsmir/apple_silicon_platforms_mu @ `4ffc47444fce` [V] |

Local clones (this workspace): `upstream/windows-on-m1` (full), `upstream/m1n1_windows` (full, detached at pin), `upstream/mu_apple_silicon` (blobless, detached at pin; nested submodules NOT fetched).

### Submodule lineage [V]
- **m1n1_windows**: GitHub fork of `NT-for-ASi/m1n1_windows` (amarioguy / Arminder Singh, AppleWOA) which itself is Asahi m1n1. 2,771 commits; Asahi authors (marcan 1093, Lina 473, Janne 243, Sven 148…), amarioguy ~52, Adrian Dumitru (vGIC fixes), pavel 254. Pinned commit `882985fb` (2026-11-07) is **not on m1n1 `main`** (main is at `9cd80ac6`, 2026-08-25); it lives only on `exp/m1n1-ans-direct-slc`, `exp/m1n1-brokerlock-ans-direct`, `exp/m1n1-s2v3-gc`.
- **apple_silicon_platforms_mu**: fork of `NT-for-ASi/apple_silicon_platforms_mu` (amarioguy's Project Mu port; based on WOA-Project mu_andromeda_platforms). 426 commits, amarioguy ~340, pavel 43. Platforms present: MacBookAirMid2020 (J313), MacBookProLate2020, MacMini2020 (J274), MacStudio2022, MacBookProEarly2023. **No iMac (J456/J457) package.** Only J313 was developed by this project; the others are inherited and stale.
- Nested Mu submodules: MU_BASECORE, Common/MU, Common/TIANO, Common/MU_OEM_SAMPLE all point back into branches of the same Mu fork; plus Microsoft mu_silicon_arm_tiano, mu_feature_dfci, mu_feature_debugger.

### BLOCKER: HEAD is not buildable from public sources [V]
`main` → `mu@4ffc47444` → `MU_BASECORE@636ae5d46b42b6b37d7195f15270999ca620d23d` — **this commit does not exist on GitHub**. Reproduced: `git fetch origin 636ae5d…` → "upload-pack: not our ref"; GitHub API `/commits/636ae5d…` → HTTP 422. Matches open issue **#4** (TienManh08, 2026-11-21, no reply): falling back to `dep/MU_BASECORE-j313` head `dcb182ec` fails because `MdeModulePkg/Library/DxeExitBootServicesGateLibNull` only exists in the unpushed commit. All newest branches (`pkg/next`, `gpu/memory-latency`, `claude/optimistic-williams-06f86e`) share the same broken pin.

Fully reachable (buildable-in-principle) pin sets I verified:

| Root ref | Root commit | m1n1 | mu | MU_BASECORE | Content |
|---|---|---|---|---|---|
| tag `j313-8core-native-input-v1` | `7f8492edecb9` (2026-08-25) | `9cd80ac652ac` | `8b4dc4b4e3ff` | `dcb182ecc8a2` ✓ | 8 cores, vNVMe bridge, USB, AppleInput; no GPU/AppleAns. Docs' "validated checkpoint" (commit `4375edd43c99`, EXP-20260825-072) |
| branch `integration/ad04-windows-compiler` | `4eb0b0e7d43d` (2026-11-07) | `0d3a75b3beb7` | `361a2134b2f7` | `dcb182ecc8a2` ✓ | GPU (WDDM/D3D12) work, **without** the AppleAns/ANS-DIRECT merge |
| `main` | `6c656732118a` | `882985fb47bc` | `4ffc47444fce` | `636ae5d46b42` ✗ missing | GPU + AppleAns native SSD |

## 2. Purpose and architecture

Purpose: native (no macOS VM) Windows 11 ARM64 on the **2020 M1 MacBook Air (J313AP) only**, booting from the internal SSD, with a from-scratch Apple GPU WDDM driver.

It is **not bare metal**. Windows runs as a guest at EL1 under a thin m1n1-based EL2 hypervisor that fakes a GICv3, PSCI, a PCI root and (in recovery mode) an NVMe device [V, ARCHITECTURE.md + m1n1 src]:

```
iBoot (Apple)  ->  Asahi stage-1 m1n1 (from Asahi "UEFI only" install, 13.5 stub fw)
   -> ESP:/m1n1/boot.bin = project m1n1 (EL2 HV) + manifest + compressed Mu FD (J313_EFI.fd)
   -> Mu (Project Mu UEFI, EL1 guest): ACPI (DSDT/MADT/GTDT/PPTT/MCFG/DBG2), GOP, USB xHCI
   -> WindowsAutoBootDxe scans non-removable disks for \EFI\BOOT\BOOTAA64.EFI (copy of bootmgfw.efi)
   -> bootmgfw -> winload -> ntoskrnl (inbox HAL; GICv3 + PSCI ACPI model)
```
- Standalone mode: as above, no second machine (basic system only).
- Assisted mode: a second Mac chainloads m1n1+Mu over USB (`run_uefi.py`, proxyclient), captures UART/vUART/KD/framebuffer. **The GPU driver currently only runs in assisted mode** (README table) [D].

### CPUs / SMP / PSCI / timers [V]
- MADT (`Silicon/Apple/T810XFamilyPkg/AcpiTables/MADT_Static.aslc`) lists 8 GICC entries with T8103 MPIDRs (E-cluster 0, P-cluster 1); PPTT + `_CPC`/efficiency class distinguish Icestorm (class 0) vs Firestorm (class 1). DSDT has ACPI0010 containers CLU0/CLU1.
- FADT: `EFI_ACPI_6_4_ARM_PSCI_COMPLIANT`, SMC conduit; SMCs trapped to EL2; `m1n1_windows/src/hv_psci.c` (1,768 lines) implements PSCI_VERSION/FEATURES/CPU_ON(32/64)/OFF etc. and launches secondary vCPUs on physical cores.
- Timers: GTDT with arbitrary PPI numbers (17 phys / 18 virt; "per-cpu fiq"); Apple's timer FIQs are taken at EL2 and injected as vGIC PPIs (`hv_timer_delivery.c`, `hv_fiq_fast_path.c`). No ACPI _LPI (commented out); no CPU idle states; cpufreq set by m1n1 `cpufreq_init()`.
- Known residual: ~20 s whole-system pauses, historical CLOCK/IPI_WATCHDOG_TIMEOUT (LIMITATIONS.md) [D].

### AIC vs GIC [V]
- **Hypervisor vGIC**, not a HAL extension and not a patched kernel. `src/hv_vgic.c` (2,477 lines, origin amarioguy/AppleWOA, extended by A. Dumitru and pavel) + `hv_vgic_redist.c` emulate GICv3 distributor at IPA 0xF00000000, redistributors at 0xF10000000, ITS 0xF20000000 (36-bit PA platforms), ICC sysreg traps, list registers, SGIs, maintenance.
- Physical AIC interrupts are routed through an explicit table `src/hv_irq_routes.c`: static `{hw 857 -> vINTID 857, level}` (usb-drd1 xHCI), plus generated AGX routes and dynamic routes (ANS 590 -> GSIV 960, Apple input 330 -> 865). Synthetic NVMe INTx = vSPI 64.
- Mu has an `AppleAicDxe` (AIC v1/v2) but the J313 Windows build uses `AIC_BUILD` with vGIC addresses; Windows never sees AIC.

### Memory [V]
`config/j313-guest-layout.json` is the single source for Python/m1n1/Mu: guest RAM 0x850000000–0xA00000000, Mu FD at 0x8510b4000, ADT at 0x851000000, boot-args 0x8533e8000, ramdisk 0x860000000, virtual FB 0x85f000000 **2560×1600 stride 10240**, ECAM 0x690000000, BAR window 0x400000000, low-memory IPA alias 0x100000 → PA 0x8a0100000 (Windows boot manager wants low pages; Apple DRAM starts at 0x800000000). Mu MemoryInitPeiLib reads `/chosen/carveout-memory-map` from the ADT (dynamic). ~5–6 GB of 8 GB usable [D].

### Storage [V]
Two paths:
1. **Recovery/vNVMe bridge** (default historically): `hv_pci.c` + `hv_nvme*.c` expose a synthetic PCIe class 010802 NVMe endpoint; Windows binds inbox `stornvme`; m1n1 executes each command synchronously against the physical ANS2 via its own `nvme.c`/RTKit/SART. ~300 MB/s [D].
2. **AppleAns** — project's own **StorPort miniport, source only** (`drivers/storage/appleans/`, WDM/StorPort, ARM64, WDK 10.0.26100.0, binds `ACPI\APPL0003`, class SCSIAdapter, boot-start, test-signed with the author's own cert). "ANS-DIRECT": m1n1 brings ANS/RTKit up then hands controller MMIO (0x27bcc0000), ASC mailbox (0x277408000) and IRQ 590 to Windows; Windows owns queues/NVMMU TCBs/PRPs. Ledger ANS013-R1 (2026-11-07): 3,433 MB/s seq read, 2,381 MB/s write, 94k 4K IOPS [D]. Present only on `main` (unbuildable, see blocker); not on the reachable integration branch.
No binary .sys ships in the repo.

### USB [V]
- Mu `AppleUsbTypeCBringupDxe` initializes DWC3 in xHCI host mode for `usb-drd%d` read **from the ADT**, but hard-skips index 0 and 2 → only `usb-drd1` is handed to Windows; `usb-drd0` stays with m1n1 for the proxy/debug cable. PHY/ATC/PD left to iBoot/m1n1 (no Type-C PD/role logic, no Thunderbolt/USB4 tunnel).
- DSDT `XHC1`: PNP0D15, MMIO 0x502280000 (1 MB), AIC 857. m1n1 keeps DART (0x502f00000/0x502f80000) configured/bypassed across ExitBootServices (`hv_xhci_handoff.c`, constants in `hv_vgic.c` named `J313_*`). Windows uses inbox USBXHCI.
- **One USB-C port usable by Windows**; USB keyboard/mouse/installer via a hub on that port.

### Display / GPU [V]
- Firmware & fallback: Mu GOP over a reserved **2560×1600 XRGB** RAM framebuffer; Windows uses Basic Display (MSBDD). m1n1 streams it to the host (assisted) and/or maps it into DCP scanout (physical).
- m1n1 DCP "IOMFB full owner" (`src/dcp.c:601 dcp_iomfb_owner_supported`) **refuses unless `adt_is_compatible("J313AP")` and OS firmware == 13.5** and disp0 is internal.
- GPU: own WDDM KMD `AppleAgx` (`drivers/apple-agx/windows`, binds `ACPI\APPL0002`, Display class) + D3D12/D3D11 UMD + Mesa (gitlab mesa @ `9aa1215f878b`, Asahi AGX compiler, DXIL→NIR) + OpenGL 2.1 ICD. Hypervisor brokers GPU page tables (`hv_agx_*`, 16K vs 4K pages). Contract `config/j313-agx.json` pins platform J313, firmware G13/V13_5, J313 ADT identity hash, AIC IRQs 563–579. Claimed D3D12 FL 12_1, GravityMark ~68 % of macOS [D]. Assisted-mode only.

### Input [V]
`AppleInput` KMDF driver (source) for the Air's SPI3 keyboard/trackpad (`config/j313-apple-input.json`: SPI 0x23510c000, GPIO pins 195/13, AIC 330). Irrelevant to iMac.

### Not implemented [V/D]
Wi-Fi/BT (no real PCIe exposed to Windows at all — only the synthetic root), Ethernet, audio, camera, sleep/hibernate, battery/SMC, external display, Secure Boot (`SECURE_BOOT_ENABLE=FALSE`), production signing (test-signing on).

## 3. Build system and macOS arm64 [V from docs/scripts, not executed]
- `scripts/build-standalone.sh` (hybrid): Mu built via `stuart` inside an Ubuntu 24.04 arm64 Docker container (`Dockerfile.build`; pinned Mu lacks BaseTools for MacOs-ARM-64); both m1n1 stages built natively on macOS with Homebrew LLVM **exactly "Homebrew clang version 22.1.8"** + rustup `aarch64-unknown-none-softfloat`; Python 3.10–3.12. Outputs `dist/j313/{release,debug}/boot.bin`, `m1n1.macho`, `J313_EFI.fd`, `MANIFEST.json`, `SHA256SUMS`.
- Supported host per BUILD.md = Apple Silicon macOS + Docker/Colima → **yes, firmware side builds on macOS arm64**, but only for a revision whose submodule pins are reachable (not `main`).
- Windows drivers (AppleAns, AppleInput, AppleAgx, UMDs, Mesa): `.vcxproj`, `WindowsKernelModeDriver10.0`, ARM64, WDK 10.0.26100.0 → require Visual Studio + WDK on Windows; **cannot build on macOS**. Test-signing required.
- Binaries in tree: only investigation artifacts — `investigation/artifacts/EXP-20260814-04{4,5}/m1n1.macho` (Mach-O arm64e) and `J313_EFI.fd` (`file`: "Linux kernel ARM64 boot executable Image") — old J313 debug builds; three x86-64 PE test exes under `investigation/evidence`. No Windows driver binaries.

## 4. Test evidence
- **Physically tested only on one J313 MacBook Air** owned by the developer [D: README, LIMITATIONS.md, INSTALL.md "Validation status", STABLE_8CORE_INPUT.md]. No QEMU testing (the only QEMU artifact is an inherited `BootLaunchAppQemu.inf`) [V]. No other Mac mentioned anywhere in docs [V grep].
- Evidence form: a 74k-line ledger `investigation/EXPERIMENTS.md` with preregistered hypotheses, artifact hashes, results (e.g. EXP-20260825-072 8-core checkpoint; ANS011-R1 / ANS012-R4 / ANS013-R1 on 2026-11-07) [V exists; contents D].
- GitHub issues/PRs [V via API]: #1, #2, #3 are the author's own merge PRs (no external review). #4 is the only external report: **build failure** (missing MU_BASECORE pin), unanswered. **No third-party report of a successful boot on any machine.**
- Forks attempting other machines [V via compare API, results unverified]: `ElfariaKensington/windows-on-m1-pro` (+50 commits, J316s M1 Pro 16"; "gate J313 launch paths"); `Liamsitbon/HackWinDos` (+74, J413 M2 Air, "AIC2 contracts"). Nobody has attempted J456/J457.

Status per docs' own taxonomy: 8 cores + vNVMe + USB + OOBE + desktop + RDP = validated (assisted and standalone cold boot on dev J313); standalone release profile "requires its own cold-boot qualification"; physical-panel full desktop validated on dev machine; GPU = assisted only [D]. Note LIMITATIONS.md is stale (still says "no accelerated GPU driver").

## 5. Per-component table

| Component | Source / binary | Status (on J313) | J457 compatibility | Changes needed for J457 |
|---|---|---|---|---|
| Stage-1 chain (iBoot→Asahi m1n1) | Asahi installer | [D] works | [I] Asahi supports J457; same flow | Run Asahi "UEFI only" install on iMac; stub fw 13.5 |
| m1n1 EL2 HV core, stage-2, low-mem alias | source (MIT) | [D] validated | [I] SoC-level (T8103) — largely portable | Re-derive layout if iBoot carve-outs differ (bigger 4.5K FB) |
| Standalone preflight "golden contract" | source | [D] validated | **[V/I] will fail**: `hv_launch_golden_j313.c` hard-codes `ram_size=0x18f708000`, mapping/IRQ-route sets, J313 ADT digest; BOOT_RAM_SIZE is EXACT-checked | New J457 golden or bypass; regenerate from a J457 run |
| vGIC (GICv3 emu) | source | [D] validated, ~20 s stalls | [I] SoC-level, portable | none beyond IRQ route table |
| IRQ routes | source (`hv_irq_routes.c`, generated headers) | [D] | [I] AIC numbers are T8103-wide (857 xHCI, 590 ANS, 563–579 AGX) | Re-verify against J457 ADT; drop input route 330 |
| PSCI / SMP / 8 cores / efficiency classes | source | [D] validated 8 cores | [I] identical MPIDRs/clusters on T8103 | none expected |
| Timers (GTDT, FIQ→PPI) | source | [D] | [I] portable | none |
| Mu firmware (PrePi, PEI mem from ADT, DXE) | source (BSD-2-Patent/MIT, some GPL-2.0) | [D] | Partly ADT-driven; but platform pkg is J313 | New `IMac2021Pkg` (DSC/FDF/DSDT/SMBIOS: model "iMac21,2", J457) |
| DSDT (COM0, XHC1, PCI0/ECAM, CPUs) | source | [D] | [I] addresses are SoC-level → reusable | Remove AINP (APPL0001); keep XHC1 only after confirming which physical port is drd1 |
| Guest layout JSON / Mu PCDs | source (generated) | [D] | **No**: virtual FB fixed 2560×1600 (0xFA0000 B) vs iMac 4480×2520 (~45 MB) | New layout (larger FB window) or keep 2560×1600 and rely on DCP scaling [I] |
| USB (DWC3 drd1 → inbox xHCI) | source | [D] validated | [I] Likely works (same DWC3/DART/IRQ); only one rear port for Windows | Map drd0/drd1 to physical iMac ports; no USB4/TB, no PD logic |
| vNVMe bridge (stornvme) | source | [D] validated, ~300 MB/s | [I] ANS2 block identical on T8103; NAND vendor abstracted by ANS fw | none expected; partition layout differs |
| AppleAns StorPort miniport | **source only**, own test cert | [D] ANS013-R1 3.4 GB/s; only on unbuildable `main` | [I] same controller/IRQ | Needs missing MU_BASECORE commit or backport; `PcdAnsInstalledEspStartLba=0x1D5AF00`/ESP GUID are hard-coded to dev's disk |
| Display GOP + Basic Display | source | [D] validated | Partially: GOP size J313-specific | See layout row |
| DCP physical scanout (IOMFB owner) | source | [D] validated | **No**: gated on `J313AP` + fw 13.5 (`dcp.c:601`, `display.c:366`) | Port DCP mode-select/timing for 4480×2520 (parade DP855 path unknown) |
| GPU WDDM (AppleAgx + Mesa UMD) | source; Mesa pinned | [D] D3D12 runs; **assisted only** | [I] same G13 7-core GPU, but contract pinned to J313 ADT hash | Regenerate `j313-agx*.json` from J457 ADT; standalone path not done upstream |
| AppleInput (SPI kb/trackpad) | source | [D] validated | N/A (iMac has no built-in input) | Exclude; use USB HID |
| Wi-Fi/BT (BCM4378 PCIe), Ethernet | none | not implemented | No | Needs real apcie passthrough + drivers (none exist here) |
| Audio (SSM3515×4, CS42L83, AOP mics) | none | not implemented | No | New work |
| Camera (ISP) | none | not implemented | No | New work |
| Sleep/power mgmt | none | not implemented | No | — |
| Debug (vUART PL011-like, KDCOM, proxy) | source | [D] | [I] portable; uses drd0 port | none |
| Install tooling (`install-esp.sh`, WinPE DISM) | source | [D] | [I] portable; disk ids differ | none |

## 6. Every J313-specific assumption found (and J457 delta)
1. **Board identity**: `HV_J313_TARGET 0x3331334a`, `GOLDEN_J313_TARGET`, `hv_launch_j313.c`, `hv_launch_golden_j313.c` (static ram_base/size, region set, ADT digest, adt_size 0x5941c, IRQ-route set, mappings). J457 ADT/boot-args differ → standalone preflight expected to fail [V code, I outcome].
2. **DCP ownership**: `adt_is_compatible(adt,0,"J313AP")` + `os_firmware==V13_5` hard gate [V].
3. **Panel**: 2560×1600 GOP/virtual FB (`config/j313-guest-layout.json`, Mu PCDs, `HV_CONTRACT_REGION_FRAMEBUFFER size 0xfa0000`) vs J457 4480×2520 [V].
4. **USB port mapping**: drd0 = proxy, drd1 = Windows; Mu skips drd0/drd2; DSDT XHC1 0x502280000 / AIC 857; DART 0x502f00000/0x502f80000 (`J313_*` macros in `hv_vgic.c`, `run_uefi.py` tracer). Addresses are SoC-level [I], but physical port identity on the iMac back panel must be checked [I].
5. **Input**: `config/j313-apple-input.json` (SPI3 0x23510c000, GPIO 195/13, AIC 330, vINTID 865), DSDT `AINP`/APPL0001 always included; m1n1 only arms it if `/arm-io/spi3/ipd` exists (absent on iMac → skipped) [V].
6. **ANS**: `config/j313-ans.json` (controller 0x27bcc0000, ASC 0x277400000/0x277408000, SART 0x27bc50000, IRQ 590 → GSIV 960) — T8103 SoC values, "live_adt_verified: false" [V]; installed-boot ESP LBA `0x1D5AF00`, 0x20000 blocks, fixed ESP GUID in `MacBookAirMid2020.dsc` — dev-disk-specific [V].
7. **GPU**: `config/j313-agx*.json` platform "J313", ADT identity hash `c57d4c0d…`, fw V13_5, IRQs 563–579 [V].
8. **Memory**: guest RAM end / carve-outs measured on J313 (RAM size in golden); Mu `PcdSystemMemorySize 8GB` (OK for this 8 GB iMac) [V].
9. **SMBIOS**: "MacBook Air (Mid 2020)", MacBookAir10,1 [V].
10. **PMGR**: no hard-coded PMGR addresses found in HV code; power domains come from ADT via m1n1 (assisted mode traps a few PMGR/CPU-start pages in Python) [V grep, I completeness].
11. **Air-only peripherals assumed absent/ignored**: no PCIe passthrough (so iMac Wi-Fi/BCM5701 slot irrelevant), no audio, no battery [V].

## 7. Licenses [V]
Root: MIT (© 2026 paulsmir). m1n1_windows: MIT (Asahi), HV files MIT or (BSD-2-Clause-Patent OR MIT). Mu fork: BSD-2-Clause-Patent / MIT; ~20 files "(BSD-2-Clause-Patent OR MIT) AND GPL-2.0(+)" or "GPL-2.0+ OR MIT" (Asahi-derived) — GPL obligations apply to those Mu modules. Drivers: MIT; Mesa MIT. AppleAns docs state Linux `apple.c` (GPL-2.0) consulted as protocol evidence, not copied [D]. Apple firmware not redistributed (loaded from the Asahi stub at boot) [I].

## 8. Limitations / risks
- HEAD unbuildable from GitHub (issue #4); newest features (AppleAns) only on unbuildable pins.
- Single developer, single machine, no releases, no external confirmation.
- Requires test-signing; Secure Boot off; Windows owns the raw SSD path — firmware/HV bugs can corrupt macOS partitions (README warning).
- Hypervisor-based: vGIC emulation overhead, ~20 s stalls, 2–3 GB RAM lost to reservations, GPU memory latency 9–12× macOS (README/ledger).
- Heavy machine-contract design ("fail closed" on any deviation from J313 golden state) — good for safety, hostile to porting.
- Docs partly stale (LIMITATIONS.md vs README).

## 9. Verdict
This is the most complete public native-Windows-on-M1 effort I have seen, and the architecture (m1n1 EL2 hypervisor + vGICv3 + PSCI + Project Mu UEFI + inbox stornvme/xHCI, later own StorPort and WDDM drivers) is sound and **largely SoC-generic for T8103** — CPU, vGIC, timers, PSCI, ANS, USB-DWC3, DART and AGX blocks are the same silicon on J457. However, it is **J313-only by construction**: board identity, golden launch contracts (RAM size, mappings, IRQ set, ADT digest), panel geometry, DCP ownership gate, Mu platform package and GPU contracts are all pinned to the developer's MacBook Air. Nothing has been tested on any other Mac (no QEMU, no third-party success reports).

For our iMac the realistic plan is: base on the **reachable** tag `j313-8core-native-input-v1` (root `7f8492ed`, m1n1 `9cd80ac6`, mu `8b4dc4b4`, MU_BASECORE `dcb182ec`) — or `integration/ad04-windows-compiler` if GPU is wanted — create an iMac Mu platform package, regenerate the guest layout (framebuffer), relax/regenerate the golden contract from a J457 boot, drop AppleInput, verify drd0/drd1 physical port mapping, and accept Basic Display (or port DCP to 4480×2520). Expected first milestone on J457: Windows desktop over Basic Display with USB HID on one rear port and vNVMe storage, assisted-mode first. Wi-Fi/BT, Ethernet, audio, camera, sleep: no help from this repo. Do not base work on `main` until MU_BASECORE `636ae5d` is published.
