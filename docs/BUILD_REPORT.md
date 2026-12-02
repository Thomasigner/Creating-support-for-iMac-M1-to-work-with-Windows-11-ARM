# BUILD_REPORT

## Summary

| Milestone | Target | Result | Date |
|---|---|---|---|
| **M0: upstream baseline** | paulsmir/windows-on-m1 tag `j313-8core-native-input-v1`, **MacBook Air M1 (J313)**, release profile (`--display physical --debug off`) | **Built successfully on this iMac**, 44/44 host tests pass, artifacts verified | 2026-11-30 |
| **M1 / increment 1: J457 Mu platform package** | iMac21,2 Project Mu firmware only (`iMac2021TwoPortPkg` + `iMacFamilyPkg`) | **Compiles**; DSDT verified by disassembly; J313 artifacts byte-identical to M0 | 2026-11-30 |
| **M1 / increment 2: build-tooling platform switch** | `build-standalone.sh --platform j313\|j457` | **Full J457 release pipeline builds** (`dist/j457/release`, manifest validated); J313 byte-identical to M0; 37/37 tooling tests | 2026-11-30 |
| **M1 / increment 3: hypervisor J457 target** | m1n1 `make PLATFORM=j457` | **J457 m1n1 builds** with its own launch target, ADT board check and fail-closed golden; 47/47 host tests; J313 code byte-identical (proved with pinned version tag) | 2026-11-30 |
| **M1 / SMBIOS identity** | J457 firmware publishes iMac21,2 + All-in-One chassis | **Builds**; identity strings present in the J457 SMBIOS module; J313 byte-identical (tag-pinned) | 2026-11-30 |
| **M1 / Phase A capture on the iMac** | stub stage 1 + **our J457 m1n1 chainloaded on hardware** | **Done**: all sanity checks pass; layout values computed; **blocking carve-out overlap found** ([research/J457_PHASE_A_CAPTURE.md](../research/J457_PHASE_A_CAPTURE.md)) | 2026-12-02 |
| **M1 / carve-out-safe J457 layout** | J457 Mu + m1n1 | **Done**: RAM disk 0x8e0000000, boot args 0x853454000, Mu reserves ADT carve-outs, m1n1 refuses overlapping launch; 48/48 host tests, 40/40 Python tests; J313 byte-identical (tag-pinned) | 2026-12-02 |
| **M1 / Phase B safety changes (C1–C5)** | read-only vNVMe, `--target j457`, `--stop-before-start`, layout + carve-out guards | **Done in code**: 53/53 host tests, 138/138 Python tests, J313 dry-run 12/12, J313 tag-pinned byte-identical to M0, J457 RO + normal debug builds validated | 2026-12-02 |
| M1 / next: run Phase B (B2 contract capture, then B1 assisted boot to UEFI shell) | iMac21,2 + MacBook Pro | Not started: owner-run (docs/PHASE_B_PROCEDURE.md) | — |

### SMBIOS identity (Mu `1b5714f0`, root `ac78165f`, patches mu/0004 + windows-on-m1/0004)

Upstream `SmbiosInfoDxe.c` ignored every platform's `PcdSmbiosSystem*` (hard-coded "Not Specified", chassis 0x0A Laptop).
New opt-in module `SmbiosInfoDxePlatform.inf` (same source, `-DAPPLE_SMBIOS_PLATFORM_IDENTITY -DAPPLE_SMBIOS_CHASSIS_TYPE=0x0D`),
used only by `iMac2021TwoPortPkg`. Serial number deliberately left "Not Specified".

| Gate | Result |
|---|---|
| J313 release with `M1N1_VERSION_TAG=9cd80ac6` | **all 5 artifacts byte-identical to M0** (the shared `.c` change is invisible to J313) |
| J457 release | exit 0; 5/5 SHA256SUMS; "validated j457 release artifacts" |
| `SmBiosTableDxePlatform.efi` strings | `iMac21,2`, `iMac (24-inch, M1, 2021)`, `iMac (iMac21,2)`: each present once |
| J313 normal release (true tag) | exit 0; "validated j313 release artifacts" (restores honest provenance in `dist/j313`) |
| Process | An earlier J313 rebuild ran while this source was being edited and was **correctly refused** by the manifest gate ("tracked source is dirty"). Rule adopted: no edits in the build tree while a build runs |

> **The M0 artifacts are for J313 (MacBook Air), not this iMac.** They prove the toolchain and pins work. They must not be
> installed on the iMac (their own launch preflight checks the J313 identity, RAM size and ADT digest, and would refuse anyway).
> Nothing has been tested on hardware.

