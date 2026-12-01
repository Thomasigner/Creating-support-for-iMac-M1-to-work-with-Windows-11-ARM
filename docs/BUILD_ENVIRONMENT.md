# BUILD_ENVIRONMENT

Status: **macOS-side toolchain installed and verified (2026-11-30, owner approved "Yes, install them").**
Windows driver toolchain (VS + WDK) not set up. Nothing has been built yet.

## Host

| Item | Value |
|---|---|
| Machine | The target iMac itself (iMac21,2, M1, 8 GB RAM) |
| OS | macOS 27.2.1 (26B131), arm64 |
| Free internal space | ~26 GB (tight: Docker image + Mu tree + toolchains ≈ 8–12 GB) |
| Large-file staging | USB `BCSTAGING` (exFAT, 48 GB). Not suitable for build trees (exFAT lacks permissions/symlinks) |

## What each component needs

| Component | Build host | Toolchain (pinned by upstream) | Source |
|---|---|---|---|
| m1n1 stage 0/1 + hypervisor (paulsmir `m1n1_windows` @ `9cd80ac6`) | **macOS native** | Homebrew clang **exactly 22.1.8** (`VALIDATED_DARWIN_CLANG` in `scripts/build-standalone.sh` @ tag `j313-8core-native-input-v1`), Rust via `rustup` target `aarch64-unknown-none-softfloat`, Python 3.10–3.12 | [V] script read |
| Project Mu firmware (paulsmir Mu @ `8b4dc4b4`, MU_BASECORE `dcb182ec`) | **Linux arm64 container** (`Dockerfile.build`, Ubuntu 24.04 arm64) | `stuart` (Mu build), CLANGPDB, Python in container | [V] script read; pinned Mu lacks BaseTools for MacOs-ARM-64 [D] |
| Boot image packing (`tools/pack_boot.py`, manifests) | macOS | Python 3.10–3.12 venv | [V] |
| Windows drivers (AppleAns StorPort, future J457 drivers) | **Windows only** | Visual Studio 2022 + WDK 10.0.26100 + Windows SDK, ARM64 target | [V]. Cannot be built on macOS |

## Inventory: present vs needed

| Tool | Present | Needed | Plan |
|---|---|---|---|
| Xcode / CLT | Xcode at /Applications/Xcode.app | yes | — |
| git 2.54, gh 2.55 | yes | yes | — |
| Homebrew 7.0.4 | yes | yes | — |
| Apple clang 21 | yes | no (wrong compiler identity) | — |
| **Homebrew `llvm@22` (22.1.8)** | no (default `llvm` formula is now 23.1.6) | **yes** | `brew install llvm@22`. Upstream script calls `brew --prefix llvm` (unversioned), so we add a documented patch to use `llvm@22` |
| **rustup** | no | yes | `brew install rustup` → `rustup target add aarch64-unknown-none-softfloat` |
| **Python 3.12** | no (system has 3.15.0a2, which is outside 3.10–3.12) | yes | `brew install python@3.12` |
| **Container runtime + docker CLI** | no | yes, for Mu | `brew install colima docker`. **Colima runs a small Linux VM as a build tool only.** It is *never* part of the Windows deployment |
| wimlib-imagex 1.14.4 | yes | yes (split install.wim → .swm) | — |
| dtc, iasl, nasm, cmake, ninja | no | only inside the Mu container | not on host |
| QEMU, UTM, Parallels | no | **no** | not used. Simulation is not evidence |
| Windows + WDK | no | yes, later (drivers) | Options: a separate Windows ARM64 PC, or a Windows ARM64 **development** VM (explicitly a build tool, never deployment). Decide when driver work starts |

## Upstream pins (provenance)

| Repo | Commit | Local clone |
|---|---|---|
| paulsmir/windows-on-m1 | tag `j313-8core-native-input-v1` → `7f8492ed` | upstream/windows-on-m1 |
| paulsmir/m1n1_windows | `9cd80ac6` | upstream/pm-m1n1_windows |
| paulsmir/apple_silicon_platforms_mu | `8b4dc4b4` | upstream/pm-asp_mu |
| microsoft/mu_basecore (via Mu submodule) | `dcb182ec` | not yet fetched |

## Installed (2026-11-30)

| Tool | Version verified | How |
|---|---|---|
| Homebrew `llvm@22` | **Homebrew clang version 22.1.8**, exact match to upstream `VALIDATED_DARWIN_CLANG` | `brew install llvm@22` (keg-only, not on default PATH) |
| rustup / rustc | rustc 1.100.1 (2026-11-25), stable; targets `aarch64-apple-darwin`, `aarch64-unknown-none-softfloat` | `brew install rustup`; `rustup default stable`; `rustup target add aarch64-unknown-none-softfloat`. m1n1 @ `9cd80ac6` has no rust-toolchain pin, so stable is used |
| Homebrew `lld@22` | Homebrew LLD 22.1.8 | `brew install lld@22`. Added during M0: Homebrew splits lld out of llvm, and the m1n1 Makefile otherwise falls back to unversioned `lld` |
| dtc | Homebrew dtc (device-tree compiler) | `brew install dtc`. Listed as a prerequisite in upstream BUILD.md |
| Python | 3.12.16 | `brew install python@3.12` |
| colima | 0.10.3: Virtualization.framework (vz), aarch64, virtiofs, **4 CPU / 4 GB RAM / 20 GB disk** | `brew install colima`; `colima start --cpu 4 --memory 4 --disk 20 --vm-type vz --mount-type virtiofs` |
| docker CLI | 29.10.1; engine in colima = Ubuntu 24.04.4 aarch64 | `brew install docker`; test container `ubuntu:24.04` → `aarch64`, Ubuntu 24.04.5 |

**Deviation from the proposal:** the colima disk is 20 GB, not the proposed 30 GB. Host free space was ~28 GB and the disk image
grows as it fills.

**Issue found and worked around:** `~/.docker/config.json` contains `"credsStore": "desktop"` left over from an
earlier Docker Desktop install, so `docker pull` failed with `docker-credential-desktop: executable file not found`.
The owner's global Docker config was **not modified**. Project builds use their own `DOCKER_CONFIG` (`.docker-config/`,
git-ignored) and `DOCKER_HOST` pointing at the colima socket.

Not installed on the host, by design: `llvm` 23 (wrong version), dtc/iasl/nasm/cmake/ninja (they live inside the Mu container),
QEMU/UTM.

## Using the environment

```bash
source scripts/env.sh
```

Prints the four tool identities and warns if clang is not exactly 22.1.8. It changes only the current shell (PATH, `DOCKER_CONFIG`,
`DOCKER_HOST`) and never edits `~/.zshrc` or `~/.docker`. colima must be running (`colima start`). Stop it with `colima stop`
when not building, to give the 4 GB back to macOS.

Memory note: 8 GB host RAM. A 4 GB colima VM is the practical maximum while macOS stays usable.

## Removal (fully reversible)

```bash
colima delete
```

```bash
brew uninstall llvm@22 lld@22 dtc rustup python@3.12 colima docker
```
