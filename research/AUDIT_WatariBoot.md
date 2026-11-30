# Audit: ZonatedCord/WatariBoot

Audited 2026-11-30 from a read-only clone in `upstream/WatariBoot` (no scripts, builds or binaries were run).
Legend: **[V]** = verified by me from the repo, git history or GitHub API; **[C]** = the project's own claim
(photos/videos/logs not in the repo, so not independently checkable); **[I]** = my inference.

## 1. Identity and metadata

| Item | Value |
|---|---|
| URL | https://github.com/ZonatedCord/WatariBoot |
| Default branch / HEAD | `main` @ `806195f83db0f25b91899265e2bfd584eacf71ae` (2026-11-24, merge of PR #95) [V] |
| Newest work | `marco/m3a-night1` @ `4c7ecf00071baf41004ecddd29ebcf50381677f2` (2026-11-29), 68 commits ahead of `main`, open PR #96 [V] |
| Created / last push | 2026-10-12 / 2026-11-29 (GitHub API) [V] |
| Size / stars / forks | ~6.6 MB, 3 stars, 0 forks, 19 open issues [V] |
| Commits on main | 119 (112 Marco Barlera, 4 FloshDev, 2 Flavio A. Ciani, 1 "progris") [V] |
| Authors | Marco Barlera (@ZonatedCord), Flavio A. Ciani (@FloshDev); "Ralph" = Claude in autonomous loops. README token counter: ~2.98 G tokens, ~$1,208 of Claude API-equivalent cost [V: README] |
| License | MIT (`LICENSE`) plus an appended paragraph saying files with another SPDX tag (EDK2 drivers: BSD-2-Clause-Patent) keep it. GitHub therefore detects "Other/NOASSERTION". Repo says it contains no Microsoft code/binaries and no GPL code (Linux/m1n1/KVM read "as reference only") [V] |
| Target hardware | **One** 13" MacBook Pro M1, **J293** (T8103). Nothing for J456/J457 (`grep -i j457/imac` finds nothing except a USB-PD note) [V] |

Branches (all at `git ls-remote`, 2026-11-30): `main`, `marco/m3a-night1` (newest), `marco/m3a-1124`, `marco/no-pm-rungs`,
`marco/m3a-1117-followup`, `ciani/m3a-1124`, `ciani/m3a-1117`, `ciani/m3a-afternoon`, `ciani/m3a-monday-hardware`,
`ciani/research`, `m3a-catch-mode`, `ralph/m3a-night{,2,5}`, `ralph/ciani-research`, `fix/m3a-payload-spaces`,
three `claude/*` logo/pricing branches, `ZonatedCord-patch-1`. Except `marco/m3a-night1` (68 real commits) the
"ahead" branches are squash-merged PR heads [V].

## 2. Architecture (what it actually is)

```
iBoot -> m1n1 v1.6.1 (Asahi "Tethered boot", loader only; chainloaded over USB from a 2nd Mac)
      -> Watari EL2 (own freestanding C11 + AArch64 asm, ~53k lines incl. tests/tools)
      -> WatariM1Pkg (own EDK2 platform, edk2-stable202608, FDT-driven, ArmVirtQemuKernel-style) at EL1
      -> Windows 11 ARM64 (unmodified) at EL1
```

**Yes: it is a thin hypervisor that presents a virtual GICv3 over the AIC.** The project tried a pure-native route
first and documented why it failed (F-14: Windows hangs if the MADT lacks a GICD; F-05: HAL-extension interrupt
controllers were removed before Win8; F-15: parking protocol w/o PSCI -> bugcheck 0x5C) [V: docs/FAILURES.md; the
QEMU experiments themselves are [C]]. `halext-aic/` and `drivers/{ans-storport,dart,pep,spi-hid}` are **empty
`.gitkeep` placeholders** [V].

Design choice: m1n1 is only the loader, not the hypervisor (rejects extending m1n1 hv or forking NTASP
`m1n1_windows` for autonomy/testability/licence reasons; ADR `docs/adr/draft-el2-base-m1n1-or-new.md`) [V].

### 2.1 Interrupts / vGIC [V: code]
- `el2/vgic/vgic.c` (890 l): pure-state GICv3 distributor + redistributor model, host-tested; LPI/ITS pass-through
  only on the QEMU bench; on the M1 MSIs go through an emulated **GICv2m frame** (`el2/vgic/v2m.c`, 16 KB page at
  `0xFFFFC000`, registers at +0x3000; Apple PCIe MSI pool 704..735 -> SPI 928..959).
- `el2/boot/cpuif.c` + `el2/vgic/vcif.c`: uses the M1's **hardware GICv3 virtual CPU interface (ICH_* list
  registers)**, but because of the M1 SEIS erratum it runs in `trap` or `trap-notc` mode (ICH_HCR_EL2.TALL0/TALL1
  (+TC) so ICC_IAR1/EOIR1 etc. trap and are emulated against a copy of LR/VMCR state). `hw` mode is QEMU-only; the
  M1 "accepts trap and trap-notc only" (main.c:1155). ICC_SGI1R writes always trap (IPIs).