## M0: what was built

| Item | Value |
|---|---|
| Build host | iMac21,2, macOS 27.2.1, see [BUILD_ENVIRONMENT.md](BUILD_ENVIRONMENT.md) |
| Build tree | `~/BootCampBuild/windows-on-m1` (space-free path; EDK2 does not tolerate spaces). Not in git |
| Root | `7f8492ed` (tag `j313-8core-native-input-v1`) + our build-script patch → local commit `1599c225` on branch `bootcamp/m0-toolchain` |
| m1n1_windows | `9cd80ac652ac404e92ae279deeaec8c629d7d184`, clean |
| mu | `8b4dc4b4e3ff8606d0af36163acf9de79b7b4737`, clean |
| MU_BASECORE | `dcb182ecc8a20aaf191cfe97fabd31e21e02af01` (branch `dep/MU_BASECORE-j313`). Reachable, unlike `main`'s `636ae5d` |
| Other Mu deps | Common/MU `eb5dd3b0`, Common/TIANO `049fa710`, Common/MU_OEM_SAMPLE `1931672c`, Common/MU_DFCI `9e06f210`, Silicon/ARM/TIANO `bd785032`, mu_feature_debugger `cf5dadba` (full list: `git submodule status --recursive`) |
| Command | `source scripts/env.sh && scripts/build-standalone.sh --release` |
| Pipeline | Project Mu in container `windows-on-m1-build:local` (Ubuntu 24.04 arm64, colima) with clang/CLANGPDB → m1n1 stage0, stage1 and final natively with Homebrew clang 22.1.8 + lld 22.1.8 + Rust 1.100.1 → host tests → layout check → pack |
| Duration | 4 min 0 s (second run; first run 6 min 32 s up to the failure) |

### Artifacts (`dist/j313/release/`)

| File | Size | Type (`file`) | SHA-256 |
|---|---|---|---|
| `boot.bin` | 2 702 908 | packed bootstrap (stage0 + stage1 + compressed Mu FD) | `4d798e57…a2bd4fdf7` (full value in SHA256SUMS) |
| `J313_EFI.fd` | 30 965 760 | ARM64 boot image (Linux-boot-protocol header) | see SHA256SUMS |
| `m1n1-stage0.bin` / `m1n1-stage1.bin` | 1 441 792 each | raw AArch64 | see SHA256SUMS |
| `m1n1.macho` | 917 504 | Mach-O 64-bit **arm64e** | see SHA256SUMS |

Manifests are committed in [build-output/m0-j313-upstream-baseline/](../build-output/m0-j313-upstream-baseline/)
(`MANIFEST.json`, `SHA256SUMS`, `BUILD-METADATA.json`, sanitized logs of both attempts). Binaries are not committed (36 MB, J313-only).

### Verification performed

| Check | Result |
|---|---|
| `shasum -a 256 -c SHA256SUMS` | 5/5 OK |
| `tools/artifact_manifest.py verify … --profile release` (upstream) | "validated j313 release artifacts" |
| Upstream pack validation | "Validated outer flags=0x1, nested flags=0x1, firmware=30965760 bytes"; firmware CRC32 `8f9f9512` |
| Host unit tests (`tests/run_host_tests.sh`) | **44 ok, 0 failed** (vGIC, PSCI, timer delivery, NVMe queue, xHCI hand-off, launch contract/golden J313, …) |
| Manifest provenance | compiler `Homebrew clang version 22.1.8`; m1n1/mu `dirty: false`; `source_dirty: false` |
| Mu "Error 1 (ignored)" lines | 96 of 96 are `cp …/DEBUG/*.pdb` (no PDBs in RELEASE). Harmless, verified individually by pattern |

## Patches and workarounds (every deviation from upstream)

| # | Kind | What | Why | Location |
|---|---|---|---|---|
| 1 | **Patch** (build script only) | `build-standalone.sh`: compiler-identity check reads `brew --prefix "${M1N1_LLVM_FORMULA:-llvm}"` instead of `brew --prefix llvm` | Homebrew's unversioned `llvm` is now 23.1.6; the validated 22.1.8 ships as `llvm@22`. Default behaviour is unchanged | [patches/windows-on-m1/0001-…patch](../patches/windows-on-m1/) |
| 2 | Environment | `TOOLCHAIN`, `LLDDIR` exported (m1n1 Makefile already honours them via `?=`) | Select llvm@22 / lld@22 without editing the Makefile | scripts/env.sh |
| 3 | Environment | `CC=scripts/host-cc` for host unit tests only | Apple clang 21 (Xcode for macOS 27) enables `-Wunterminated-string-initialization` under `-Wextra`. Upstream's intentional 8-byte magic `"ASIWINGU"` in `uint8_t[8]` (`src/hv_autonomous_manifest.c:18`) then fails the `-Werror` **host test** build. Firmware objects use the Makefile's own `CC :=` (clang 22.1.8) and were unaffected | scripts/host-cc |
| 4 | Environment | Project-local `DOCKER_CONFIG` + `DOCKER_HOST` | Stale Docker Desktop `credsStore` in the owner's config. Global config left untouched | scripts/env.sh |
| 5 | Environment | Build in `~/BootCampBuild` | Project folder path contains spaces | — |

