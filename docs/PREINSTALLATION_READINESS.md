# PREINSTALLATION_READINESS — iMac21,2 (J457)

Audit date: 2026-11-30 (end of session 1).

## Verdict

# NOT READY — BOOT OR DRIVER INFRASTRUCTURE INCOMPLETE

Not "not feasible": the architecture works on sibling M1 Macs (by their developers' own reports), and every J457-specific
gap is identified and partly built. But a controlled boot test cannot be run yet. The hypervisor's launch values for this
iMac must first be **captured from the iMac itself**, and that needs owner-run physical steps that have not happened.

## Gate checklist

| # | Gate | Status | Evidence |
|---|---|---|---|
| 1 | Hardware identified | ✅ | MACHINE_PROFILE.md (iMac21,2 / J457 / M1 T8103 B1) |
| 2 | Ecosystem audited, base stack chosen | ✅ | EXISTING_PROJECT_AUDIT.md, COMPONENT_REUSE_PLAN.md |
| 3 | Official Windows 11 ARM64 image, verified | ✅ | WINDOWS_IMAGE_REPORT.md (SHA-256 matches Microsoft) |
| 4 | USB install media staged + verified | ✅ (stick currently unplugged) | USB_PREPARATION_REPORT.md (962/962 files identical; split WIM verified) |
| 5 | Toolchain reproduces upstream | ✅ | BUILD_REPORT.md M0 (bit-for-bit reproducible) |
| 6 | J457 firmware (Mu) builds | ✅ | iMac2021TwoPortPkg, DSDT verified, SMBIOS iMac21,2 |
| 7 | J457 hypervisor builds with board identity | ✅ | `make PLATFORM=j457`, ADT board check, 47/47 host tests |
| 8 | **J457 launch contract (RAM size, firmware base, boot-args)** | ❌ **uncaptured** | Fails closed by design; needs Phase A/B capture on the iMac |
| 9 | **Guest layout for J457** | ❌ provisional (J313 copy) | Same capture |
| 10 | Boot stub installed on the iMac | ❌ owner step, **blocked by disk space** | Needs ~50 GB free (installer rule); ~30 GB free today |
| 11 | Windows partition | ❌ owner step (deferred by owner) | ~80–100 GB more |
| 12 | USB keyboard path under Windows | ⚠️ designed, untested | Cable swap required (debug host → drd0, hub → drd1) |
| 13 | Display on J457 | ⚠️ untested | DCP/DP855 never exercised; pinned m1n1 lacks this system-firmware version |
| 14 | Storage for Windows | ⚠️ emulated NVMe only (SoC-level, untested on J457) | Native AppleAns is main-only, read-only, broker-dependent (class F) |
| 15 | Networking | ❌ none built-in | USB network adapter is the interim plan |
| 16 | Recovery documented | ✅ | RECOVERY.md (incl. DFU revive/restore from the MacBook Pro) |

## What was downloaded

- Windows 11 ARM64 26H2 multi-edition ISO, build 26300.9457, en-us, from Microsoft (8 528 523 264 B, SHA-256 verified).
- Source code (git clones, read and built locally; not committed): paulsmir/windows-on-m1 (+ m1n1_windows, apple_silicon_platforms_mu
  and all pinned Mu submodules), NT-for-ASi repos, ZonatedCord/WatariBoot, cornch-k/NWOAS (reference only, unlicensed),
  AsahiLinux m1n1 / linux (sparse) / docs / asahi-installer / speakersafetyd / asahi-audio.
- Homebrew toolchain: llvm@22, lld@22, rustup (+ Rust stable, `aarch64-unknown-none-softfloat`), python@3.12, dtc, colima, docker;
  Docker image built from upstream `Dockerfile.build`.

## What was compiled

- Upstream J313 (MacBook Air) checkpoint, unmodified sources: firmware, m1n1 stage0/stage1/macho, boot.bin. Reproducible bit-for-bit.
- J457 (iMac) build: Mu firmware `J457_EFI.fd`, m1n1 with `PLATFORM=j457`, packed `boot.bin`, all validated by the upstream
  manifest verifier as `j457`. **These are build products only, not bootable on the iMac yet.**
- No Windows driver (needs a Windows + WDK host, which does not exist here).

## What was modified (patch series in `patches/`, all against pinned upstream commits)

- windows-on-m1 0001–0004: build-script compiler pin, `--platform j313|j457` across build/layout/manifest/ACPI tooling,
  `PLATFORM=j457` to m1n1, submodule bumps.
- apple_silicon_platforms_mu 0001–0004: new iMac2021TwoPortPkg + iMacFamilyPkg (DSDT OEM J457, AppleInput removed,
  **UART interrupt fixed 1097 → 605**, desktop FADT), opt-in SMBIOS identity module.
- m1n1_windows 0001: build-time board target, fail-closed J457 golden, ADT `target-type` board check, host tests.
- Every change keeps the J313 build byte-identical (proved by rebuild comparisons with a pinned version tag).

## What was developed from scratch

- The J457 platform packages' iMac-specific content, the platform switch in the build tooling, the board-identity check,
  the fail-closed J457 golden contract, the SMBIOS variant module, 10 new tests (7 Python, 3 C host).
- Project tooling: `scripts/env.sh`, `scripts/host-cc`, `scripts/privacy-scan.sh`; draft `tools/capture_j457_phase_a.py`.
- Documentation: all docs/ deliverables, research/ audits, BOOT_TEST_PROCEDURE.md, RECOVERY.md.

## What was successfully tested (and where)

| Test | Where | Result |
|---|---|---|
| Upstream + new Python tooling tests | this Mac (host) | 37+ pass |
| m1n1 host unit tests | this Mac (host) | 47/47 pass |
| J313 byte-identity across every change | this Mac (builds) | identical to M0 |
| ACPI DSDT content for J457 | disassembly (`iasl -d`) | OEM J457, COM0 605, XHC1 857, no APPL0001 |
| ISO integrity, USB media integrity | this Mac | verified |
| MacBook Pro ↔ iMac USB data link | this Mac (`ioreg`) | enumerates (USB 2, NCM) |

## What was NOT tested

- **Anything running on the iMac's hardware beyond macOS**: no m1n1, no UEFI, no WinPE, no Windows. Nothing was installed.
- The boot procedure, capture script, recovery steps, cable/port plan, display on the iMac panel, USB under Windows,
  emulated NVMe on J457.
- No QEMU or other simulation was used as evidence.

## Known to work on another device only (by those projects' own reports, not reproduced by us)

- Windows 11 desktop under the m1n1 hypervisor on MacBook Air M1 (J313: paulsmir), Mac mini M1 (J274: NWOAS, NT-for-ASi),
  Windows Setup first page on MacBook Pro M1 (J293: WatariBoot). GPU acceleration (J313, assisted mode only). BCM4378 Wi-Fi (J274, unlicensed code).

## Specific to this iMac

- iMac2021TwoPortPkg / iMacFamilyPkg, `PLATFORM=j457`, J457 board check, iMac21,2 SMBIOS, measured USB controller map
  (hub on drd0, debug host on drd1, so the cables must be swapped for assisted boot), no-Ethernet, speakers unsafe (no V/I sense).

## What remains incomplete (in order)

1. **Owner:** free ~50 GB → install the boot stub ("UEFI environment only", 13.5 firmware) following BOOT_TEST_PROCEDURE.md.
2. **Owner + project:** Phase A capture from the MacBook Pro → fill J457 layout + golden contract → rebuild.
3. Backport m1n1 firmware/display support for system firmware 20457 if Phase A shows the display path needs it.
4. Assisted boot to the Mu UEFI shell → WinPE from the USB stick → Windows Setup on an owner-created partition.
5. Windows ARM64 build host for drivers (owner decision) → USB PHY companion, native storage, network, audio (headphones), GPU.

## When to re-audit

Re-run this audit after step 2. The verdict can move to **READY FOR CONTROLLED BOOT TEST** only when the J457 launch
contract and layout are captured and the J457 build passes its own preflight with them.
