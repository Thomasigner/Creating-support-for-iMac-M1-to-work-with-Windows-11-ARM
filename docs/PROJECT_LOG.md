# PROJECT_LOG

Chronological record of actions, findings, corrections and decisions. Newest entries at the bottom.

## 2026-11-30 — Session 1

### Phase 1: hardware identification (read-only)
- Ran `system_profiler` (Hardware, Software, Displays, USB, USBHost, Thunderbolt, Audio, AirPort, Bluetooth,
  Ethernet, Camera, NVMe, Storage), `uname -a`, `sw_vers`, `sysctl hw.*`, `ioreg -p IODeviceTree`,
  `diskutil list`, `diskutil info /`, `networksetup -listallhardwareports`, `csrutil status`, `fdesetup status`.
- **Result:** iMac21,2 / J457AP / Apple M1 T8103 rev B1 / 7-core GPU / 8 GB / 256 GB. See MACHINE_PROFILE.md.
- `bputil -d` not run (requires root). Boot policy is recorded as *unverified, presumed Full Security*.

### Corrections to the brief (recorded, not silently absorbed)
1. "2023 model": **wrong**. The machine is the 2021 M1 iMac (iMac21,2). No 2023 M1 iMac exists; the 2023 iMac is M3.
2. "Samsung 32 GB": the attached Samsung stick reports **64.2 GB**. It held an Android phone's exFAT
   volume (`android`, ~3.3 GB of photos/videos). Owner stated the data is not needed.
3. Ethernet: macOS exposes `en0` "Ethernet", but it is backed only by `AppleBCM5701Placeholder` on PCIe
   port 2 with no matched driver. Most likely no Ethernet hardware is fitted. Owner to confirm.
4. On the first `diskutil list` pass the USB stick did not appear; it appeared on a later pass
   (enumeration/mount timing). Always re-run `diskutil list` immediately before any disk operation.

### Environment
- Project created at `bootcamp-imac/` (git repo, branch `main`).
- `gh` 2.55.0 is installed, but the keyring token for the active account is **invalid (HTTP 401)**. Owner must
  run `gh auth login` and name the target repository before anything can be pushed.
- DevFleet MCP server (`/ecc:devfleet`) is **not connected** in this session. The developer team is
  run as built-in Claude Code subagents instead (same isolation intent, no worktree auto-merge).
- Internal free space: ~28 GB. This constrains ISO download plus EDK2/Mu build trees.

### Phase 2: ecosystem audit started
Five parallel research agents launched:
1. paulsmir/windows-on-m1 source audit → research/AUDIT_windows-on-m1.md
2. NT-for-ASi organisation audit → research/AUDIT_NT-for-ASi.md
3. WatariBoot audit + ecosystem discovery → research/AUDIT_WatariBoot.md, research/ECOSYSTEM_DISCOVERY.md
4. Asahi-based J457 hardware map → research/HARDWARE_MAP_J457.md, research/J457_vs_J313_DIFFERENCES.md
5. Boot chain / USB boot / official Win11 ARM64 ISO → research/BOOT_CHAIN_AND_USB.md, research/WINDOWS_ISO_SOURCING.md

### Owner answers (2026-11-30)
- Partitions: deferred to a later stage ("I'll do it later, just worry about the other stuff for now").
  An earlier log line wrongly recorded this as "removed from scope entirely". Corrected the same day.
- GitHub: owner re-ran `gh auth login`; now authenticated. Target repo:
  `Thomasigner/Creating-support-for-iMac-M1-to-work-with-Windows-11-ARM` (PUBLIC; contained only an initial README).
- Ethernet: none fitted, Wi-Fi only. MACHINE_PROFILE updated.

### Agent results received
- Boot chain/USB/ISO (research/BOOT_CHAIN_AND_USB.md, research/WINDOWS_ISO_SOURCING.md): no direct USB boot on
  Apple Silicon. An internal APFS stub (m1n1 stage 1) + internal ESP are mandatory. USB can carry only the Windows
  installer payload. Official ISO: microsoft.com/software-download/windows11arm64, 26H2 (build 26300).
