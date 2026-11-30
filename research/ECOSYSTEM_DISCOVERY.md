# Ecosystem discovery: Windows ARM64 on Apple Silicon (as of 2026-11-30)

Method: `git ls-remote` for every hash below; blobless clones (`--filter=blob:none --no-checkout`) in
`upstream/{pm-windows-on-m1, pm-m1n1_windows, pm-asp_mu, ntasi-nt_drivers, nwoas, WatariBoot}` to read trees and
logs (nothing executed); fork/ahead counts with `git rev-list` against the upstream branch; unauthenticated GitHub
search/API; WebSearch/WebFetch. (`upstream/windows-on-m1` is a teammate's clone of paulsmir/windows-on-m1 whose HEAD
is currently broken; I did not touch it.)

Legend: **[V]** verified from git/code; **[C]** project's own claim (README/handoff logs, not independently
checkable); **[I]** my inference. "Ahead" = commits not in the named upstream.

**Bottom line.** Every working public stack is the same shape: *iBoot -> m1n1 (or own EL2 layer) emulating a GICv3
over AIC at EL2 -> Project Mu or EDK2 at EL1 -> unmodified Windows at EL1*. Nobody has native, hypervisor-free
Windows; a GIC-free MADT/AIC HAL-extension path is unproven (WatariBoot F-14 shows Windows hangs without a GICD; the
NT-for-ASi AIC HAL extension is an untested draft). Nothing has been run on a J456/J457 iMac.

## 1. Table