- `el2/vgic/pirq_aic.c` (AICv1 backend, offsets cross-checked with Asahi docs, per-core WHOAMI check, `SW_CLR` on
  take), `intr_map.c` (GSIV = 32 + AIC hwirq, default-deny list), `pirq_guard.c` (storm limiter).
- Virtual timer: guest timers are the AIC "guest phys/virt" FIQ sources; masked/unmasked at source through the
  IMP-DEF `VM_TMR_FIQ_ENA_EL2` and injected as PPI 27 (virt) / 30 (EL1 phys) (`el2/vgic/apple_fiq.c`).
- IPIs: guest SGIs -> Apple fast IPI via `IPI_RR_GLOBAL_EL1` (`apple_ipi_send`), cluster in Aff1.
- vGIC maintenance interrupt arrives as a FIQ and is identified via `ICH_MISR_EL2`.
- PSCI: implemented in the layer over **HVC** (FADT `PSCI_COMPLIANT|PSCI_USE_HVC`); on the M1 the back end is
  spin-table start via `cpu-release-addr`, CPU_OFF parks inside the layer, reset via watchdog; "no SMC" because
  `ID_AA64PFR0_EL1.EL3 = 0` on M1 (`el2/vgic/cpu_start.c`, `plat_m1.c`).
- PMU: M1 has no PMUv3 and MDCR_EL2.TPM is RES0; they route PMU sysreg accesses to EL2 via `HACR_EL2[56]` and
  emulate PMCCNTR_EL0 from Apple PMC0 (`vpmu_pmc0.c`, `sysreg_catch.c`). This was the blocker for bootmgr
  (F-42) [V code; C hardware].
- Memory: 16 KB stage-2, E2H=1 (VHE host; E2H is stuck at 1 on M1), Device-nGnRnE for MMIO; layer carve-out kept out
  of guest stage-2 and trimmed from the FDT `/memory` given to EDK2 [V code].

### 2.2 Firmware and ACPI [V: code]
- `edk2-apple/WatariM1Pkg`: flat DSC derived from ArmVirtQemuKernel + ArmVirtXen (no PCI/virtio/fw_cfg), FDT HOB
  only, RAM-backed variables, hypercall console (`WatariHvcSerialPortLib`), GOP on the iBoot `simple-framebuffer`
  handed over by the layer (`WatariSimpleFbDxe`), SMBIOS 0-3, a RAM-disk driver (Windows is booted from a 713 MiB
  WinPE RAM image), self-test app. Build: `tools/build-edk2-m1.sh` (CLANGDWARF, Homebrew LLVM/lld, `iasl`), output
  a 3 MB FD with `ARM\x64` Linux-image header for m1n1 to chainload.
- ACPI: `tools/acpigen` (C generator, ~690 lines + host tests) emits MADT/GTDT/FADT/PPTT for model `j293`
  (`tools/acpigen/src/j293_model.c`): 8 GICC (E-cores MPIDR 0..3, P-cores 0x10100..0x10103), **virtual GICD at
  `0xF00000000`, GICR range `0xF10000000` (8 x 128 KB)**, GICv2m MSI frame `0xFFFFF000` (SPI 928, 32), GTDT PPIs 27/30,
  no DBG2/SPCR/CSRT, HW-reduced FADT. DSDT v0 is just eight `ACPI0007` processor objects — **no device
  descriptions** (no NVMe, USB, display, SPI). Fallback models `j293-e4`, `j293-e1` (fewer cores).
- EDK2 patch: `tools/edk2-hvf-gicv3.patch` (GICv2/v3 detection under Apple HVF, for the QEMU bench).

### 2.3 Build / test system [V]
- `make -C el2 test`: ~33 host test programs (vGIC, vcif, pirq_aic against `fake_aic.h`, FDT, page tables, PSCI
  cpu-start, vPMU, UART, framebuffer); `el2/boot/run-all.sh` runs QEMU TCG scenarios (claimed 46-50/50 PASS).
- QEMU 11.1.2 (Homebrew) + EDK2 `edk2-stable202608`; QEMU AIC/"watari-m1" machine patches 0004-0010 on the newest
  branch (M1-like bench: Apple sysregs, FIQ hub, S5L UART, DART + DWC3 model). Python hardware tools in `tools/m3a/`
  (`watari-load.py` loader over m1n1 proxy, `monday.py` runbook driver, read-only probes `ehw0/ehw2/ehw3`, `idregs`).
- Heavy process docs: ADRs, PRDs, FAILURES.md (F-01..F-44), session diaries, `CLAUDE.md` for their agents.

## 3. What is tested where

