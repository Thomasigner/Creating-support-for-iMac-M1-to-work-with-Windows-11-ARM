# BUILD_ENVIRONMENT

Status: **Assessed, nothing installed yet** (2026-11-30). Installation awaits owner go-ahead.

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

## Install command set (pending approval)

```bash
brew install llvm@22 rustup python@3.12 colima docker
```

```bash
"$(brew --prefix rustup)/bin/rustup" default stable && "$(brew --prefix rustup)/bin/rustup" target add aarch64-unknown-none-softfloat
```

```bash
colima start --cpu 4 --memory 4 --disk 30
```

Memory note: 8 GB host RAM. A 4 GB colima VM is the practical maximum while macOS stays usable.