| # | Project / URL | Commit (ls-remote) | Purpose | Arch | Target HW | Status | Tested on | Relevance to J457 |
|---|---|---|---|---|---|---|---|---|
| 1 | **paulsmir/windows-on-m1** https://github.com/paulsmir/windows-on-m1 | main `6c656732118a7222249590b5073f6489445714d3` (2026-11-07); newest `gpu/memory-latency` `12c8e7080f389f32048b3952131c60c9c0747e7f` (2026-11-28); GPU work `integration/ad04-windows-compiler` `4eb0b0e7d43d…` (2026-11-07) | Full stack: m1n1 hypervisor fork (vGICv3, synthetic PCI/NVMe bridge, GPU page-table broker), Mu fork, **Windows drivers: AppleAns StorPort, SPI-HID keyboard/Precision Touchpad, Apple AGX WDDM GPU (D3D12 FL12_1/D3D11/OpenGL via Mesa)** | m1n1 EL2 hv + Mu EL1 | J313 MacBook Air M1 (T8103) only | **Most advanced.** Desktop, 8 cores, internal-SSD install, OOBE, RDP [C]. GravityMark D3D12 ≈68% of Metal [C]. ~20 s whole-system stalls still open [C]. Docs inconsistent: README claims native ANS 3.4/2.4 GB/s, while `drivers/storage/appleans/windows/README.md` (same commit) says the native path is read-only/qualification-stop and `LIMITATIONS.md` says "no accelerated GPU driver" [V]. 11,355 commits in 4 months, AI-assisted [V]. MIT (root) [V] | Real J313, mostly "assisted" (second Mac over USB); basic standalone cold boot claimed [C] | **High**: same SoC. vGIC, AppleAns, AGX driver, DCP hand-off are SoC-level; board-specific layout/ACPI/input must be redone for J457 [I] |
| 2 | paulsmir/m1n1_windows https://github.com/paulsmir/m1n1_windows | pinned submodule `882985fb47bc86d527eb08aaa18a920e1a7c49c3` (2026-11-07, branch `exp/m1n1-ans-direct-slc` etc.); fork `main` stale `9cd80ac652ac…` (2026-08-25) | Hypervisor half of #1: `hv_vgic`, ANS broker/ANS-DIRECT hand-off, AGX GPU-VA/power broker, DCP IOMFB transport | EL2 | J313 | Pinned commit is **254 commits ahead** of NT-for-ASi/m1n1_windows main [V] | J313 [C] | High (reference for ANS/AGX/DCP brokering under EL2) |
| 3 | paulsmir/apple_silicon_platforms_mu https://github.com/paulsmir/apple_silicon_platforms_mu | pinned `4ffc47444fce1f6bdc31f5082278b5d023a537ef` (2026-11-07); `main` `8b4dc4b4e3ff…` (2026-08-25) | Mu half of #1 (J313 ACPI, GOP, USB Type-C bring-up, `WindowsAutoBootDxe`) | Mu EL1 | J313 | Pinned is 43 ahead of NT-for-ASi Mu main [V]. No iMac package [V] | J313 [C] | Medium-high |
| 4 | **cornch-k/NWOAS** https://github.com/cornch-k/NWOAS | `a781b732deee2a24accbb772354bda666730d0eb` (2026-11-26) | m1n1 EL2 mediation + AppleWOA Mu; **J274 Mac mini** port with own drivers: **BCM4378 Wi-Fi (WiFiCx, from OpenBSD `bwfm`, ISC)**, BCM4378 Bluetooth (stage), PortCls speaker driver with thermal protection, GPU = port of #1's WDDM driver (patch series), HV-owned **DCP scanout** with HDMI | m1n1 EL2 + Mu | J274 Mac mini M1 (T8103) | Desktop on 8 cores, 15 GB RAM, Cinebench 2026 MC 1888-1952 [C]. Wi-Fi WPA2 working, re-associates every ~250 s [C]. Emulated NVMe one command at a time (~11k IOPS) [C]. Second Mac still needed [C]. 109 commits; no licence file (GitHub: none) [V]. Ships prebuilt m1n1 `.bin`s (untrusted, not run) [V] | Real J274 [C] | **Very high**: J274 is the closest desktop sibling of J457 (no internal keyboard, BCM4378, DCP display). Wi-Fi/BT/audio source is the only public Windows BCM4378 code found [V files] |
| 5 | cornch-k/m1n1_windows https://github.com/cornch-k/m1n1_windows | `main` `b79122508fb4…` (2025-12-16); `nwoas-stage8-instrumentation` `bddf7f06f033…` (2026-09-09) | NWOAS hypervisor fork (target NVMe fast path, USB-C root hub) | EL2 | J274 | fork of NT-for-ASi; branch-level work [V] | J274 [C] | High |
| 6 | cornch-k/apple_silicon_platforms_mu | `nwoas-native-windows` `35034bea7e054a7c07ad05c5fcf1731ab50b860e` (2026-09-09) | NWOAS Mu | Mu | J274 | 1 commit ahead of NT-for-ASi main at its base (most NWOAS Mu changes ship as patches inside the NWOAS repo) [V] | J274 [C] | Medium |
| 7 | NT-for-ASi/m1n1_windows (aka AppleWOA, "NTASP") https://github.com/NT-for-ASi/m1n1_windows | `6dcca4760cd5b1634f3b52f8f741322d6866d991` (2026-08-25) | Original "m1n1 with a GIC emulator" (`src/hv_vgic.c` 79 KB, BSD-2-Clause-Patent OR MIT header, "inspiration from KVM vGIC") by Arminder Singh (amarioguy) | EL2 | M1/M2 family | Upstream of #2/#5/#11/#16; fast-forwarded to Asahi m1n1 2026-08-22 (note: m1n1 ≥2.0.0 is GPL-2.0-or-later upstream, while this fork's README still says MIT) [V] | community [C] | High as the common base; licence needs checking [I] |
| 8 | NT-for-ASi/apple_silicon_platforms_mu https://github.com/NT-for-ASi/apple_silicon_platforms_mu | `861dcc490c564bd362197fdd7c30fcf4f7cafd15` (2026-09-06) | Project Mu for Apple Silicon: `Silicon/Apple/{AppleSiliconPkg,T810XFamilyPkg,T600X,T602X,T811X,T8122}` + `Platform/*` | Mu | MacBookAir2020 (J313), MacBookProLate2020 (J293), **MacMini2020 (J274)**, M1/M2 Pro/Max, Studio | WIP, no iMac platform [V]. This is the "AppleSiliconPkg" the task asked about [V] | per-fork | High (base; `MacMini2020Pkg` is the nearest template for J457) [I] |
| 9 | NT-for-ASi/apple_silicon_nt_drivers https://github.com/NT-for-ASi/apple_silicon_nt_drivers | main `5fc3fe63a889…` (2025-08-27, README only); `aic_hal_ext` `d1ba2791b01cbaebdff697304815cc7d240ad2a6` (2026-08-09); `ans_driver` `56cc395ca3d1…` (2025-10-28) | **AIC HAL extension** draft (`HalExtAppleInterruptController`, reversed interrupt-init structures, "builds, untested"); `AppleNANDStorage` ANS driver stub | Windows HAL ext / driver | Apple Silicon | Skeleton / pre-alpha. Last commit message: "working msbuild solution"; earlier "it basically builds? … untested" [V] | none [V] | Low now; only public attempt at a hypervisor-free AIC path |
| 10 | NT-for-ASi/arm-trusted-firmware-apple | `d557aaec77be…` (2023-06-16) | TF-A port idea | EL3 | — | Dead; M1 has no EL3 (`ID_AA64PFR0_EL1.EL3=0`, WatariBoot E-HW0) [V/C] | — | None |
| 11 | ZonatedCord/WatariBoot https://github.com/ZonatedCord/WatariBoot | main `806195f83db0f25b91899265e2bfd584eacf71ae` (2026-11-24); `marco/m3a-night1` `4c7ecf00071b…` (2026-11-29) | Clean-room MIT EL2 layer (vGICv3 over AICv1, PSCI, timer FIQ, vPMU) + own EDK2 + acpigen | own EL2 + EDK2 | J293 | Windows Setup first page on real M1, RAM disk, no drivers [C]. See AUDIT_WatariBoot.md | J293 tethered + QEMU | Medium-high (cleanest licence, SoC-level code reusable) |
| 12 | aurora-silicon/mu https://github.com/aurora-silicon/mu | `j813-windows` `ae9d28ddb08cbebccf932c3e87e403f4b891cdfe` (2026-11-23); `j804-windows` `c7c7e89bd34f…` (2026-11-21); `feat/native-aic-acpi` `60ab0fa2b658…` (2026-09-28) | Mu fork of a Linux-distro org (Aurora Silicon); **generated platform packages for "every Mac M1-M5" incl. `iMac24Late2021TwoPortPkg` (J457)**; "AuroraBios" UI; GIC-free MADT + AIC3 CSRT experiment for T6050 | Mu | J813/J804/J714s (M4/M5-era), J414s | 250-271 ahead of NT-for-ASi Mu [V]. **The J457 package is a template artefact**: generated by `Tools/add-machine.py` (2026-08-22), contradictory (two `PcdAppleSocIdentifier` 0x8103 and 0x6020, "ten processors", AIC2/T6020 comments, a "J457 SSD dual-boots Fedora" note copied from another machine) — no evidence it was ever built or booted on a J457 [V]. GIC-free MADT path not shown to boot Windows [V: commit text only] | own M4/M5 boards [C] | Low-medium: useful only as a starting skeleton; ignore its constants |
| 13 | aurora-silicon/aura https://github.com/aurora-silicon/aura | HEAD `34bbfa8e545d…` (2026-11-30) | m1n1-based loader/hv of Aurora, has `j813-windows`, `j804-windows`, `codex/windows-mu-boot` branches | EL2 | M4/M5-era | active, mostly Linux [V] | — | Low |
| 14 | aurora-silicon/Windows-driver-samples | `apple-serial-winpe` `ba15bc1f4f85…` (2026-08-12) | WinPE serial logging over Apple UART | Windows driver | Apple Silicon | tiny branch [V] | — | Low |
| 15 | DjDeveloperr/apple_silicon_platforms_mu https://github.com/DjDeveloperr/apple_silicon_platforms_mu | main `023cfbb4c81827efa53a5577e80a49b94b00b5f0` (2026-08-05) | J414s (M2 Pro MBP14) Mu: AIC2, ANS boot, trackpad/keyboard-backlight, wireless DART carve-out, GPU resource publication | Mu | J414s (T6020) | 134 ahead of NT-for-ASi; ~40 feature branches, all July 2026 [V] | J414s [C] | Low-medium (M2 Pro; patterns for ANS/wireless DART) |
| 16 | Tsifrokayf/m1n1_windows, /apple_silicon_platforms_mu, /apple_silicon_nt_drivers | `vgic-state-machine` `11108722adb9…`; Mu `m2-air-j413-scaffold` `cede0e8f6678…`; drivers `dchid-driver` `7ddd3be8aa6f…` (all 2026-11-10) | M2 Air (J413) bring-up: PSCI CPU_ON reset-state fix, Mu scaffold, first **untested** DockChannel HID (keyboard/trackpad) KMDF/VHF driver | mixed | J413 (T8112) | 10 Mu commits ahead; driver "first, untested" [V] | none [V] | Low (M2; DockChannel not on J457) |
| 17 | JamiNeedsSleep/apple_silicon_platforms_mu | `imac-family` `1932807b5537ef5eb41a419f9642e4185420d1b9` (2025-10-31) | Adds `Platform/iMacFamilyPkg` (FADT + PCDs: framebuffer 4480x2520, 30 bpp) | Mu | iMac M1 family | 2 commits ahead, 25 behind NT-for-ASi; scaffold only, no DSDT/board package [V] | none | Low (but the only human-written iMac Mu stub found) |
| 18 | ElfariaKensington/windows-on-m1-pro https://github.com/ElfariaKensington/windows-on-m1-pro | `port/j316s-bringup` `78bd94713ee60191bbbf41f1a983d4f32fa7dc6b` (2026-11-11) | Fork of #1 ported to J316s (M1 Pro MBP16): input, GPU service, Wi-Fi profile | m1n1 + Mu | J316s (T6000) | 66 ahead of paulsmir main [V]; GPU black-screen/install issues logged [C] | J316s [C] | Low (different SoC) |
| 19 | Liamsitbon/HackWinDos https://github.com/Liamsitbon/HackWinDos | `0c6028448a8205cb236847638ff2dac1b1095f12` (2026-11-14) | Fork of #1 ported to J413 (M2 Air): USB-first Setup, NVMe binding diagnostics, DockChannel | m1n1 + Mu | J413 (T8112) | 74 ahead of paulsmir main [V]; Setup from USB [C] | J413 [C] | Low |
| 20 | arditspark/windows-on-m1, KiwamiJP/windows-on-m1 | `922fa2c80b70…` (2026-10-18) / `1a247525…` (2026-10-05) | CI-only diagnostics / plain mirror | — | J313 | 4 / 0 ahead [V] | — | None |
| 21 | 0xFlan/SiliconCamp https://github.com/0xFlan/SiliconCamp | `b81933898e9f…` (2026-10-29) | NTASP m1n1-windows + Mu patches for M4 (J624) | m1n1 + Mu | M4 Mac16,3 | "No Windows kernel has been booted" [C README] | build only | None |
| 22 | Wack0/NtHalExts https://github.com/Wack0/NtHalExts | `17cb702a456e…` (2024-09-14) | HAL-extension research (interrupt controller HAL ext via internal functions, Win8 ARM32 BCM2709) | HAL ext | RPi2 | reference only [V] | Win8 ARM32 [C] | Background for an AIC HAL-ext route |
| 23 | AsahiLinux/m1n1 https://github.com/AsahiLinux/m1n1 | `5d915bad073d…` (2026-11-25) | Loader/hypervisor all projects chainload from; GPL-2.0-or-later since 2.0.0 [V] | EL2 | all | upstream | — | Required dependency |
| — | Noise (VMs, not native): OathWallet/SiliconWin `2ebf5a65f46a…` (QEMU+HVF app), macvm-dev/macvm, Ketchio-dev/bridgevm | — | VM managers | — | — | — | — | None for dual-boot |