| Claim | Where | Evidence quality |
|---|---|---|
| Windows 11 ARM64 to lock screen / desktop (30+ min soak) **on top of Watari EL2** | QEMU TCG `virt` with a real GICv3 underneath, 4 cores | [C] screenshots in repo; QEMU only — **not hardware evidence** |
| WinPE from RAM disk to Windows Setup with "M1-shaped" tables, 8 cores | QEMU bench | [C] QEMU only |
| Layer runs at EL2 on the real M1, ERETs to EL1 test guest, ladder L0-L5 PASS incl. timers and all 8 cores | **Real J293**, tethered via m1n1 USB proxy, RAM only (2026-11-13) | [C] `re/m3a-day2-results.md` |
| E-HW0 measurements (NR_IRQ 896, SEIS=1, 8 LRs, PRI/PREbits 5, E2H stuck 1, PARange 36, MPIDRs) | Real J293 (read-only, m1n1 proxy) | [C] useful facts for any T8103, incl. J457 [I] |
| Own EDK2 on the layer on the M1; bootmgr starts from RAM disk | Real J293 (2026-11-16) | [C] |
| Windows reaches boot logo + kernel, then 0xA0 (F-43, fixed by matching table core count) | Real J293 (2026-11-17/24) | [C] |
| **Windows Setup first page ("install driver" page) with 1 core and with 8 cores, `trap-notc`** | Real J293 (2026-11-24), RAM disk, nothing written to disk | [C] photos/video kept off-repo (`hw-photos/` git-excluded) |
| Colours wrong on the 10-bit panel (BGRX8 GOP lie, F-44) | Real J293 | [C] fix (layer-side shadow-buffer conversion) on branch, **not run with Windows** |
| Storage, USB input, Wi-Fi, BT, GPU, audio, standalone boot, persistence | — | **none**. Setup stops at the "missing storage driver" page. USB is at a read-only probe stage (G1/G1b, branch only) |

So: the **interrupt/timer/IPI/PSCI virtualization is genuinely exercised on M1 silicon** up to Windows Setup's
first page with 8 cores. That is the strongest public evidence for a *clean-room, MIT* vGIC-over-AIC layer.
Everything beyond (storage, input, display driver) is unimplemented.

## 4. Strengths / weaknesses for our J457 effort

Strengths
- Clean-room MIT layer (no m1n1/KVM/NTASP code by their claim), strongly modular (pure-state models + backends +
  host tests) — easiest codebase to reuse/relicense of everything in the ecosystem [V code layout; I licensing].
- T8103-specific pieces (AICv1 backend, Apple FIQ/timer gating, fast IPI, spin-table PSCI, HACR_EL2[56] PMU route,
  vPMU from PMC0, SEIS trap mode) are SoC-level, so they should apply to J457 unchanged [I: same T8103 SoC].
- Excellent negative-results log (FAILURES.md) and read-only hardware probe tooling.

Weaknesses / risks
- Only one machine (J293). Board-specific: `j293` ACPI model, framebuffer assumptions (2560x1600 10-bit), FDT
  fixture `fx_j293.h`, `intr_map` deny-list [V].
- Tethered only (second Mac + m1n1 proxy), RAM-disk only; no persistent boot path, no ANS storage, no USB.
- Windows sees a trap-everything CPU interface: every IAR/EOI is an EL2 exit (QEMU measurement ~1800 traps/s idle
  on 4 cores; on M1 with 8 cores `CATCH N` ~37,000/s PMU traps were observed) — performance unknown [C].
- Very young (7 weeks), 2 people + AI agents; ~$1.2k of agent spend; process-heavy. Long-term maintenance unknown.
- Licence note: README states m1n1 ≥2.0 is GPL-2.0-or-later (confirmed upstream README); they only use m1n1 as
  a loader binary, which keeps the layer MIT [V upstream README; I].

## 5. Portability to J457 (iMac21,2) — inferences

- SoC parts (AIC, FIQ, timers, IPIs, PMU, PSCI spin-table, SEIS trap mode, stage-2 granule) carry over [I].
- Need a `j457` acpigen model: same 8 MPIDRs expected (same T8103 cluster layout) but must be measured with
  `ehw0`-style read-only probe [I].
- Display: iBoot framebuffer 4480x2520, likely 10-bit x2r10g10b10 like J293 -> same F-44 colour problem; the
  shadow-buffer conversion would cost ~45 MB/frame (3.4x J293's pixel count) [I].
- No internal SPI keyboard on J457; input must come via USB (xHCI behind DART) or Bluetooth (BCM4378 UART/PCIe) —
  WatariBoot has neither yet [I].
- Storage (ANS) is the hard blocker for Setup; WatariBoot has only research (`re/m3b-ans-windows.md`, options: emulated
  NVMe in the layer vs. native StorPort miniport). The paulsmir and NWOAS projects (see ECOSYSTEM_DISCOVERY.md) are
  well ahead here [V/C].

## 6. Verdict

WatariBoot is a serious, well-documented, clean-room **EL2 vGICv3-over-AIC layer + own EDK2** that has reached
Windows Setup's first screen on a real M1 (J293), tethered, RAM-disk only, no drivers. It is *not* the most advanced
public project (paulsmir/windows-on-m1 and cornch-k/NWOAS run a full desktop on M1 hardware, see the ecosystem file),
but it is the cleanest licensing basis and the best-documented negative-results source. Treat its QEMU results as
design validation only; its hardware results are self-reported with off-repo photos.