No firmware or hypervisor **source** was modified for M0.

## Build failures encountered (and resolution)

1. **Attempt 1: host test compile error** (log: `build-release-attempt1-FAILED.log.gz`)
   `src/hv_autonomous_manifest.c:18:40: error: initializer-string for character array is too long … [-Werror,-Wunterminated-string-initialization]`
   Cause: host `cc` = Apple clang 21. Fix: workaround #3. First version of the wrapper put the flag first and was overridden by
   the caller's later `-Wextra` (last flag wins). Moved to the end and verified with a direct compile before rerunning.
2. **Disk pressure after attempt 2:** free space fell 21 → 8.4 GB, mostly colima's data disk (9.5 GB: container image + layer
   cache). `docker builder prune`, `docker image prune`, `fstrim` → data disk 2.1 GB, free space back to 16 GB. The image
   `windows-on-m1-build:local` (2.05 GB) is kept for fast rebuilds.

## M1 / increment 1: J457 Mu platform package

Design: [research/J457_MU_PACKAGE_DESIGN.md](../research/J457_MU_PACKAGE_DESIGN.md) §5 step 1.

| Item | Value |
|---|---|
| Branch | `bootcamp/j457` in `mu/` (base `8b4dc4b4`) |
| Commits | `799b1f71` rename-only clone of `MacBookAirMid2020Pkg` → `iMac2021TwoPortPkg`; `02f73772` J457 values + new `iMacFamilyPkg` |
| Patch series | [patches/apple_silicon_platforms_mu/0001–0002](../patches/apple_silicon_platforms_mu/) |
| Scope | **Purely additive:** 14 new files, 0 existing files modified (`git diff --name-status 8b4dc4b4 bootcamp/j457`) |
| Build | `stuart_setup/update/build -c Platform/iMac2021TwoPortPkg/PlatformBuild.py TOOL_CHAIN_TAG=CLANGPDB TARGET=RELEASE BLD_*_AIC_BUILD=FALSE` in `windows-on-m1-build:local`. Exit 0 |
| Output | `Build/iMac2021TwoPort-AARCH64/RELEASE_CLANGPDB/FV/J457IMAC2021TWOPORT_EFI.fd`, 30 965 760 B, ARM64 boot image, SHA-256 `6cbb6bda6a7dc8f7990eb7ab4020d325110fe2822f9f56eb8aaa345fcb68beaf` |

**J457 changes (vs J313 package):**
- DSDT OEM table ID `J31x` → `J457`
- AINP/`APPL0001` (SPI keyboard/trackpad) removed: J457 has no SPI input
- COM0 interrupt 1097 → **605** (T8103 uart0; 1097 is a T600x value. A real upstream bug for M1)
- desktop FADT (`PM_PROFILE_DESKTOP`), SMBIOS PCDs `iMac21,2` / family `iMac`, framebuffer PCD 32 bpp
- new platform/package/token GUIDs

**Verification:**

| Check | Result |
|---|---|
| `iasl -d` of the built J457 `DSDT.aml` | `DefinitionBlock(…"Apple", "J457", 0x8103)`; COM0 `Interrupt 0x25D` (605); XHC1 `Interrupt 0x359` (857 = usb-drd1, unchanged); **no `APPL0001`/`AINP`** |
| Build log | 96/96 "Error 1 (ignored)" are `.pdb` copies (as in M0); `cargo make --version` "no such command" is a DEBUG-level optional probe, also present in M0 |
| J313 regression gate | Full `build-standalone.sh --release` re-run → `SHA256SUMS` **byte-identical to M0** for all 5 artifacts. This also shows the upstream build is bit-for-bit reproducible here |

**Known limitations of this increment (by design):**
- `J457GuestLayout.dsc.inc` is a **provisional verbatim copy of the J313 layout** (marked in the file). `firmware_base`
  (FDF `BaseAddress 0x8510B4000`) and `PcdBootArgsPointer 0x8533e8000` depend on the boot stub and must be captured from a
  real m1n1 boot on J457. **This FD is therefore not bootable on the iMac yet.**
