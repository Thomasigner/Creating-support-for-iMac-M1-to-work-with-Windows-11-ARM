# Audit: GitHub org NT-for-ASi (formerly "AppleWOA")

Audit date: 2026-11-30. Target: iMac21,2 / J457AP / Apple M1 T8103 (B1). We cloned every repo, read the code, did not build it and did not run any of it.

Legend: **[V]** = verified from code, git or API in this audit. **[I]** = inference or analysis that has not been checked on hardware.

Local clones (all under `upstream/`). Each was cloned without submodules. PR heads were fetched as `refs/remotes/pr/*`.

| Clone | Notes |
|---|---|
| `ntasi-apple_silicon_platforms_mu` | full history, plus 17 PR refs |
| `ntasi-m1n1_windows` | full history, plus PR refs. A remote `asahi` points at AsahiLinux/m1n1 `main` @ `5d915bad` (2026-11-26) for the diff. |
| `ntasi-apple_silicon_nt_drivers` | full history |
| `ntasi-github` | org profile |
| `ntasi-arm-trusted-firmware-apple` | blobless (`--filter=blob:none`), full commit history |
| `ntasi-nt-for-asi.github.io` | blobless, full commit history |

---

## 0. Executive summary

1. **[V] There is no iMac / J457 / J456 platform on any branch.** The only iMac artefact is closed, unmerged PR #17, "Added iMacFamilyPkg" (2025-10-31). It contains only a family `.dec`, a `.dsc.inc` that hardcodes the 4480x2520 framebuffer PCDs, and a FADT copied from MacMiniFamily. It has no buildable `iMac2021Pkg` (no `.dsc`, `.fdf` or `PlatformBuild.py`) and no DSDT.
2. **[V] Only the M1 (T8103) is covered by shared silicon code** (`Silicon/Apple/T810XFamilyPkg`), through three boards:
   - `MacMini2020Pkg` (J274)
   - `MacBookAirMid2020Pkg` (J313)
   - `MacBookProLate2020Pkg` (J293)

   **[I]** J293 is the closest template for J457: it has two TB/USB-C DWC3 ports (`XHC0` @0x382280000 IRQ 777, `XHC1` @0x502280000 IRQ 857) and an internal panel.
3. **[V] How Windows gets interrupts: an emulated GICv3 inside the m1n1 hypervisor, not native AIC.**
   - m1n1_windows runs as an EL2 hypervisor and emulates a GICv3 distributor at 0xF00000000, redistributors at 0xF10000000 and an ITS at 0xF20000000. These are the 36-bit-PA SoC addresses.
   - It uses the M1's hardware vGIC CPU interface (ICH_LR list registers) to inject AIC IRQs and timer FIQs (INTID 17/18) into the guest.
   - It traps SMCs to emulate PSCI.
   - UEFI and Windows run as the EL1 guest. The MADT describes this virtual GIC.
   - A native-AIC route through a HAL extension exists only as untested WIP on the branch `apple_silicon_nt_drivers:aic_hal_ext`. It hardcodes offsets for build 26100.1 only.
4. **[V] Booting currently needs a second computer.** The hypervisor is driven by the m1n1 Python proxyclient over USB (`run_guest.py --raw <FD>`). Mu issue #5 (maintainer, 2025-05-30) and the site FAQ both state this. The org profile says the project is "being tweaked to remove dependence on a computer". No standalone HV boot mode exists in the code.
5. **[V] Storage: the internal ANS NVMe is not supported by UEFI or Windows.**
   - `AppleNANDStorageDxe` is a 597-byte stub.
   - The NT `ans_driver` branch is a WDM skeleton that only maps resources; its ISRs return FALSE.
   - Boot is USB only. The UEFI brings up USB 2.0 on one DWC3 controller (`usb-drd1`; `usb-drd0` is skipped as the DFU port).
6. **[V/I] Physical-hardware evidence is self-reported and M1 Mac mini / MBA class.**
   - The project status page (site history, 2025-12-30) states: "Windows 11 Build 26100 (24H2) — WinPE Boots successfully, Full Windows mostly boots (USB boot only for now)".
   - The FAQ (2026) states "Windows barely booting … very slowly … Windows to Go boots", with a second machine required.
   - There are no logs, CI or test artefacts in the repos. Everything targets real Apple hardware; nothing targets QEMU.
7. **[V] Build hosts:**
   - Mu: Linux only (stuart + CLANGPDB + `aarch64-linux-gnu-` binutils). macOS is "should be possible but … weird issues with stuart"; Windows is "planned".
   - NT drivers: Visual Studio 2022 17.14 + WDK, ARM64, WDM `.vcxproj`. This needs a Windows host.
   - m1n1: upstream already builds on macOS/clang.
8. **[V] Project policy:**
   - The maintainer rejected PR #6 for using generative AI and follows the Asahi "slop" policy.
   - The latest m1n1_windows commit is titled "remove the ai slop pointer files" (it deletes AGENTS.md, CLAUDE.md and GEMINI.md that came in from upstream).
   - **[I]** AI-assisted patches from this team are unlikely to be accepted upstream. Plan to keep any fork local.