- windows-on-m1 (research/AUDIT_windows-on-m1.md): m1n1-hypervisor + vGICv3 + Project Mu. J313-only. `main`
  unbuildable (unreachable MU_BASECORE pin, issue #4). Buildable checkpoint: tag `j313-8core-native-input-v1`.

- NT-for-ASi (research/AUDIT_NT-for-ASi.md): no iMac/J457 platform anywhere (PR #17 "iMacFamilyPkg" closed, a stub).
  M1 covered for J274/J313/J293. Windows runs as a hypervisor guest driven from a second machine (`run_guest.py`),
  booting from USB 2.0 media; internal ANS is a stub. HAL-extension and ANS driver branches are untested skeletons.
  Maintainer rejects generative-AI contributions (PR #6), so our work will stay a local fork/patch series.
  - Checked: "Mu issue #23" (AIC_MASK_BIT bug) is a pre-existing upstream issue by another user (2026-10-12).
    **No issue, PR or comment was posted from the owner's account.** Subagents are research-only and never post publicly.

### Mistake: first push (commit b2daf00)
- The README write was blocked by a pre-write hook while the commit/push ran in the same batch, so b2daf00
  **deleted** the original one-line README instead of replacing it. It also included `research/HARDWARE_MAP_J457.md`
  while the Asahi agent was still writing it, before that file had been privacy-scanned.
- Fix: README restored and expanded (keeps the original title line); HARDWARE_MAP scanned afterwards and found
  clean (no serials/UUIDs/names). It is marked as in-progress until the agent finishes.
- Process change: commits are no longer batched with file writes; every file is privacy-scanned right before `git add`.

### Decisions
- USB stick: owner approved discarding its contents. **Erase deferred** until the boot-chain research
  fixes the partition layout and filesystem. The exact `diskutil` command and device identifier will be shown
  to the owner immediately before running.
- Asahi hardware map (research/HARDWARE_MAP_J457.md, research/J457_vs_J313_DIFFERENCES.md): SoC files identical to
  J313; board differences = no SPI input/battery, 4× SSM3515 speakers with **no V/I sense (disabled even in Linux)**,
  IMX364 camera, SMC fan. iBoot framebuffer is 30-bpp. DART uses 16 KB pages.
- WatariBoot + discovery (research/AUDIT_WatariBoot.md, research/ECOSYSTEM_DISCOVERY.md): WatariBoot = from-scratch
  MIT EL2 layer, J293 reached Setup page (desktop only in QEMU). NWOAS (J274) has the only BCM4378 Windows Wi-Fi code
  but **no licence**. Two iMac Mu scaffolds exist, neither built nor booted.
- Licences verified locally: m1n1_windows forks + WatariBoot + windows-on-m1 = MIT; upstream Asahi m1n1 = GPL-2.0
  for post-relicense code; Mu = BSD-2-Clause-Patent; NWOAS = none.

### Phase 2/3 deliverables written
- docs/EXISTING_PROJECT_AUDIT.md, docs/COMPONENT_REUSE_PLAN.md, docs/FEASIBILITY_REPORT.md.
- Base stack chosen: paulsmir lineage at tag `j313-8core-native-input-v1` (m1n1 `9cd80ac6`, Mu `8b4dc4b4`,
  MU_BASECORE `dcb182ec`), with a J457 Mu package templated on NT-for-ASi `MacMini2020Pkg`.
- Phase verdict: NOT READY — BOOT OR DRIVER INFRASTRUCTURE INCOMPLETE (feasible in principle; J457 work required).

### Phase 8 (partial): USB stick prepared
- Owner approved the erase ("Yes, erase it"). Re-verified `disk4` = external 64.2 GB Samsung "Type-C" immediately before.
- Ran `diskutil partitionDisk disk4 GPT FAT32 WININSTALL 16G ExFAT BCSTAGING R`. Result: EFI 209.7 MB, WININSTALL
  16.0 GB FAT32, BCSTAGING 48.0 GB exFAT, all verified with `diskutil info`. Staging tree created on BCSTAGING.
- See docs/USB_PREPARATION_REPORT.md. Contents (ISO, builds) not yet staged.

### Mistake (repeat): commit a2ee048 referenced a missing file
- Same failure class as b2daf00: the report's Write was blocked by the pre-write hook while a parallel Bash
  call edited README and committed. a2ee048 linked docs/USB_PREPARATION_REPORT.md without the file.
- The earlier "process change" was not actually followed. Corrective rule, now enforced: **a git commit is only ever
  sent in a later message, after every Write/Edit it depends on has returned success**, never in the same batch.
- Fixed in the following commit (report added, this log entry appended).

### Phase 4: Windows 11 ARM64 image acquired
- Owner approved ("Yes, download it"). Built-in browser on microsoft.com/en-us/software-download/windows11arm64 →
  "Windows 11 (multi-edition ISO for Arm64)" → English (United States) → signed CDN link (24 h).
- Downloaded `Windows11_Client_arm64_en-us_26300_9457.iso` (8 528 523 264 B, 555 s) straight to USB BCSTAGING.
  SHA-256 matches Microsoft's published "English 64-bit" hash `8992F2D2…6623E9C`.
- Inspected read-only: AArch64 bootaa64.efi; boot.wim = WinPE + Setup arm64 26100.9457; install.wim 7.61 GB =
  Home / Home SL / Pro, ARM64, 26300.9457. See docs/WINDOWS_IMAGE_REPORT.md.

### Phase 8 (continued): install media staged on WININSTALL (FAT32)
- rsync of ISO tree minus install.wim; `wimlib-imagex split install.wim install.swm 3800` → 2 parts (3.98 GB, 3.60 GB).
- Verification: 962/962 non-WIM files SHA-256-identical to the ISO; `wimlib verify` OK for both parts.
- Minor: one cosmetic `wimlib-imagex info --ref` call used an unsupported flag and printed usage. It was re-run correctly
  (`--header`: part 1/2, 3 images). No effect on the media.

### Phase 5: build environment assessed (nothing installed)
- Pinned tag requires Homebrew clang **exactly 22.1.8**. Homebrew default `llvm` is 23.1.6, but `llvm@22` = 22.1.8 exists.
  Upstream script uses `brew --prefix llvm` (unversioned), so a documented patch will be needed.
- Also needed: rustup (`aarch64-unknown-none-softfloat`), Python 3.10–3.12 (host has 3.15a2), Docker runtime for the
  Mu container (proposed: colima, a build-tool VM only). See docs/BUILD_ENVIRONMENT.md.

### Phase 5: build environment installed
- Owner approved ("Yes, install them"). `brew install llvm@22 rustup python@3.12 colima docker`: all succeeded.
- Verified: Homebrew clang 22.1.8 (exact upstream pin), rustc 1.100.1 + `aarch64-unknown-none-softfloat`,
  Python 3.12.16, colima 0.10.3 (vz, 4 CPU / 4 GB / 20 GB), docker 29.10.1, test container aarch64 Ubuntu 24.04.
- Deviation: colima disk 20 GB instead of proposed 30 GB (host free space ~28 GB).
- Issue: stale `credsStore: desktop` in ~/.docker/config.json broke `docker pull`. Worked around with a project-local
  DOCKER_CONFIG + DOCKER_HOST (scripts/env.sh). The owner's global Docker config was left untouched.
- Added scripts/env.sh (tested in bash and zsh).

### Owner update: second machine + USB stick ejected
- Owner has a **MacBook Air** to use as the second (debug host) machine. Model/chip not yet recorded.
- iMac has 2 USB-C ports only, so the owner needs a port free to connect the MacBook Air. Checked the stick was idle (no open
  files, ISO image not attached) and ran `diskutil eject disk4`: ejected cleanly. All staged media had already been verified.
- Port budget for the first assisted boot recorded in FEASIBILITY_REPORT (keyboard + dongle + stick share one port via hub).

### Correction + measurement: debug host is a MacBook Pro
- Owner corrected "MacBook Air" → **MacBook Pro**. The earlier log entry said MacBook Air. That entry stands as history and this
  one supersedes it.
- Owner plugged it into the iMac. Detected as Apple 05AC:1902 "MacBook Pro", USB NCM (Mac-to-Mac networking) at 480 Mb/s
  on the iMac's `usb-drd1` (with atc-phy1, dart-usb1). Thunderbolt showed no device, so the cable is USB 2 data, not TB.
  This is fine for the m1n1 proxy and also usable for DFU recovery.
- Port map measured: hub/keyboard on `usb-drd0`, MacBook Pro on `usb-drd1`. Upstream gives drd1 to Windows, so for
  assisted boots the two cables must be swapped. Recorded in MACHINE_PROFILE §6 and FEASIBILITY_REPORT.
- Owner: the MacBook Pro is a **2020 M1** (13-inch, board J293). Recorded in FEASIBILITY_REPORT as a possible
  known-supported reference target (no action planned).

### Phase 6 / milestone M0: upstream J313 baseline built
- Owner approved ("Yes, build it"). Fresh recursive clone of paulsmir/windows-on-m1 at tag `j313-8core-native-input-v1`
  into `~/BootCampBuild` (path without spaces). All submodules resolved, including MU_BASECORE `dcb182ec` (3.9 GB tree).
- Toolchain fixes: `brew install dtc lld@22` (lld is not bundled with llvm@22); `TOOLCHAIN`/`LLDDIR` exported;
  patch 0001 (build-script compiler-identity check honours `M1N1_LLVM_FORMULA`), committed locally as `1599c225`.
- Attempt 1 failed in a **host unit test** compile: Apple clang 21 `-Wunterminated-string-initialization` on upstream's
  intentional 8-byte magic. Firmware objects were fine. Fix: `scripts/host-cc` wrapper. The first version had the flag in the
  wrong position (overridden by the caller's later `-Wextra`), so it was corrected and verified before rerunning.
- Attempt 2 succeeded (4 min): 44/44 host tests ok; SHA256SUMS 5/5; upstream manifest verifier passed; provenance
  clang 22.1.8, sources clean. See docs/BUILD_REPORT.md. Artifacts are J313-only and not for installation on the iMac.
- Disk: free space fell to 8.4 GB (colima data disk 9.5 GB). Pruned Docker build cache + fstrim → 2.1 GB, 16 GB free.
  Owner then freed more space (18 GB free). Rule adopted: check free space before each build and stop below ~10 GB.

### J457 firmware/hypervisor design (research/J457_MU_PACKAGE_DESIGN.md, research/J457_HYPERVISOR_DELTA.md)
- Design agent (read-only: ioreg/sysctl/system_profiler + source) found every MMIO base/IRQ the J313 stack hard-codes
  identical on J457 (usb-drd1 0x502280000 IRQ 857, uart0 0x235200000 IRQ 605, 8 CPU MPIDRs). MADT/GTDT/PPTT reusable.
- Spot-checked by lead: DSDT.asl:134 COM0 IRQ 1097 (T600x value; Asahi t8103.dtsi:881 = 605): a real bug for J457;
  DSDT.asl:164 XHC IRQ 857 = drd1; hv/__init__.py:2006-2030 deletes the proxy's own USB controller from the guest ADT,
  so the debug host must move to drd0 and the hub to drd1 (confirmed requirement).
- Display concern revised: guest uses a 32-bpp virtual framebuffer scaled by DCP; iBoot's 30-bpp buffer is m1n1-console only.
- Exact launch values (`ram_size`, `firmware_base`, `boot_args_base`) depend on the stub's iBoot and **can only be captured
  from a real m1n1 boot on J457**. Standalone launch must refuse until captured.
- **Correction:** EXISTING_PROJECT_AUDIT/COMPONENT_REUSE_PLAN listed the DCP `J313AP` gate and hard-coded ESP LBA/GUID
  as J457 work. Both exist only on upstream `main`, not at our pinned tag. Docs corrected.

### M1 increment 1: J457 Mu platform package compiles
- Owner approved ("Yes, start it"). Branch `bootcamp/j457` in mu: `799b1f71` (rename-only clone), `02f73772` (J457 values,
  new iMacFamilyPkg). Purely additive (14 new files, 0 modified).
- J457 FD built in the container (exit 0, `J457IMAC2021TWOPORT_EFI.fd`, sha256 6cbb6bda…). `iasl -d` confirms OEM J457,
  COM0 IRQ 605, XHC1 IRQ 857, no APPL0001.
- J313 regression gate: full release rebuild, SHA256SUMS byte-identical to M0 (also proves reproducible builds).
- Disk: dipped to 20 GB free during builds. Docker cache pruned + fstrim → 29 GB free; colima stopped.
- Not bootable on J457 yet: guest layout values are provisional J313 copies pending an on-device capture.

### M1 increment 2: build-tooling platform switch
- Owner approved ("Yes, continue"). Root branch `bootcamp/j457` `d4f2e407`: `--platform j313|j457` across
  build-standalone.sh, generate_guest_layout.py, artifact_manifest.py, verify_apple_input_acpi_aml.py (--expect-absent);
  config/j457-guest-layout.json (provisional J313 copy); 7 new tests; mu gitlink → `b9aeb15e`.
- **Correction of own increment-1 work:** "PROVISIONAL" comment in the generated J457GuestLayout.dsc.inc would fail the
  generator's byte-exact --check. Removed (mu `b9aeb15e`, patch 0003).
- **Mistake caught:** first dry-run comparison ran in zsh (no word splitting), so 2 baselines were usage text. Redone in
  bash against the original script: 12/12 identical.
- Gates: 37/37 tests; J313 real release byte-identical to M0; J457 real release builds and validates as `j457`.
  m1n1 binaries in dist/j457 are identical to J313's (m1n1 still J313-targeted). Not bootable on J457.

### Mistake (repeat): privacy scan silently skipped
- Commit `f190229`'s pre-commit privacy grep failed on a zsh glob (`--include=*.md`), so the commit was pushed unscanned.
  The same class (shell quirk silently skipping a check) occurred earlier with the dry-run loop.
- Post-hoc scan of all 8 files in `f190229` (including the .gz log): **0 hits**. Nothing private was published.
- Corrective action: `scripts/privacy-scan.sh` (bash, scans staged files incl. .gz, non-zero exit on any hit). Machine-specific
  patterns live in the git-ignored `.privacy-patterns`. A first draft embedded identifier fragments in the published script.
  That was caught before writing and redesigned. Tested: planted leak fails; all 37 tracked files pass.
- Rule from now on: `scripts/privacy-scan.sh && git commit …` (the scan gates the commit).

### Owner: "proceed with everything for now automatically as I will be away from the computer" (2026-11-30)
- Interpreted within the standing safety limits: software/build/docs only. No boot-stub install, partitioning, SSD,
  firmware, NVRAM or boot-policy changes. Everything committed and pushed.

### M1 increment 3: hypervisor J457 target
- m1n1 `bootcamp/j457` `6a55d379`: `make PLATFORM=j457`, `HV_LAUNCH_TARGET`, fail-closed J457 golden, J457-only ADT
  `target-type` board check, 3 host tests. Root `643ef8ff` passes `PLATFORM=j457` and bumps the m1n1 gitlink.
- Own mistake fixed: first `hv_board_target.h` included m1n1 `types.h`, which clashed with libc in host tests, then used
  `false` without includes. Made include-free.
- **J313 gate initially FAILED** (m1n1 binaries differed from M0). Root cause: `version.sh` embeds `git describe`. Proved
  with a controlled build: 16 differing bytes = tag only. With `M1N1_VERSION_TAG=9cd80ac6`, all 5 J313 artifacts are
  byte-identical to M0. Earlier increments' gates were valid only because m1n1 had not moved. Gate method updated.
- A Bash pre-tool hook flagged the experiment's scratch-dir removal and committed-ref checkouts as destructive. Facts
  presented; rollback is switching m1n1 back to `bootcamp/j457`.

### Driver inventory (docs/DRIVER_COMPATIBILITY.md)
- At our pinned tag the only Windows driver source is AppleInput (not applicable to iMac). AppleAns (storage) and AppleAgx
  (GPU) exist only on upstream `main`/other branches. AppleAns is "native read-only V1, not hardware qualified" and needs a
  main-only hypervisor ANS broker. **COMPONENT_REUSE_PLAN row 2b corrected from C to F.**
- No Windows driver compiled (no WDK host). NWOAS BCM4378 Wi-Fi/BT: unlicensed, reference only.

### Mistake: source edited while a build was running
- While a background J313 "final" rebuild (to restore true-tag provenance in dist/j313) was running, the shared Mu source
  `SmbiosInfoDxe.c` was edited for the SMBIOS work. That build therefore saw a dirty tree.
- Effect: upstream's manifest gate refused to publish ("tracked source is dirty", exit 2). The atomic publish did not
  happen, so `dist/j313/release` kept the previous verified (tag-pinned) build. No mixed artifact was produced.
- Rule adopted: **never edit `~/BootCampBuild` while any build is running.** Background build state is checked before
  every edit there.

### SMBIOS identity for J457 (Mu `1b5714f0`, root `ac78165f`)
- Upstream `SmbiosInfoDxe.c` ignored `PcdSmbiosSystem*` (hard-coded "Not Specified", chassis 0x0A Laptop).
- Added opt-in variant module `SmbiosInfoDxePlatform.inf` (same source, `-DAPPLE_SMBIOS_PLATFORM_IDENTITY
  -DAPPLE_SMBIOS_CHASSIS_TYPE=0x0D`). Only the iMac package uses it. Serial number deliberately stays "Not Specified".

### Owner-run boot-test procedure + recovery guide (docs/BOOT_TEST_PROCEDURE.md, docs/RECOVERY.md)
- Drafted by a read-only documentation agent; reviewed by lead. Every state-changing step carries the brief's block
  (what changes / why / reversible / recovery / risks / user interaction). STOP points S0–S7.
- Verified by lead: asahi-installer `src/main.py:14,19` MIN_FREE_OS=38GB, MIN_INSTALL_FREE=10GB, so **~50 GB free is
  needed just to install the boot stub** (more than the earlier ~3 GB estimate). Our m1n1 fork's firmware table ends at
  15.0 (`firmware.c:43`); the iMac's system firmware mBoot-20457.41.3 is newer, so display behaviour after chainload is unvalidated.
- Lead edits before publishing: RECOVERY.md delete commands changed from literal `disk4`/`disk0s5` to placeholders
  (`disk4` was the USB stick earlier today; pasted unedited, the commands now fail harmlessly).
- **Correction:** research/J457_HYPERVISOR_DELTA.md called `probe.py` read-only. It imports `m1n1.setup`, which resets a
  PMU boot-error counter. Reaching proxy mode also needs an ESP `boot.bin` rename (a disk write). Doc corrected.
- tools/capture_j457_phase_a.py: draft capture script (reads boot-args/ADT over the proxy, avoids `m1n1.setup`, writes the
  raw ADT only to a private 0600 directory). Syntax-checked, **never run on hardware**.

### Session-1 close-out
- SMBIOS gates: J313 tag-pinned build byte-identical to M0; J457 builds; identity strings present; J313 republished with
  true tag. Patches mu/0004 + windows-on-m1/0004. Docker cache pruned, colima stopped, ~30 GB free.
- FEASIBILITY_REPORT updated (stub needs ~50 GB free; m1n1 firmware table gap).
- docs/PREINSTALLATION_READINESS.md: **NOT READY — BOOT OR DRIVER INFRASTRUCTURE INCOMPLETE**. Next owner step: free
  ~50 GB, then BOOT_TEST_PROCEDURE.md Stage 1 + Phase A capture with the MacBook Pro.

## 2026-12-01: Session 1 (continued)

### Owner freed disk space; Stage 1 prerequisite check (read-only)
- macOS container free space: **57.9 GB** (was ~30 GB). Meets Plan B (boot infrastructure only, needs ≥ ~50 GB): the
  installer can release up to ~19.4 GB while keeping macOS > 38.5 GB free; the stub + ESP use 3 GB.
- Read-only checks: P2 no local snapshots ✅; P3 free space ✅; P5 admin secure token enabled ✅; SIP enabled, FileVault on ✅;
  P12 no external disk attached ✅; P6 Activation Lock enabled (owner must know the Apple Account password).
- **P1 FAILED: no Time Machine destination is configured, so no backup exists.** Per BOOT_TEST_PROCEDURE STOP S0, Stage 1
  must not start until a verified backup exists.
- Still owner-only: P4 FileVault recovery key at hand, P7 power, P8 no staged macOS update, P9 MacBook Pro macOS ≥ 14,
  P10 physical port identification, P11 Startup Options rehearsal, P13 private baseline incl. `sudo bputil -d`.
- The installer (Stage 1) is not run by this project: it resizes the internal SSD and requires the owner's
  password and physical 1TR steps.
- **Owner decision (2026-12-01): "Skip the backup".** P1 waived; risk explained (a failed APFS resize or a DFU *restore*
  could lose data, and there is no copy). Recorded in BOOT_TEST_PROCEDURE P1. Stage 1 proceeds as an owner-run step.

### Stage 1 executed by the owner (2026-12-01): boot infrastructure installed ✅
- Owner ran the Asahi installer v0.9.2 from normal macOS: resized the macOS container 245.11 → 233.0 GB (minimum offered
  225.37 GB, overhead 0 B), then installed "UEFI environment only" named `Windows` (3.00 GB). "Installation successful".
  Install report declined. Identifiers (VGID, ESP PARTUUID) kept out of this repo.
- 1TR "Finish Installation" completed by the owner. **Evidence:** selecting `Windows` in Startup Options boots
  `U-Boot 2026.07-asahi-v2026.07-3`, `Model: Apple iMac (24-inch, 2x USB-C, M1, 2021)`. Apple firmware, the stub's
  Permissive LocalPolicy and m1n1 stage 1 all work on this iMac.
- Read-only check from macOS afterwards: disk0s3 = 2.5 GB stub container, disk0s4 = 500 MB ESP "EFI - WINDO", 9.1 GB free,
  macOS container and System Recovery intact; SIP enabled; FileVault on. Synthesized disk numbers renumbered
  (macOS container now disk4), so identifiers must always be re-checked.
- **Crash loop explained:** the Windows USB stick was attached (procedure P12 says unplug it). U-Boot's autoboot found
  `\EFI\BOOT\BOOTAA64.EFI` on it and launched Windows Boot Manager, which cannot run on plain U-Boot (no ACPI/vGIC) →
  "Synchronous Abort" → reset → repeat. Harmless (nothing written).
- **Default boot volume is still the stub** (`bless --getBoot` → stub container): Step 6 (Always Use Macintosh HD) not yet
  in effect, so normal power-ons go to U-Boot.
- **New finding: keyboard.** U-Boot: "Failed to get keyboard state from device 320f:505b" (Evision RGB keyboard). U-Boot's
  USB keyboard driver needs HID boot protocol. Mu's UsbKbDxe also relies on boot protocol [I], so this keyboard may not
  work in our UEFI either. Recommend a plain boot-protocol USB keyboard for firmware stages. Windows' full HID stack should handle
  it later. Phase A capture does not need the iMac's keyboard (driven from the MacBook Pro).
- Owner set the startup disk back to Macintosh HD. Verified read-only: `bless --getBoot` → the `Macintosh HD` volume in
  the macOS container. **Stage 1 (STOP S5) complete**, except P13/S5's `sudo bputil -d` comparison, which only the owner can run
  (expected: Macintosh HD still Full Security).

### Phase A started (owner approved "Yes, start Phase A")
- A0: built J457 debug profile `dist/j457/debug-off` (exit 0). Bundle `wom1.zip` (7.1 MB) for the MacBook Pro: proxyclient,
  requirements, tools/, probe.py, dist/j457/{debug-off,release}, capture script, PROVENANCE.txt with SHA-256s. Pinned to
  root `ac78165f`, m1n1 `6a55d379` (proxy ABI must match). Transfer by AirDrop: the USB stick had been unplugged.
- **Mistake caught:** the first copy-to-stick attempt used a guard (`[ -n "$V" ] && …` inside an `&&` list) that does not trip
  `set -e`. With the stick absent the destination resolved to `/APPLE-SILICON-WINDOWS`, and writes were attempted at the
  system root. All were refused by the read-only sealed system volume ("Read-only file system"). Verified nothing was
  created. Redone with `bash -euo pipefail` and explicit `|| exit` guards.
- MacBook Pro: Python already installed (owner verified).
- A1 done by owner with `scripts/phaseA-esp.sh proxy`; iMac booted the `Windows` entry into m1n1 "Running proxy".
  The MacBook Pro enumerated two new `/dev/cu.usbmodem*` devices (proxy + vUART) on the first try.
  Privacy note: on macOS hosts these device names embed the iMac's serial number; never commit them.
- **Mistake: incomplete bundle.** `tools/proxy_port_roles.py` crashed on the MacBook Pro: proxyclient `sysreg.py` loads
  `m1n1_windows/tools/arm_regs.json`, and the bundle only had the root `tools/`. Fixed (rev2 adds `m1n1_windows/tools/`).
  This time verified **before** handing over: fresh copy + clean venv, Homebrew hidden from PATH (as on the MacBook Pro):
  all proxyclient modules import, scripts parse, port probing runs up to device detection. Also found: proxyclient
  runs `brew --prefix llvm` (2 s timeout) at import when Homebrew exists; harmless when Homebrew is absent.

### Phase A captures completed (2026-12-02 UTC) → research/J457_PHASE_A_CAPTURE.md
- Owner ran both captures from the MacBook Pro (rev2 bundle). Capture #1 (stub stage 1 proxy) and capture #2 (our J457
  m1n1 chainloaded into RAM) both succeeded. **First code of ours running on this iMac: J457 m1n1 6a55d379.**
- All A7 sanity checks pass (J457, 8 CPUs, 8 GiB, mBoot-20457.41.3, drd0/drd1/uart0 addresses+IRQs). Stub firmware
  string not decoded by the script (open item).
- Computed via hv_assisted_layout.c: firmware_base 0x8510b4000 (same as J313), **boot_args_base 0x853454000** (J313
  0x8533e8000), guest ram_end 0x9d7a24000, ram_size 0x187a24000.
- **Blocking finding:** 13 coprocessor carve-outs (240 MiB, 0x860500000–0x86f518000) lie inside the guest RAM window,
  entirely within the provisional RAM-disk region. Neither the pinned hypervisor nor Mu excludes carve-outs. **No guest
  launch on J457 until the layout moves the RAM disk and excludes carve-outs.**
- facts-*.json committed to build-output/m1-j457-capture/ (privacy-scanned). Raw ADTs remain private on the debug host.

### Carve-out-safe J457 layout (owner: "Yes, fix the layout")
- Root `20ca2a2d`, m1n1 `2815cb18`, Mu `e735b6cf`; patches windows-on-m1/0005, m1n1_windows/0002, apple_silicon_platforms_mu/0005.
- J457 layout: boot_args 0x853454000, RAM disk 0x8e0000000 (clear of 0x860500000–0x86f518000). Separate J457 m1n1 layout
  header; J313 header and code unchanged.
- Mu (J457 only): reserves every `/chosen/carveout-memory-map` region inside system memory. Verified in the linked J457
  `PrePi/Sec.efi`, absent from J313. (Objects are LLVM bitcode, so the first string check on `.obj` files read 0. Re-checked on
  linked `.efi`.)
- m1n1 (J457 only): VALIDATE stage refuses launch (`reason=carveout`) if a carve-out overlaps any fixed guest region.
- Gates: 48/48 host tests, 40/40 Python tests; J313 release with pinned m1n1 tag **byte-identical to M0**; J457 release +
  debug builds OK; J313 republished with true tag.
- Not done: hypervisor stage-2 exclusion of carve-outs (defence in depth); Phase B golden snapshot.
- Slips: a zsh variable holding git `-c` options was not word-split, so the commit chain stopped before any commit. Redone with
  GIT_* env vars. macOS `strings` rejects m1n1's Mach-O; used `grep -a` on the raw stage binaries instead.

### Phase B procedure drafted (docs/PHASE_B_PROCEDURE.md): BLOCKED pending code changes
- Read-only safety analysis by a research agent; lead verified the three key claims in code:
  - vNVMe passes guest writes to the internal SSD (`hv_nvme_queue.c:399-430`), no read-only mode;
  - EDK2 `PartitionDxe` auto-restores a GPT it judges invalid (`Gpt.c` `PartitionRestoreGptTable`), i.e. could write the
    internal disk unprompted;
  - `run_uefi.py` always sends a J313 descriptor (`tools/j313_launch_descriptor.py:10,40`), which J457 m1n1 rejects (fails safe).
- Blockers: BL-1 read-only vNVMe build (C1), BL-2 `--target j457` (C2), BL-3 `--stop-before-start` for the contract
  snapshot (C3), BL-4 live-address guard (C4). Recommended: port the carve-out check to assisted mode (C5).
- Other findings: UEFI variables are RAM-only (no NOR/NVRAM writer); `WindowsAutoBootDxe` auto-launches
  `\EFI\BOOT\BOOTAA64.EFI` from any non-removable disk with no opt-out; physical display path forbidden for Phase B
  (virtual display to the MacBook Pro instead).
- **Correction:** J457_PHASE_A_CAPTURE.md said an assisted launch needs only `--layout`; it also needs C2 + C4. Also noted:
  assisted mode bypasses the m1n1 carve-out check. Doc corrected.

### Phase B safety changes implemented (owner: "Yes, implement them")
- Engineering agent implemented C1–C5; lead reviewed. m1n1 `58170fa5` (read-only vNVMe, `make NVME_READ_ONLY=1`), root
  `f4d2c13c` (`--nvme-read-only` → dist/j457/debug-off-ro, manifest flag), root `0c655ba3` (run_uefi.py `--target j457`,
  `--stop-before-start`, J457 live-layout guard, J457 carve-out guard; `tools/assisted_launch_guards.py`, 22 tests).
  Patches m1n1_windows/0003, windows-on-m1/0006–0007.
- Lead verification: refusal at `hv_nvme_queue.c:438-441` precedes the only backend write at `:456-459`. Re-ran
  `hv_nvme_queue_ro_test`, `hv_nvme_queue_test`, `hv_carveout_check_test`, assisted-guard/J457/descriptor Python tests: all ok.
- Agent-reported gates: 53/53 host tests; 138/138 Python tests; J313 dry-run 12/12 identical; `run_uefi.py --dry-run` 16/16
  identical for defaults; J313 release with pinned m1n1 tag byte-identical to M0; J457 RO and normal debug builds validated.
- Not tested on hardware. Next: rebuild the MacBook Pro bundle, owner reviews PHASE_B_PROCEDURE, then B2 → B1.
- Phase B MacBook Pro bundle `wom1-phaseB.zip` (18 MB, root `0c655ba3`): full root tooling minus Mu sources and J313
  builds, incl. `dist/j457/debug-off-ro`. Smoke-tested in a clean venv with Homebrew hidden: `run_uefi.py --help` shows
  `--target/--stop-before-start/--layout/--contract-output`, and the RO manifest validates "(NVMe read-only)". Not yet sent to
  the MacBook Pro; Phase B awaits owner review of docs/PHASE_B_PROCEDURE.md.
- Phase B bundle rev2: step B2.3 compares against `build-output/m1-j457-capture/facts-chainloaded.json`, which was
  missing from the bundle (caught by lead before handing over). Added. Owner starting Phase B B0/B2 ("Yes, guide me").
- Phase B on the MacBook Pro: `run_uefi.py --dry-run` failed with "unsupported operand type(s) for |". Reproduced locally
  with Apple Python 3.9.6: upstream `virtual_display.py:84` uses PEP 604 syntax (needs 3.10+; upstream BUILD.md says
  3.10–3.12). Our bundle tests had used Python 3.12, so they missed it. Fix: owner installs Python 3.12 (python.org) on the
  MacBook Pro and rebuilds proxyenv. Prerequisite added to PHASE_B_PROCEDURE. Lesson: test bundles with the debug
  host's actual Python version.
- Owner installed Python 3.15 on the MacBook Pro. Lead tested the Phase B bundle on Python 3.15.0a2 here: dry run OK,
  proxyclient/hv imports OK, scripts parse. Prerequisite relaxed to "3.10 or newer".
- Phase B B2.2 on the MacBook Pro: `chainload.py` failed at "Copying stub..." with `/opt/homebrew/opt/llvm/bin/clang: No such file`.
  Cause [V]: proxyclient `toolchain.py` uses Homebrew LLVM whenever `brew` is on PATH; `asm.py` needs clang + ld.lld +
  llvm-objcopy + llvm-nm to assemble the chainload stub on the host. Apple CLT lacks ld.lld and llvm-objcopy. Why Phase A
  worked is unresolved [I: Homebrew likely installed on the MacBook Pro since]. Fix: `brew install llvm lld` on the MacBook Pro.
  The iMac was left in stage-1 proxy mode with chainload data partly copied into RAM (no jump), so it must be power-cycled
  before retrying. Added prerequisite to PHASE_B_PROCEDURE.
- Phase B attempt 1 (owner, 2026-12-02): after `brew install llvm lld`, chainload of `dist/j457/debug-off-ro/m1n1.macho`
  succeeded (our read-only J457 m1n1 ran on the iMac). B2.3 re-capture vs Phase A: **identical on every gated field**
  (expected differences only: m1n1_base 0x805dc8000, adt_built_size 0x59790, top_of_kernel_data 0x80654c000).
- B2.4 did not run: `--stop-before-start` was typed as `--stop-beforestart`; argparse rejected it before any device access, so
  no contract file exists. To redo B2.4 (no iMac state was changed by the failed command).

### Phase B B2 completed on the iMac (2026-12-02): J457 launch contract captured ✅
- Owner ran B2 (read-only m1n1 `dist/j457/debug-off-ro`, `run_uefi.py --target j457 --stop-before-start`).
  Log ends `STOP-BEFORE-START: checkpoints 0-3 captured; guest NOT started`; no SPRR/entrypoint lines.
- On hardware, verified: J457 live-layout guard OK; carve-out guard OK (64 carve-outs, none overlaps); 8 CPUs started;
  PSCI + vGIC up; ANS/NVMe up with `READ-ONLY build, guest writes are refused` (namespace 239372 MiB); drd0 removed from the
  guest ADT (cable plan correct); firmware at the predicted 0x8510b4000; boot args at 0x853454000.
- Contract decoded (`build-output/m1-j457-phaseb/j457-contract.json`): 4 checkpoints; target J457; RAM 0x850000000+0x187a24000;
  entry 0x8510b4000; args0 0x853454000; 8 MPIDRs; one IRQ route 857→857; 8 regions as predicted; CPU sysregs from cp1
  (HACR 0x317000000014000, MDCR 0xf00, ACTLR 0x1c00) identical to J313's golden values.
- Observation: stage-2 maps 0x850000000–0x9d7a24000 as RAM-HIGH (includes the coprocessor carve-out span), and also
  0x9d9724000–0x9e6e20000 (DCP region). Known follow-up 2c; the guest is kept out by Mu's reservation.
- Next: write `hv_launch_golden_j457.c` from this contract (engineering), then B1 (assisted boot to the UEFI shell).

### Phase B B1 run 1 on the iMac (2026-12-02): J457 UEFI reached `Shell>` ✅ PASSED (verified from hv-b1.log)
- Owner ran B1 (read-only m1n1 `dist/j457/debug-off-ro`, `run_uefi.py --target j457 --display-mode virtual`).
  **Our J457 Project Mu firmware booted under the hypervisor on the iMac and reached the UEFI Shell** (photo of the
  virtual display): `Press ESC in 1 seconds to skip startup.nsh …` then `Shell>`. No Windows boot was attempted.
- Shell mapping table (photo) shows FS0 a VirtualDisk, FS1 `MemoryMapped(0xB,0x8510B4000,0x852E3FFFF)` (our FV at the
  predicted firmware base), and BLK devices on `PciRoot(0x0)/Pci(0x0,0x0)/NVMe(0x1,…)/HD(n,GPT,…)`: the internal SSD's
  partitions are visible through the emulated **read-only** NVMe.
- `hv-b1.log` shows firmware text as `TTY> FW>` lines; the visible tail is Mu DEBUG noise from UsbBusDxe
  (`UsbBusRecursivelyConnectWantedUsbIo: TPL before/after connect is 8`, the hub-polling timer). Not an error.
- **Mistake in my run sheet, corrected:** I said firmware output would appear in the miniterm (VUART) window. In this fork
  `hv_vuart.c` sends firmware output to the m1n1 console (hv log); VUART carries only keyboard input. PHASE_B_PROCEDURE
  B1.4 and the expected-output table now say so.
- miniterm exited with `SerialException: device reports readiness to read but returned no data` (CDC port went away),
  so the read-only shell commands (ver / smbiosview / memmap / map -r) were not typed.
- **Verified from `hv-b1.log` (2435 lines; kept private, it contains host paths):**
  - hypervisor: J457 carve-out check `64 carve-outs, none overlaps`; LAUNCH_CONTRACT checkpoints 0-3; NVMe
    `READ-ONLY build`; `Jumping to entrypoint at 0x8510b4000`;
  - Mu PrePi: `UEFI Memory Base = 0x9CFA24000` (top of the 0x187a24000 window); all 13 carve-outs reserved by region id
    (19, 23, 158, 159, 163, 165, 167, 176, 179, 180, 181, 182, 190, matching Phase A) and
    **`13 carve-out(s) reserved inside system memory`**; `RAMDisk window 0x8E0000000 + 0x40000000`;
    `low DRAM window 0x100000 + 0x3FF00000, backed by 0x8A0100000`;
  - DXE: SMBIOS types 0/1/2/3/4/7/16/17/19 installed, product `iMac (24-inch, M1, 2021)`; ACPI tables installed
    (FACP, DBG2, MCFG, APIC, PPTT, GTDT, DSDT); `BootRamdiskHelperDxe: no preloaded RAMDisk … falling back to the FV`;
  - `WindowsAutoBootDxe: checking 1 filesystems` and **no `starting`**; BDS booted `Internal UEFI Shell 2.0`;
  - **`NVMe write REFUSED`: 0 occurrences** (the firmware never tried to write the internal SSD);
  - USB on drd1: xHCI root hub up, the user's 4-port hub enumerated and devices behind it connected.
- Benign/explained: `Error: Image … start failed: 00000001` is AcpiPlatform.efi returning `EFI_REQUEST_UNLOAD_IMAGE`
  (=1) by design after installing its tables (`AcpiPlatform.c:962`). A few `XhcCheckUrbResult: STALL_ERROR` on control
  transfers during HID setup (device-rejected class requests, recovered by endpoint reset). UsbBusDxe TPL lines are DEBUG
  noise. `[LockPolicyInterfaceAtReadyToBoot] Unit test mode is enabled`: debug-build variable policy, note for release.
- Session end: `Event checksum error` on one framebuffer event, then `OSError: [Errno 6] Device not configured` from
  `hv_start`: the USB device vanished when the owner held power, which also explains the miniterm exit. Not a firmware fault.
- Not done this run: the read-only shell commands (no input window). Optional re-run if we want `memmap` proof that the
  carve-outs appear as Reserved in the final UEFI map.

### Follow-up 2c: carve-outs removed from the hypervisor's stage-2 map (owner: "Stage-2 fix first") ✅ built, hardware check pending
- **Why:** B2 showed stage 2 mapping the whole guest window 0x850000000–0x9d7a24000 as RAM, including the 13 coprocessor
  carve-outs. Only Mu's UEFI memory map kept the guest out of them.
- **Change (J457 only):** `hv_carveout_holes()` (m1n1 `hv_carveout_check.h`) clips, sorts and merges the in-window
  carve-outs: the 13 become **6 holes**:
  - 0x860500000–0x863014000
  - 0x864000000–0x86bc04000
  - 0x86bc08000–0x86bc48000
  - 0x86bc4c000–0x86c08c000
  - 0x86c090000–0x86d090000
  - 0x86d094000–0x86f518000

  The 16 KiB RAM gaps between them stay mapped.
  - **Standalone:** `map_stage2()` calls `hv_unmap()` per hole right after mapping RAM. It fails closed if no
    carve-outs were collected or a hole is misaligned.
  - **Assisted:** `run_uefi.py --target j457` deletes the RAM-LOW/RAM-HIGH tracers over each hole after `load_raw()`,
    so the next `pt_update()` unmaps it. This is the same mechanism upstream uses for TZ carve-outs.
- **Tests:**
  - C host test with the Phase A map (6 holes, totals, clipping, overlap, misalignment, capacity).
  - Python: the proxyclient's **real** `add_tracer`/`del_tracer`/`pt_update` and `RangeMap` code, run on host.
    It unmaps exactly the 6 holes, no mapping overlaps a hole, and mapped pieces plus holes tile RAM with no gaps.
  - Launch-contract budget: +12 stage-2 records, so 46 → 58 of 64.
  - All m1n1 host tests pass.
  - Full Python suite: 5 failures, all pre-existing. Four modules need `pyserial` (absent on this Mac), and
    `test_apple_input_acpi` fails identically on the unchanged tree.
- **Gates:**
  - J313 release with `M1N1_VERSION_TAG=9cd80ac6`: **all 5 artifacts byte-identical to M0**. The J313 binary has no
    hole message.
  - J313 normal release rebuilt.
  - J457 `debug-off-ro` rebuilt, with both the hole message and the READ-ONLY message present.
- **Commits:** build tree root `c42cce464`, m1n1 `8f34ab8a`. Patches `m1n1_windows/0004` and `windows-on-m1/0008`.
- **Mistake caught:** the two new local build-tree commits used this Mac's own git identity. The public patch headers were
  rewritten to the project identity. The local commits were not amended because a build was running (HEAD must not
  move mid-build). The build repos' local git config now uses the neutral identity.
- **Not yet verified on hardware:** a B1 re-run must show the six `Unmap carve-out hole` lines, `6 carve-out hole(s)
  removed`, `Shell>` again, and **no data abort in 0x860500000–0x86f518000** (procedure B1 row 8). Above-RAM carve-outs
  (14 iBoot framebuffer, 50 DCP) stay mapped as before.

### Phase B B1 run 2 on the iMac (2026-12-02): stage-2 holes ✅ verified; firmware stopped by an SError (TLB race, fixed)
- Owner re-ran B1 with the stage-2 update (log 26262 lines, kept private; contract decoded to
  `build-output/m1-j457-phaseb/b1-run2-contract.json`).
- **2c verified on hardware:**
  - the log shows the six `Unmap carve-out hole [...]` lines and `J457 stage-2: 6 carve-out hole(s) removed from guest RAM`;
  - the contract (checkpoint 3, 58 stage-2 records as predicted) shows exactly the 6 holes as UNMAP;
  - HW mappings cover only the 16 KiB RAM strips between them and the rest of the window;
  - no HW mapping overlaps a hole;
  - the other gates match run 1: 13 carve-outs reserved by Mu, RAM disk 0x8E0000000, READ-ONLY backend,
    **0 `NVMe write REFUSED`**, no data abort in 0x860500000–0x86f518000.
- **New failure:** at `NvmExpressDriverBindingStart`, the firmware's first read of the virtual NVMe BAR (0x400000000)
  raised an **SError**:
  - `ESR 0xbe000000`, `L2C_ERR_ADR 0x300000400000000`;
  - this was then followed by 733 more SErrors, mostly at 0x40000001c (a few at the UART);
  - the shell was never reached, and the owner powered off.

  The read went to the **real bus** instead of the hypervisor's trap.
- **Root cause (code):**
  - `hv_nvme_map_bar()` installs the BAR trap at runtime, from a guest PCI config write.
  - It replaces the /arm-io hardware pass-through mapping over 0x400000000 without any TLB invalidation.
  - Neither `hv_map()` nor the NVMe or PCI code flushes; the only flushes are at `hv_init` and in the proxyclient's
    `pt_update()`, and no `pt_update()` ran after guest start in either run (no `PT[` lines after start).
  - A cached pass-through translation therefore bypassed the trap. Run 1 executed the same sequence (BAR armed during
    PCI scan, re-armed at binding start) without hitting it: a timing-dependent race.
  - It is not in the hole code: no fault anywhere near the holes, and holes only touch 0x86xxxxxxx RAM. I cannot
    prove the extra stage-2 work did not change the timing enough to expose it.
- **Fix:** J457-only `NVME_BAR_TLB_SYNC()` (`dsb ishst; tlbi vmalls12e1is; dsb ish; isb`) after every runtime BAR
  map/unmap. Committed as m1n1 `4474ab98`, root `81fb6b16d`; patches `m1n1_windows/0005`, `windows-on-m1/0009`.
  Regression tests are in `tests/test_bootcamp_j457.py`. This is upstream-relevant (J313 has the same code path) but
  kept J457-only to preserve the J313 byte-identity gate.
