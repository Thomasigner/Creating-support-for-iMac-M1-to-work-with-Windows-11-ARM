# Creating-support-for-iMac-M1-to-work-with-Windows-11-ARM

**Project Boot Camp — Apple Silicon iMac.** An engineering effort to boot Windows 11 ARM64 natively on a
**24-inch iMac (2021, M1, `iMac21,2`, board J457)** alongside macOS. No Parallels, UTM, VMware or QEMU as the
deployment method.

> **Status (2026-11-30): NOT READY — BOOT OR DRIVER INFRASTRUCTURE INCOMPLETE** ([docs/PREINSTALLATION_READINESS.md](docs/PREINSTALLATION_READINESS.md)).
> J457 firmware + hypervisor **build**; they fail closed until launch values are captured on the iMac
> ([docs/BOOT_TEST_PROCEDURE.md](docs/BOOT_TEST_PROCEDURE.md), [docs/RECOVERY.md](docs/RECOVERY.md)). Nothing here is installable yet. No J457 (iMac) support exists in any public
> project as of 2026-11-30. See [docs/FEASIBILITY_REPORT.md](docs/FEASIBILITY_REPORT.md), [docs/EXISTING_PROJECT_AUDIT.md](docs/EXISTING_PROJECT_AUDIT.md) and [docs/COMPONENT_REUSE_PLAN.md](docs/COMPONENT_REUSE_PLAN.md).
> NOTICE: this project is mainly done with the usage of AI assistance

## Foundations (upstream work this project builds on)

| Project | Role | Our audit |
|---|---|---|
| [paulsmir/windows-on-m1](https://github.com/paulsmir/windows-on-m1) | m1n1 hypervisor + vGICv3 + Project Mu + Windows drivers (MacBook Air J313) | [research/AUDIT_windows-on-m1.md](research/AUDIT_windows-on-m1.md) |
| [NT-for-ASi](https://github.com/NT-for-ASi) | Project Mu platforms, m1n1_windows, NT driver experiments (J274/J313/J293) | [research/AUDIT_NT-for-ASi.md](research/AUDIT_NT-for-ASi.md) |
| [ZonatedCord/WatariBoot](https://github.com/ZonatedCord/WatariBoot) | EL2 / UEFI / GIC-compatibility approach | [research/AUDIT_WatariBoot.md](research/AUDIT_WatariBoot.md) |
| [Asahi Linux](https://github.com/AsahiLinux) | m1n1, device trees, hardware documentation | [research/HARDWARE_MAP_J457.md](research/HARDWARE_MAP_J457.md) |

All upstream code keeps its own licence and attribution. This repository holds **our documentation, patches and
iMac-specific code only**. Upstream clones are not committed (`upstream/` is git-ignored); exact commit pins are
recorded in the audits.

## Layout

```
docs/       Deliverables: MACHINE_PROFILE, PROJECT_LOG, audits, feasibility, build and readiness reports
research/   Per-project source audits and hardware research (verified vs inferred claims are marked)
patches/    Our patch series against pinned upstream commits
src/        New iMac-specific code (Mu platform package, drivers) once development starts
staging/    Mirror of the planned USB staging layout (large binaries are git-ignored)
```

## Safety rules (summary)

- USB stick layout and staged media: [docs/USB_PREPARATION_REPORT.md](docs/USB_PREPARATION_REPORT.md); Windows image: [docs/WINDOWS_IMAGE_REPORT.md](docs/WINDOWS_IMAGE_REPORT.md); build tools: [docs/BUILD_ENVIRONMENT.md](docs/BUILD_ENVIRONMENT.md); builds: [docs/BUILD_REPORT.md](docs/BUILD_REPORT.md); drivers: [docs/DRIVER_COMPATIBILITY.md](docs/DRIVER_COMPATIBILITY.md).
- macOS must keep working. No changes to the internal SSD, LocalPolicy, SIP, FileVault, recoveryOS or NVRAM are made
  by this project's tooling. Partitioning is a later, owner-run step.
- Nothing is called "working" without evidence from **this** iMac. QEMU or other-Mac results are labelled as such.

## Key facts so far

- **Apple Silicon cannot boot a third-party OS directly from USB.** An internal APFS stub (m1n1 stage 1, installed
  from 1TR with Permissive Security) is mandatory. A USB stick can carry the Windows installer payload only.
  ([research/BOOT_CHAIN_AND_USB.md](research/BOOT_CHAIN_AND_USB.md))
- Windows runs on the real M1 cores under a **thin m1n1-based hypervisor** that emulates a GICv3 over Apple's AIC.
  Windows itself is not modified.