---

## 1. Org inventory (API `GET /orgs/NT-for-ASi/repos`, 2026-11-30)

| Repo | Fork? | Default branch / HEAD | Last push | License (API) | Open issues/PRs |
|---|---|---|---|---|---|
| apple_silicon_platforms_mu | no | main @ `861dcc490c564bd362197fdd7c30fcf4f7cafd15` (2026-09-06) | 2026-09-08 | BSD-2-Clause | 4 |
| m1n1_windows | yes (AsahiLinux/m1n1) | main @ `6dcca4760cd5b1634f3b52f8f741322d6866d991` (2026-08-25) | 2026-08-25 | MIT | 0 |
| apple_silicon_nt_drivers | no | main @ `5fc3fe63a889f0b0a15d094037812fd14fee476f` (2025-08-27) | 2026-08-10 | none (README says MIT / GPL-2.0) | 1 |
| arm-trusted-firmware-apple | yes (TF-A) | master @ `d557aaec77be42bf16472cc143d38afe4f935ec5` (2023-06-16) | 2023-06-19 | NOASSERTION (TF-A BSD-3) | 0 |
| nt-for-asi.github.io | no | master @ `76abd81d3db4377823a2156041cb4a87f2c0ce62` (2026-06-07) | 2026-06-07 | none | 0 |
| .github | no | main @ `1f4862638acd6b81b170c0dce65dc6ebb6e0a754` (2026-05-09) | 2026-05-09 | none | 0 |

Maintainers listed in the org profile are Arminder Singh (amarioguy, lead), graphine27 (= Adrian Dumitru in the commits) and zx (48cf). Discussion happens mostly on Discord.

---

## 2. apple_silicon_platforms_mu (UEFI, Project Mu)

**URL:** https://github.com/NT-for-ASi/apple_silicon_platforms_mu
**HEAD:** `861dcc490c564bd362197fdd7c30fcf4f7cafd15`, 2026-09-06, "do not reset on memory type information change". There are 386 commits on main, 419 across all refs. Activity peaked in 2025-10 (37 commits); since 2026-01 it has been about 1–5 commits per month.

### Branches [V]