## 2. Component view (who has what)

| Component | Real code exists? | Best source | Tested on hardware |
|---|---|---|---|
| vGICv3 over AIC at EL2 | Yes, three independent implementations | NT-for-ASi `hv_vgic.c` (+ paulsmir/cornch forks); WatariBoot `el2/vgic` (clean-room MIT) | J313, J274, J293 [C] |
| Timer FIQ -> virtual PPI, IPI -> SGI | Yes | same | same [C] |
| PMU (no PMUv3 on M1) | Yes: HACR_EL2[56] routing + PMC0-backed PMCCNTR | WatariBoot; WatariBoot's `re/m3b-other-projects-lessons.md` says an unnamed m1n1-based hypervisor uses the same HACR bit (not checked by me) | J293 [C] |
| Mu/EDK2 platform (ACPI, GOP) | Yes | NT-for-ASi Mu (`AppleSiliconPkg`, `T810XFamilyPkg`, `MacMini2020Pkg`); WatariM1Pkg | J313/J274/J293 [C] |
| ANS storage | Emulated NVMe bridge in EL2 (paulsmir, NWOAS); native **AppleAns StorPort** miniport (paulsmir, status contradictory) | paulsmir `drivers/storage/appleans` (~250 KB) | J313 [C] |
| USB xHCI (DWC3 + DART) | Mu brings it up, hypervisor preserves DART bypass, inbox Windows xHCI | paulsmir; NWOAS (USB-A on J274) | J313/J274 [C] |
| Display via DCP | HV-owned DCP scanout of a RAM GOP framebuffer; no Windows DCP/IOMFB driver | paulsmir `dcp_iomfb_transport.c`; NWOAS display scripts | J313 panel, J274 HDMI [C] |
| GPU (AGX) | Own WDDM KMD + Mesa-based UMD, needs hypervisor GPU page-table broker | paulsmir `drivers/apple-agx`; NWOAS port | J313, J274 [C] |
| Wi-Fi BCM4378 | WiFiCx client driver (OpenBSD bwfm-derived) | NWOAS `port-j274/wifi/bcm4378-wificx` | J274 [C] |
| Bluetooth BCM4378 | Partial (firmware boot, rings; Windows stack not started) | NWOAS `port-j274/bt` | J274 [C] |
| Audio | PortCls speaker driver w/ thermal protection | NWOAS `port-j274/sound` | J274 [C] |
| Internal keyboard/trackpad | SPI-HID (J313), DockChannel HID (M2, untested) | paulsmir `drivers/apple-input` | J313 [C] — **not applicable to J457** (no built-in keyboard) |
| AIC HAL extension (no hypervisor) | Draft only | NT-for-ASi `aic_hal_ext` | none |
| Anything for J456/J457 | Only generated/scaffold Mu packages | aurora-silicon/mu `iMac24Late2021TwoPortPkg`; JamiNeedsSleep `iMacFamilyPkg` | **none** |