- SMBIOS PCDs have no effect until `SmbiosInfoDxe` is patched to read them (planned).
- Not packed into a `boot.bin`: the build script has no platform switch yet (increment 2).
- The J457 FD is not committed (31 MB). It stays in the build tree.

## M1 / increment 2: build-tooling platform switch

| Item | Value |
|---|---|
| Root branch | `bootcamp/j457` (base `1599c225` = tag + patch 0001) → `d4f2e407` |
| Patches | [patches/windows-on-m1/0002](../patches/windows-on-m1/) (tooling + Mu gitlink bump); [patches/apple_silicon_platforms_mu/0003](../patches/apple_silicon_platforms_mu/) (correction, below) |
| Command | `scripts/build-standalone.sh --release --platform j457` (default `j313` unchanged) |

**Changes:**

| File | Change |
|---|---|
| `scripts/build-standalone.sh` | `--platform j313\|j457` selects Mu package, FD name, layout JSON, `dist/<platform>`, firmware artifact name (`J457_EFI.fd`) and the ACPI Apple-input check. Forwarded into the Mu container |
| `tools/generate_guest_layout.py` | Per-platform outputs. m1n1's shared header stays rendered from the J313 layout while m1n1 is J313-targeted |
| `tools/artifact_manifest.py` | `--platform`; `J457_GUEST_CONTRACT` (currently equal to J313's, provisional) |
| `tools/verify_apple_input_acpi_aml.py` | `--expect-absent` mode (J457 has no SPI keyboard/trackpad) |
| `config/j457-guest-layout.json` | Provisional verbatim copy of the J313 layout |
| `tests/test_bootcamp_j457.py` | 7 new tests: j457 dry-run paths, default still j313, unknown platform rejected, generator both platforms, absence check |
| `mu` gitlink | → `bootcamp/j457` (`b9aeb15e`). Required because the script runs `git submodule update`, which would otherwise reset Mu to `8b4dc4b4` and drop the iMac package |

**Correction to increment 1** (Mu `b9aeb15e`, patch 0003): increment 1 prepended a "PROVISIONAL" comment to
`J457GuestLayout.dsc.inc`. That file is generated and `generate_guest_layout.py --check` compares it byte for byte, so the
comment would have failed the check. Removed; provisional status now lives in the generator's platform table and here.

**Verification:**

| Gate | Result |
|---|---|
| J313 dry-run, original vs patched script, 6 profiles × native/container | **12/12 byte-identical** |
| Upstream + new tests (`unittest`) | **37/37 OK** (30 upstream + 7 new) |
| Real J313 `--release` build | `SHA256SUMS` **byte-identical to M0** |
| Real J457 `--release --platform j457` build | exit 0; `SHA256SUMS` 5/5 OK; `artifact_manifest.py verify` → "validated j457 release artifacts"; in-pipeline "validated absence of Apple input ACPI node"; 44/44 host tests; pack "Validated outer flags=0x1 … firmware=30965760 bytes" |
| J457 provenance | platform `j457`, clang 22.1.8, root `d4f2e407`, mu `b9aeb15e`, m1n1 `9cd80ac6`, all clean |
| `J457_EFI.fd` | identical to the increment-1 FD (`6cbb6bda…`): the comment removal changed no value |

**Process mistake caught during the gate:** the first dry-run comparison loop ran in zsh, which does not word-split an
unquoted `$v`. Two baseline profiles therefore captured usage text instead of a pipeline. Redone in bash against the
original script for 6 profiles (no usage output); result 12/12 identical.

**Not bootable, by design:** `m1n1-stage0.bin`, `m1n1-stage1.bin` and `m1n1.macho` in `dist/j457` are **byte-identical to
J313's**. m1n1 is still J313-targeted (identity, golden launch contract), and the layout is a provisional J313 copy.
Manifests: [build-output/m1-inc2-j457-provisional/](../build-output/m1-inc2-j457-provisional/).

## M1 / increment 3: hypervisor J457 target

| Item | Value |
|---|---|
| m1n1 branch | `bootcamp/j457` `6a55d379` (base `9cd80ac6`) → [patches/m1n1_windows/0001](../patches/m1n1_windows/) |
| Root | `643ef8ff` (passes `PLATFORM=j457` to all three m1n1 builds; m1n1 gitlink bump) → [patches/windows-on-m1/0003](../patches/windows-on-m1/) |
| Design | [research/J457_HYPERVISOR_DELTA.md](../research/J457_HYPERVISOR_DELTA.md) §6 H2+H3 |

**Changes (m1n1):**
- `make PLATFORM=j457` → `-DHV_PLATFORM_J457` + links `hv_launch_golden_j457.o`. Unset/`j313` unchanged. Other values
  rejected (`unsupported PLATFORM=bogus`).
- `HV_LAUNCH_TARGET` (defaults to `HV_J313_TARGET`) replaces the J313 literal in the launch-state and descriptor checks.
  `HV_J457_TARGET = 0x3735344a` ("J457").
- **J457 golden contract is UNCAPTURED and fails closed:** `hv_launch_golden_j457_init` zeroes its output and returns false,
  so standalone launch stops at `PREFLIGHT FAIL checkpoint=PRE_HV_INIT reason=golden`. No guessed numbers.
- **New board check (J457 builds only):** VALIDATE stage reads ADT root `target-type` and refuses unless it is exactly
  `J457` (`reason=board expected=J457`). Upstream never compared the board with the hardware.
- New host tests: `hv_board_target_test`, `hv_launch_golden_j457_test`, `hv_launch_target_j457_test`.

**Verification:**

| Gate | Result |
|---|---|
| m1n1 host tests | **47/47** (44 upstream + 3 new) |
| Python tooling tests | all OK (incl. j457 make-line `PLATFORM=j457` assertions) |
| J313 dry-run vs **original upstream** script (6 profiles × native/container) | 12/12 identical |
| `make PLATFORM=j457 RELEASE=1` | exit 0; warnings identical to the J313 M0 build (none from touched files) |
| Full `--release --platform j457` | exit 0; 5/5 SHA256SUMS; "validated j457 release artifacts"; m1n1 binaries now **differ** from J313; board-check string present in J457 stage1, absent in J313 |
| **J313 byte-identity** | Normal build: m1n1 binaries differed from M0. **Root-caused:** m1n1 embeds `git describe` via `version.sh` → `build_tag.h`. Controlled experiment (stage1 at `9cd80ac6` vs `bootcamp/j457`): **16 differing bytes = the 8-char tag, twice**. Rebuild with `M1N1_VERSION_TAG=9cd80ac6`: **all 5 J313 artifacts byte-identical to M0, including boot.bin**. Increment 3 changed no J313 code |

**Lesson recorded:** the increment-1/2 "byte-identical" results held only because the m1n1 commit had not moved. Any gate
that compares builds across m1n1 commits must pin `M1N1_VERSION_TAG`; production builds keep the true tag.

**Still not bootable on J457, by design:** golden contract uncaptured; guest layout provisional (J313 values).

## What M0 does and does not prove

- **Proves:** the pinned upstream stack is reproducible from public sources on this Mac with the documented toolchain. Our
  patches/environment don't alter firmware code. We have a verified baseline to diff J457 changes against.
- **Does not prove:** anything about running on J457 (or on J313: we have not booted it anywhere).

## Follow-up 2c: stage-2 carve-out holes (2026-12-02)

| Gate | Result |
|---|---|
| m1n1 host tests (`tests/run_host_tests.sh`) | all ok, incl. extended `hv_carveout_check_test` |
| Python guards (`test_assisted_launch_guards`, `test_bootcamp_j457`) | 44/44 ok; real proxyclient `pt_update()` unmaps exactly the 6 holes |
| Full Python suite | 333 run; 5 pre-existing failures (4 need `pyserial`; `test_apple_input_acpi` fails identically before the change) |
| J313 release, `M1N1_VERSION_TAG=9cd80ac6` | **all 5 artifacts byte-identical to M0** |
| J313 normal release | exit 0 (honest provenance restored in `dist/j313`) |
| J457 `--debug-build --platform j457 --nvme-read-only` | exit 0; `m1n1.macho`/`boot.bin` contain the hole message and the READ-ONLY message |
| Hardware | **pending** (B1 re-run) |


## NVMe BAR TLB sync (B1 run 2 fix, 2026-12-02)

| Gate | Result |
|---|---|
| m1n1 host tests | all ok |
| `tests/test_bootcamp_j457.py` | 19/19 ok (3 new `NvmeBarTlbSyncTests`) |
| J313 release, `M1N1_VERSION_TAG=9cd80ac6` | **all 5 artifacts byte-identical to M0** |
| J313 normal release | exit 0 |
| J457 `debug-off-ro` | exit 0; `tlbi vmalls12e1is` (0xd50c83df) appears 2× in `m1n1.macho` (map + unmap), 0× in J313 |
| Hardware | **pending** (B1 run 3) |
