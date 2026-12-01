# BUILD_REPORT

## Summary

| Milestone | Target | Result | Date |
|---|---|---|---|
| **M0: upstream baseline** | paulsmir/windows-on-m1 tag `j313-8core-native-input-v1`, **MacBook Air M1 (J313)**, release profile (`--display physical --debug off`) | **Built successfully on this iMac**, 44/44 host tests pass, artifacts verified | 2026-11-30 |
| **M1 / increment 1: J457 Mu platform package** | iMac21,2 Project Mu firmware only (`iMac2021TwoPortPkg` + `iMacFamilyPkg`) | **Compiles**; DSDT verified by disassembly; J313 artifacts byte-identical to M0 | 2026-11-30 |
| M1 / increments 2–3: build-tooling platform switch, hypervisor J457 target | iMac21,2 | Not started | — |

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

## What M0 does and does not prove

- **Proves:** the pinned upstream stack is reproducible from public sources on this Mac with the documented toolchain. Our
  patches/environment don't alter firmware code. We have a verified baseline to diff J457 changes against.
- **Does not prove:** anything about running on J457 (or on J313: we have not booted it anywhere).