## 3. Web / news findings

- GameGPU, 2026-11-07, "Windows 11 on MacBook Air M1 delivers 69% of the speed of macOS" — links paulsmir/windows-on-m1,
  repeats its GravityMark numbers and that a second Mac over USB is required (https://en.gamegpu.com/news/zhelezo/windows-11-na-macbook-air-m1-vydaet-69-skorosti-ot-macos) [C].
- Product Hunt, "Windows 11 ARM64 on M1 Mac, not in a VM" (NWOAS, cornch-k, Mac mini M1, m1n1 + AppleWOA Mu, second Mac
  orchestrates, emulated NVMe) (https://www.producthunt.com/products/windows-11-arm64-on-m1-mac-not-in-a-vm) [C].
- applewoa.github.io — NT-for-ASi/AppleWOA project site ("experimental firmware and BSP ahead") [C].
- bootcamparm.com — placeholder page ("BootCampARM", X/Ko-fi links, no content, no code). WatariBoot quotes it as
  reporting "stop before the PMCR_EL0 read" on 3 Nov; nothing verifiable [V page empty].
- Official status unchanged: Microsoft supports Windows 11 on Apple Silicon only in Parallels/VMs; no Boot Camp.
- No u-boot-EFI + Windows attempt found; WatariBoot ADR-0002 explicitly chose EDK2 over u-boot. No Apple DCP Windows
  display driver, no standalone BCM4378 Windows driver outside NWOAS found (GitHub search for `bcm4378 windows`,
  `apple dcp windows driver`, `AppleSiliconPkg`, `j457` returned nothing relevant) [V searches].

## 4. Fact vs. speculation summary

Verified (code/git): the three vGIC implementations; paulsmir's AppleAns, apple-input and apple-agx driver source
trees; NWOAS BCM4378 Wi-Fi/BT and audio driver source; NT-for-ASi AIC HAL-ext draft; the aurora J457 Mu package is a
contradictory generated template; no project targets or has tested J456/J457.

Claimed only (no independent evidence): every hardware result (desktop, benchmarks, Wi-Fi throughput, Setup page),
because photos/logs/benchmarks are self-published and several READMEs contradict their own subdocuments.

Inference for J457: the fastest path is NOT to start from WatariBoot alone but to combine (a) the NT-for-ASi/paulsmir
m1n1_windows hypervisor (most hardware mileage on T8103) or WatariBoot's clean-room layer, (b) NT-for-ASi Mu with a
new J457 board package modelled on `MacMini2020Pkg` (J274), (c) NWOAS's BCM4378 Wi-Fi/BT for wireless input/network,
(d) paulsmir's ANS path for storage and its DCP hand-off for the 4480x2520 panel. Licences differ (MIT, GPL m1n1,
unlicensed NWOAS, ISC bwfm-derived) and must be checked before reuse.