| Branch | Head | Date | vs main (ahead/behind) | Content |
|---|---|---|---|---|
| main | 861dcc4 | 2026-09-06 | — | |
| feature/dart_updates | 14e1ac6 | 2026-07-19 | +2/−3 | deprecates old DART driver, imports SMMU DXE as a template (+6730 lines) |
| refactor/fdf_consolidation | 611d206 | 2026-07-08 | +4/−4 | FDF simplification, removes ArmGicArchLib dependency |
| feature/csrt | 9abdd2d | 2026-01-22 | +2/−15 | **CSRT for T602x only** (AIC descriptor for the HAL extension) |
| staging/smp | f934ed7 | 2025-12-16 | 0/−35 | merged (PR #20) |
| feature/kdnet_from_usb | b47084a | 2025-11-10 | +5/−37 | KDNET-over-USB DBG2 and ITS in the MADT, **T602x (MBP 2023) only** |
| feature/usbfunctionio | e351b0e | 2025-11-08 | +1/−38 | UsbFunctionIo protocol for KDNET |
| staging/graphine27_changes | 9237829 | 2025-10-22 | 0/−48 | merged |
| refactor/aicv1 | 0969eca | 2025-09-03 | +9/−73 | **AICv1 DXE at "feature parity with AICv2"** (+492 lines in AppleAicV1Dxe.c). Not merged. Relevant to M1. |
| fixes/t8103_pcie_defs | 9ee4253 | 2025-09-04 | 0/−70 | merged (PR #10) |
| bugfix/dbg2_acpi_tables | 78c3143 | 2025-09-03 | 0/−72 | merged (PR #9) |

### Submodules [V] (pinned gitlinks at HEAD, not cloned)

| Path | URL | Pinned commit |
|---|---|---|
| MU_BASECORE | https://github.com/Microsoft/mu_basecore.git | ba9f76c16f0f170d233f25ffb52e6ab66d7873c2 |
| Common/MU | https://github.com/Microsoft/mu_plus.git | aea10a3baca8e48cfe76d869fa88460eadc5cfce |
| Common/TIANO | https://github.com/Microsoft/mu_tiano_plus.git | 50e18df38333cc220f5b8d30cd9946a7bd384c30 |
| Common/MU_OEM_SAMPLE | https://github.com/Microsoft/mu_oem_sample.git | 79efd1522566cca0169870addba3d57c3224694a |
| Silicon/ARM/TIANO | https://github.com/Microsoft/mu_silicon_arm_tiano.git | bd7850321a762c1eb2f0a3b11bcac0265c863741 |
| Common/MU_DFCI | https://github.com/microsoft/mu_feature_dfci.git | 9e06f210708c23257b3d57ff5ad02af02cdca1d5 |
| mu_feature_debugger | https://github.com/microsoft/mu_feature_debugger.git | cf5dadba437b32475eef22059496c051c1fe0386 |

`pip-requirements.txt` pins edk2-pytool-library 0.21.8, edk2-pytool-extensions 0.27.6 and edk2-basetools 0.1.39. Open issue #22 (maintainer, 2026-05-19) says the 202405/202502 Mu upgrades broke the build ("Fix the general build issues"). **[I]** A HEAD build may not succeed without fixes.

### Layout [V]

`Platform/` contains:
- `MacMini2020Pkg` (J274, Mac9,1(sic), T8103)
- `MacBookAirMid2020Pkg` (J313, T8103)
- `MacBookProLate2020Pkg` (J293, MacBookPro17,1, T8103; added in PR #16)
- `MacStudio2022Pkg` (T6000-family)
- `MacBookProEarly2023Pkg` (T6020)
- family `.dsc.inc` packages for MacMini, MacBookAir, MacBookPro, MacBookProTouchBar and MacStudio

`Silicon/Apple/` contains:
- `AppleSiliconPkg` (common)
- `T810XFamilyPkg` (M1/A14)
- `T600XFamilyPkg` (has `DeviceTree/` .dtsi for M1 Pro)
- `T602XFamilyPkg`
- `T811XFamilyPkg` and `T8122FamilyPkg` (README only)

**No iMac.** PR #17 (`pr/17`, commit `7c426c0` by thehtml5gameguy/JamiNeedsSleep) is closed and unmerged.

### Architecture [V]

- **Entry and hardware info.** The FD is a raw AArch64 image with a Linux-boot-protocol header. FD base is 0x830000000 and size 0x1E00000 for J274.
  - `PrePi/ModuleEntryPoint.S` takes the boot_args pointer in **x4**. m1n1_windows patch `kboot.c: next_stage.args[4] = &cur_boot_args`.
  - `PrePi/AdtParser.c::EarlySetup` copies Apple `boot_args` to `PcdBootArgsPointer` (0x840000000). It copies the **Apple Device Tree (ADT), not an FDT**, to `PcdAdtPointer` (0x840004000).
  - It derives DRAM base/size from boot_args and patches the framebuffer PCDs from `boot_args.video`.
  - `AppleDTLib` (the ADT parser from PR #8) is used by the DART, USB, PCIe, GPIO and MemoryInit code (`dt_get("usb-drd%d")`, `"dart-usb%d"`, `"apcie"`, `"gpio"`, `/cpus/cpu%d`).
  - The site and the maintainer's issue #5 comment (2025-05) mention concatenating m1n1 + a DTB + the FD. The current code path reads the ADT.
- **SMP.** m1n1 patches each CPU's secondary-stack carveout into ADT `/cpus/cpuN/cpm-impl-reg` and the spin-table release address into `reg-private`. MemoryInitPeiLib reserves those carveouts (PR #20). Secondaries are released through PSCI CPU_ON emulated by m1n1. The default is spin-table release: `PSCI_POWER_ON_CPUS_ENABLE` is off.
- **Interrupt controller (build-time switch `AIC_BUILD`).**
  - `AIC_BUILD=TRUE` builds `AppleAicDxe`. **This is the default for all three M1 boards.** On main, the AICv1 path calls `AppleAicV2DxeInit` and `AicV1/AppleAicV1Dxe.c` is a TODO stub. The real AICv1 code is only in `refactor/aicv1`.
  - `AIC_BUILD=FALSE` builds the stock `ArmGicDxe` against the m1n1 virtual GIC. It sets `PcdGicDistributorBase=0xF00000000` and `PcdGicRedistributorsBase=0xF10000000`.
  - Only `MacBookProEarly2023` ships with `AIC_BUILD=FALSE`.
  - **[I]** For Windows on J457 we must build with `AIC_BUILD=FALSE`. The MADT always describes the vGIC, and Windows has no AIC support without the unfinished HAL extension.
- **ACPI (T810X + board).** `CPUAcpiTables.inf` holds `GTDT.aslc`, `MADT_Static.aslc` and `PPTT.aslc`.
  - The MADT is **static GICv3**: 8 GICC entries, GICD, one GICR range of 0x20000×8 and an ITS at 0xF20000000. MPIDRs are 0x0–0x3 (Icestorm, cluster 0) and 0x10100–0x10103 (Firestorm), which matches T8103. The PMU GSIVs are odd and look arbitrary (50, 54…, 34, 38).
  - **GTDT:** the architected timer is described with arbitrary PPIs: NS-phys 17, virt 18, hyp 20, secure 19. m1n1 injects the timer FIQs as INTID 17/18. The watchdog is disabled (`WATCHDOG_COUNT 0`).
  - **[I]** The generic `AppleSiliconPkg/AcpiTables/GenericAcpiTables.inf` holds a second `GTDT.aslc` that is also put in the M1 FDFs. Two GTDTs may be installed.
  - **PPTT** describes 2 clusters × 4.
  - **CSRT** for T810X is an **empty placeholder** (comment only). A CSRT AIC descriptor exists only for T602x, on `feature/csrt`.
  - **DSDT:** CPU containers (CLU0/CLU1), `PNP0D15` xHCI node(s), and `COM0`/`APPL8900` (Samsung UART @0x235200000). DBG2 uses the 16550-compatible "5250" UART subtype (PR #9).
  - **[I] Bug:** every M1 DSDT gives COM0 GSIV **1097**. That is the T600x UART IRQ; T8103 uart0 is AIC 605 in Asahi's t8103.dtsi. INTID equals the AIC hwirq number in m1n1's vGIC (`aic_set_affinity(reg_num + 32 …)` on IROUTER index), so 1097 is out of range for T8103.
- **Framebuffer/GOP.** `SimpleFbDxe` builds GOP from `boot_args.video`. It assumes **32 bpp 8:8:8**.
  - m1n1_windows changes `display.c` to swap to `FMT_BGRA`, but only when m1n1 itself reconfigures the display.
  - **[I]** On J457 the internal 4480×2520 DCP panel will probably keep iBoot's 30-bit (w30r) surface unless m1n1 does a modeset. Colours or stride may be wrong. Verify, or force a modeset.
  - FB size is page-aligned for notched/internal panels. m1n1_windows also disables the notchless-FB carve-out.
- **USB in UEFI.** `AppleUsbTypeCBringupDxe` registers each DWC3 as a NonDiscoverable xHCI.
  - It **skips index 0 and 2** (the DFU port).
  - It relies on **iBoot's USB2 PHY setup** and does no ATC/USB3 tunables, no CD3217 PD and no Thunderbolt.
  - It is paired with `AppleDartIoMmuDxe`, which handles `dart,t8020` (J457 has `dart,t8020`) and `dart,t8110`/`t6000`.
  - The maintainer says (issue #5) that only USB 2.0 devices work.
- **NVMe/ANS.** `AppleNANDStorageDxe` is a stub. `AppleANS2Dxe` is commented out in every FDF and the `FirmwareBlobs/` directory is empty.
- **PCIe.** `AppleSiliconPciPlatformDxe` and the PCI host bridge/bus drivers are **commented out** in the M1 FDFs. The code reads the ADT `apcie` node and has T8103 defaults (`PHY_LANE_CTL`). Wi-Fi/BT (BCM4378) is unreachable.
- **Other drivers** (present, but not judged complete):
  - GPIO (`AppleEmbeddedGpioControllerDxe`)
  - SMBIOS (`SmbiosInfoDxe`)
  - virtual RTC
  - `BootRamdiskHelperDxe` (embedded WinPE ramdisk, commented out in the FDF)
  - `ColorbarsDxe`
  - `AppleBootTimeEmbeddedFirmwareHelperDxe` (xHCI firmware loader, disabled on M1)
  - `AppleArmGxfHvcLib`
  - `AppleUsbFunctionIoDxe` (KDNET, branch)
- **Secure Boot** is disabled (`SECURE_BOOT_ENABLE = FALSE`). Several SecureBoot and TPM libraries referenced under `!if` do not exist in the tree.

### Component table

| Component | Source/binary | Maturity | J457 applicability | Modifications needed |
|---|---|---|---|---|
| PrePi + ADT handoff (AdtParser, AppleDTLib) | source | working on M1 (self-reported) | high (same SoC, same m1n1 handoff) | none expected; check the ADT copy size for J457 |
| MemoryInitPeiLib T810X (static MMIO map, cpm-impl-reg carveouts) | source | working | high | check that the J457 ADT MMIO ranges fall inside the hardcoded map (8 GB at 0x800000000) |
| MADT (static vGICv3, 8 CPUs) | source | working on T8103 boards | high | none for 4+4 cores; requires the m1n1_windows vGIC |
| GTDT / PPTT | source | working | high | check for the duplicate GTDT |
| DSDT | source | minimal | **missing for J457** | new `iMac2021Pkg` DSDT: XHC0/XHC1 as in J293, fix the UART IRQ (605), drop USB-A/Ethernet |
| CSRT (AIC) | source (T602x branch only) | draft | none for M1 | write a T8103 CSRT if the AIC HAL-ext route is pursued |
| AppleAicDxe | source | v2 OK; v1 stub on main, WIP on `refactor/aicv1` | low (use the vGIC instead) | the AIC_MASK_BIT bug (issue #23) |
| ArmGicDxe vs vGIC | upstream Mu | used by T602x | **required** | set `AIC_BUILD=FALSE` |
| SimpleFbDxe (GOP) | source | "Built-in display Working" on J313 (self-reported) | medium | handle the 4480×2520 30-bit format or force a BGRA8888 modeset in m1n1 |
| USB-C DWC3 xHCI (USB2) | source | partial ("only input and partial storage") | medium | J457 has 2 TB ports: one is taken by the m1n1 proxy/DFU, the other boots USB2 media |
| DART (t8020) | source | working for USB | high | none expected |
| ANS NVMe | stub | none | blocks internal-disk boot | full ANS2 + SART + RTKit driver |
| PCIe (Wi-Fi BCM4378) | source, disabled | not working | low priority | enable and test; firmware blobs are needed |
| GPIO, SMBIOS, RTC | source | basic | medium | iMac SMBIOS strings |
| Audio, SMC, PMGR, DCP, AGX | absent | — | none | not in UEFI scope |

### Build/host requirements [V]

`Docs/BUILDING.md` requires:
- Linux with `uuid-dev clang llvm gcc-aarch64-linux-gnu lld git`
- Python venv, `stuart_setup/update/build -c Platform/<Pkg>/PlatformBuild.py TOOL_CHAIN_TAG=CLANGPDB`
- environment `CLANGPDB_BIN` and `CLANGPDB_AARCH64_PREFIX=aarch64-linux-gnu-`

Only DEBUG is tested. Building on macOS arm64 is untested ("weird issues with stuart"). **[I]** Use a Linux container or VM (aarch64 Linux on this Mac works) rather than fighting stuart on macOS. The full Mu submodules are several GB, so mind the disk.

### Test evidence

- **[V]** Issues #1–#5 and the maintainer comments (2024-01 to 2025-05) describe:
  - UEFI booting from USB 2.0 media
  - WinPE ramdisk creation
  - a second Linux machine required
  - "can't boot fully into Windows" as of 2025-05
- **[V]** PR #16: "Changes have been tested to work" (J293).
- **[V]** PR #20: SMP fix "makes Windows able to initialize P clusters".
- **[V]** The README Status section is stale: it says it "hangs on the handoff between bootloader and kernel".
- **[V]** The site (2025-12-30) says 26100 WinPE boots and full Windows "mostly boots", USB only, on J274 and J313 (27%).
- No logs, screenshots, CI or QEMU configs are in the repo.

### Issues/PRs [V]

There are 23 numbered items. Open ones:
- #23: AIC_MASK_BIT bug, filed 2026-10-12 by a third party
- #22: Mu modernization list
- #19: README PR
- #5: "Booting the created FD"

### Licenses [V]

The LICENSE file is the BSD-2-Clause-Patent text. The README says code is "BSD-2 or MIT", and Asahi-derived files are "(MIT OR BSD-2-Clause) AND GPL-2.0". Examples of the latter: AppleUsbTypeCBringupDxe, AppleDartIoMmuDxe, AppleSiliconPciPlatformDxe and the GPIO driver, which are based on U-Boot/Linux. **[I]** Any distributed FD that includes them is GPL-encumbered.

### Limitations / verdict

This is the only public UEFI-on-Apple-Silicon-for-Windows codebase, and the T8103 core is directly reusable for J457: PrePi, ADT, the memory map, the static MADT/PPTT/GTDT and DART t8020. It is prototype quality. There is no NVMe, no PCIe, USB2 only and no iMac package. The default M1 config (`AIC_BUILD=TRUE` with an AICv1 stub) is not the Windows path. The build is reportedly broken against current Mu.

**Verdict [I]:** use it as the base. Fork `MacBookProLate2020Pkg` into `iMac2021Pkg` with `AIC_BUILD=FALSE`, an iMac DSDT (XHC0/XHC1, UART IRQ fix) and FB format handling. Expect to repair the Mu submodule build first.

---

## 3. m1n1_windows (m1n1 fork with hypervisor vGIC/PSCI)

**URL:** https://github.com/NT-for-ASi/m1n1_windows
**HEAD:** `6dcca4760cd5b1634f3b52f8f741322d6866d991`, 2026-08-25, "remove the ai slop pointer files"
**Submodule:** `artwork` → https://github.com/AsahiLinux/artwork.git @ `80d14f8b6f485b310e305a84b4b806361518ddd1` (the `rust` dir is in-tree; upstream m1n1 dropped its rust submodule)
**Tags:** v1.0, v1.0.1 and v1.0.2 are inherited from upstream.

### Branches [V]

| Branch | Head | Date | Merge-base with Asahi main | Ahead / behind Asahi |
|---|---|---|---|---|
| main | 6dcca47 | 2026-08-25 | 53f8ee9b (2026-08-17) | 112 / 180 |
| staging/m1n1_upstream_fast_forward_08_22_2026 | 65f51c7 | 2026-08-22 | 53f8ee9b | merged via PR #4 |
| bugfix/vgic_fixes | 1b3f004 | 2026-08-06 | faa73cd8 (2025-08-27) | 107 / 418. Unique: **extended SPI support in the emulated GICD** and TID3 trap. TID3 was later re-landed on main. |
| staging/smp | 1e5adc1 | 2025-11-17 | faa73cd8 | merged (PR #3) |
| staging/graphine27_debugging_changes | 410cd52 | 2025-10-18 | faa73cd8 | merged (PR #2). Includes "comment some code that does not work for T810X". |
| trap_bits_documentation_update | cb96241 | 2023-03-06 | — | HACR_EL2[56] documentation |
| origin/hv_raw_bin_support | ebab353 | 2022-06-21 | — | old raw-binary HV loading (now upstream `run_guest.py --raw`) |
| hv_raw_bin | 25adf67 | 2022-07-13 | — | same, old |
| hv_xnu_sym_errata_fix | e847238 | 2022-08-25 | — | old |
| darwin, dcp-clusterfuck, kboot-fw, mmu, rust | 2021–2022 | — | — | stale upstream branches carried in the fork |

### Patch summary vs upstream (main vs merge-base `53f8ee9b`): 43 files, +6591/−44 [V]

- **`src/hv_vgic.c` / `hv_vgic.h` (+2570): emulated GICv3.**
  - Distributor, redistributors and ITS are trapped MMIO at 0xF00000000, 0xF10000000 and 0xF20000000 on 36-bit-PA SoCs such as T8103/T8112. 42-bit SoCs use 0x5000000000 and up.
  - Uses the hardware ICH_* CPU interface: 8 list registers, 5 priority bits, no extended SPI on M1/M2.
  - A 3-queue injector drains timers, then SGIs, then IRQs.
  - IROUTER writes are mirrored to AIC v1 per-IRQ CPU targets (`aic_set_affinity`, v1 only).
  - INTID equals the AIC hwirq number.
- **`src/hv_exc.c` (+815):**
  - AIC IRQ and timer FIQ (CNTP/CNTV) injection as vINTID 17/18
  - LR maintenance
  - re-masking AIC lines on EOI
  - ICC sysreg handling
  - TID3 ID-register emulation, so the vanilla ArmGicDxe sees a GIC
  - PMUv3 → Apple PMC redirection in C
- **`src/hv_psci.c` / `hv_psci.h` (+2167):** a port of TF-A's PSCI for SMC traps.
  - Covers CPU_ON/OFF/SUSPEND, SYSTEM_OFF/RESET, FEATURES and MEM_PROTECT.
  - Power-domain trees exist for **T8103**, T6000 and T6020 only.
  - CPU_ON by default just releases m1n1's spin table.
  - **[V]** Bug: the Python `hv_psci_turn_on_cpu()` drops its arguments.
- **`src/chickens/firestorm.c` and `icestorm.c`:** *set* `HID1_TRAP_SMC`, where upstream clears it, so SMCs trap to EL2 on M1 cores. The standard `HCR.TSC` is used on M2 and later.
- **`src/hv.c`:**
  - HCR adds TSC and TID3 (in vGIC builds); E2H is not used
  - sets HACR_EL2 bit 56
  - calls `hv_psci_init` and `hv_vgicv3_init`
  - SPRR is enabled unconditionally (in Python)
- **`src/kboot.c`:**
  - passes `&cur_boot_args` in x4 to the payload
  - adds `kboot_prepare_adt()`, which writes stack carveouts into `cpm-impl-reg` and spin-release addresses into `reg-private`, and maps the ADT copy for EL2 at 0xF30000000 (36-bit)
  - page-aligns the FB size
  - disables the notchless-FB logic
- **`src/smp.c`:** `smp_get_id(mpidr)`, plus `smp_get_release_addr(cpu, from_adt)`.
- **`src/aic.c`:** `aic_set_mask`, plus `aic_set_affinity` (v1 only).
- **`src/display.c`:** the swap surface uses BGRA instead of w30r.
- **`src/hv_smmu.c`, `hv_vtpm.c`:** stubs (fake SMMU, vTPM). `ENABLE_SMMU` is off.
- **`config.h`:** `ENABLE_VGIC_MODULE` on, `PSCI_POWER_ON_CPUS_ENABLE` off, `ENABLE_SMMU` off.
- **proxyclient (Python):**
  - Windows-host compatibility (signals, pyreadline3, COM port, `platform.uname`)
  - a large PMUv3-to-Apple-PMC MSR emulation (Windows needs PMCCNTR)
  - `handle_smc` PSCI dispatcher calling new proxy ops 0xc11–0xc19
  - `run_guest.py` heap raised from 128 MB to 768 MB
- **Reverted:** an experimental vUART/proxy for Windows guests (d8c61748).

**Chainloading [V]:** there is no new chainload mechanism. The documented flow is m1n1 (stage 1) → proxy → `proxyclient/tools/run_guest.py --raw <UEFI FD>` from a host over USB. Every exception and MSR trap path that the Python proxyclient handles needs the host connected. The org profile confirms that removing the host dependency is still in progress.

**[I] J457 relevance:**
- T8103 is fully covered (PSCI tree, 36-bit vGIC map, AICv1 affinity).
- J457 needs one USB-C port for the proxy, cabled from a second Mac or Linux box.
- Debug UART on the iMac is only reachable via USB-C VDM serial from a second Apple Silicon Mac (macvdmtool) or m1n1's USB gadget.
- The FB-format and notch hacks need checking against a 4480×2520 internal panel.

| Component | Source/binary | Maturity | J457 applicability | Modifications needed |
|---|---|---|---|---|
| vGICv3 emulation | source (C) | Windows boots partially (self-reported) | high | possibly perf work; extended-SPI branch not needed for M1 |
| PSCI emulation | source (C+Py) | SMP "fragile" | high (T8103 tree present) | fix CPU_ON arg passing if PSCI power-on is enabled |
| PMUv3 emulation | source (Py) | cycle counter only | high | moving it to C would cut proxy round-trips |
| ADT carveout/release patching | source | merged (PR #3) | high | none |
| Host-less HV boot | absent | — | needed for a real dual-boot | major work |
| vSMMU / vTPM | stubs | — | low | — |

**Build:** upstream m1n1 Makefile (clang; macOS supported upstream); proxyclient is Python 3. **License:** MIT (upstream). The new files are "(BSD-2-Clause-Patent OR MIT)"; `hv_psci.c` is "MIT OR BSD-3-Clause".
**Test evidence:** PR #2 "allow it to actually boot Windows". Commit messages include "now the UI is fast" (aa48f94a) and "Forward interrupts using LR registers, needed for USB". No logs are in the repo.
**Verdict [I]:** this is the critical component and the most mature part of the stack. Take main (rebased onto Asahi 2026-08-17) as the base. It is 180 commits behind Asahi as of 2026-11-26. J457 needs no SoC changes. Platform risks are the display format and the host-tethered boot.

---

## 4. apple_silicon_nt_drivers (Windows drivers / HAL extensions)

**URL:** https://github.com/NT-for-ASi/apple_silicon_nt_drivers
**HEAD (main):** `5fc3fe63a889f0b0a15d094037812fd14fee476f`, 2025-08-27. Main contains only README.md. There are 20 commits in total.

### Branches [V]

| Branch | Head | Date | Content |
|---|---|---|---|
| main | 5fc3fe6 | 2025-08-27 | README only ("Nothing's implemented yet") |
| aic_hal_ext | d1ba279 | 2026-08-09 | `HalExtAppleInterruptController/` (.c 44 KB, .h 20 KB, `.vcxproj`, `.sln`). Last commits: "working msbuild solution + project"; earlier "it basically builds? (still one linker error…) untested". |
| ans_driver | 56cc395 | 2025-10-28 | `AppleNANDStorage/` (Main.c 12 KB, .inf, .vcxproj), by iretq |

### Drivers [V]

1. **HalExtAppleInterruptController** (HAL extension DLL, WDM toolset, entry `HalExtensionInit`; links `ntoskrnl.lib`, `halextlib.lib`, `bufferoverflowfastfailk.lib`; ARM64 Debug/Release; SignMode Off).
   - Registers the AIC as `InterruptControllerUnknown` through **private, non-exported HAL functions**. It finds them as fixed offsets from `VBAR_EL1`: `HalpInterruptRegisterController = VBAR − 0x19BD20` and `HalpInterruptRegisterLine = VBAR − 0x19B930`. It is commented as "only works on 26100.1".
   - Reads the AIC base, version and Fast-IPI flag from a **CSRT** resource descriptor. No T8103 CSRT exists.
   - Uses sentinel line numbers ≥0xFFFFF000 for FIQs and IPIs.
   - Has Fast-IPI send only; slow IPIs are TODO.
   - Mask/unmask uses the same buggy `AIC_MASK_BIT` macro as Mu issue #23, so IRQs ≥5 are never masked.
   - Copies MPIDRs from the MADT GICC entries.
   - Explicitly **untested**.
2. **AppleNANDStorage** (WDM, `ACPI\APPL0001`, boot-start).
   - Locates 3 MMIO ranges (ANS, NVMe, ASC mailbox) and 2 interrupts, then connects ISRs that just log.
   - No RTKit, SART, NVMe queues or storport/storage stack.

| Component | Source/binary | Maturity | J457 applicability | Modifications needed |
|---|---|---|---|---|
| AIC HAL extension | source, VS/WDK project | pre-alpha, untested, build-specific offsets | only if dropping the hypervisor | T8103 CSRT, symbol/pattern lookup instead of offsets, mask-bit fix, slow-IPI (AICv1), HAL-ext signing **[I: HAL extensions normally require Microsoft signing; test-signing behaviour unverified]** |
| ANS storage driver | source skeleton | skeleton | needed for internal-SSD boot | everything (RTKit/ASC, SART, NVMe-over-ANS, storport miniport) |
| Others (SMC, SPI kbd, DCP display, DVFS, S2idle) | absent | — | DCP/display, SMC (fans/thermal on iMac) matter | listed as to-dos in issue #1 (2026-05-18) |

**Build:** needs Visual Studio 17.14 + WDK (KMDF/WDM toolset), ARM64, so a **Windows host** is required. There are no binaries in the repo or releases. **License:** no LICENSE file. The README says MIT by default and GPL-2.0 for Linux-derived drivers. The HAL extension header says "(BSD-2-Clause-Patent OR MIT) AND GPL-2.0".
**Verdict [I]:** nothing usable for J457 today. On the hypervisor path Windows sees a GIC, so the AIC HAL extension is unnecessary. The ANS driver is the real gap for dual-boot from the internal disk.

---

## 5. arm-trusted-firmware-apple

**URL:** https://github.com/NT-for-ASi/arm-trusted-firmware-apple
**HEAD:** `d557aaec77be42bf16472cc143d38afe4f935ec5` (2023-06-16, upstream TF-A merge "bump SMCCC to 1.4"). Branches: `master` and `dependabot/pip/docs/markdown-it-py-2.2.0` (`bc41983`).
**[V]** There is no `plat/apple` directory and no commits by org members in the history (checked commit author emails). It is an unmodified TF-A snapshot.
**[I]** It was a placeholder for the "higher level firmware running in GL2" for bare-metal PSCI mentioned in `hv_psci.c`. Abandoned. Not applicable.

## 6. nt-for-asi.github.io (website) and .github

- Site HEAD is `76abd81d` (2026-06-07), Zensical docs. The M1 page lists J274, J313 and J293 only; **no iMac**.
- SoC status on that page:
  - SMP "partially working (fragile)"
  - AIC: "UEFI driver works, Windows HAL Extension needs more work"
  - NVMe "in progress"
  - TB, DP-alt, AGX, SMC, PCIe and Wi-Fi not working
  - DCP: "using iBoot's framebuffer"
- The FAQ (2026) says "Windows barely booting … second machine is required … Windows to Go boots … ANS and AIC being worked on as of 1/1/2026".
- The 2025-12-30 status HTML (commit `5aa2eee`) says "Windows 11 Build 26100 (24H2): WinPE boots successfully, Full Windows mostly boots (USB boot only)". Other builds are unknown.
- The legacy `applewoa.github.io` site returns 404.
- `.github` (`1f486263`, 2026-05-09) is the org profile only.

---

## 7. J457-specific gaps (checklist)

| Item | Status in NT-for-ASi | Needed for J457 |
|---|---|---|
| Platform package (`iMac2021Pkg`: .dsc/.fdf/PlatformBuild.py) | absent (PR #17 family stub only, unmerged) | create from MacBookProLate2020Pkg |
| DSDT for J457 | absent | XHC0/XHC1 (same T8103 DWC3 addresses as J293), UART, CPU containers; no USB-A, no Ethernet (lan0 placeholder on apcie port 2 is likely unpopulated) |
| SMBIOS strings | absent | iMac21,2 / J457 |
| Internal panel 4480×2520 (DCP, parade DP855 node) | only the iBoot FB is used; 32-bpp assumption | check boot_args depth/stride; m1n1 modeset to BGRA or a 30-bit GOP |
| PMGR / power domains | not used by UEFI beyond iBoot state; m1n1 PSCI uses ADT pmgr reg for CPU start | none for first boot |
| GPIO | generic ADT `gpio` driver | fine |
| ANS NVMe (256 GB) | stub | blocker for an internal-disk Windows install; USB2 boot only until then |
| USB4/TB / CD3217 / ATC PHY | none (USB2 via iBoot PHY state) | USB3 needs ATC tunables; TB not planned |
| Audio (SSM3515 ×4, CS42L83, AOP PDM mics) | none | no work anywhere in the org |
| Wi-Fi/BT BCM4378 (PCIe) | PCIe disabled on M1 | PCIe + DART + firmware + Windows drivers |
| GPU (7-core AGX) | none | basic display only |
| Device trees | ADT used directly; T600x .dtsi only | J457 ADT available from the machine; no FDT needed |

---

## 8. Facts vs inferences (quick reference)

**Verified [V]:**
- every hash, date, branch, ahead/behind count, file and LOC figure above
- no iMac platform exists
- the vGICv3 addresses
- `AIC_BUILD` defaults
- the stub status of ANS and AICv1 on main
- the HAL extension's offset hack for 26100.1
- the commented-out PCIe
- the DWC3 index-0 skip
- the empty T810X CSRT
- the COM0 IRQ 1097 in M1 DSDTs
- the issue and PR texts quoted
- the anti-gen-AI contribution policy (PR #6 comment, 2025-08-18)

**Inferred [I]:**
- that the J293 package is the best J457 template
- that UART0 on T8103 is AIC 605 (from Asahi's DT, not re-checked against this machine's ADT)
- that the J457 iBoot FB is 30-bit
- that a duplicate GTDT gets installed
- HAL-extension signing requirements
- that the HEAD Mu build is broken (based on issue #22 wording)
- that the TF-A fork is unused
