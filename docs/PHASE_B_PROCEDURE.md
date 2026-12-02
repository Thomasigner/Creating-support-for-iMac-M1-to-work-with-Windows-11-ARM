# PHASE_B_PROCEDURE: J457 launch-contract capture and assisted boot to the Mu shell (iMac21,2 / J457)

Written after the Phase A capture (2026-12-02 UTC). **Owner-run.** Nothing in this document has been executed. It was
written from read-only research of the build tree. Recovery: [RECOVERY.md](RECOVERY.md).

> ## STATUS (2026-12-02): blockers BL-1…BL-4 resolved in code, C5 added. Not yet run on hardware.
>
> | # | Resolution | Commit | Verified by |
> |---|---|---|---|
> | BL-1 | `make NVME_READ_ONLY=1` / `build-standalone.sh --debug-build --platform j457 --nvme-read-only` → `dist/j457/debug-off-ro/`. WRITE and DSM-Deallocate are refused in `process_io()` **before** any PRP copy or backend call (`hv_nvme_queue.c:438-441` vs backend write at `:456-459`), with NVMe status 0x20 "Namespace is Write Protected". Identify Namespace sets NSATTR write-protect. Backend writers also return false. Log line `HV: NVMe write REFUSED (read-only build)` | m1n1 `58170fa5`, root `f4d2c13c` | host test `hv_nvme_queue_ro_test` (zero backend writes, disk unchanged); lead re-read the call order |
> | BL-2 | `run_uefi.py --target j457` (descriptor target 0x3735344A) | root `0c655ba3` | `tests/test_assisted_launch_guards.py`, `test_j313_launch_descriptor` |
> | BL-3 | `--stop-before-start` (requires `--contract-output`): pre-guest hook exits after checkpoints 2+3, before SPRR/GXF and `hv_start`. No guest instruction runs. `hv_init`, stage-2 and the copies into guest RAM do run (volatile) | root `0c655ba3` | unit tests; dry-run output unchanged for defaults (16/16) |
> | BL-4 | With `--target j457`: live firmware base / boot-args base / firmware size must equal the layout, else exit before publishing or `hv_init` | root `0c655ba3` | unit tests |
> | C5 | With `--target j457`: refuses if any `/chosen/carveout-memory-map` region overlaps a fixed guest region (assisted-mode counterpart of the m1n1 check) | root `0c655ba3` | unit tests |
>
> Before running: rebuild the MacBook Pro bundle from root `0c655ba3` (includes `dist/j457/debug-off-ro`), and the owner
> reviews this procedure. Expected extra log lines: "J457 live layout check … OK", "J457 carve-out check … none overlaps",
> "HV: NVMe backend: READ-ONLY build".
>
> ## Original blockers (kept for the record)
>
> | # | Blocker | Blocks | Minimal change (details in §9) |
> |---|---|---|---|
> | **BL-1 (safety)** | The hypervisor's virtual NVMe bridge gives the guest **read-write access to the whole internal SSD** (namespace 1, every LBA). There is no read-only mode, flag or environment switch, and the bridge cannot be turned off without breaking `HV.init()`. Mu contains a code path that writes the disk without user action (GPT self-repair in `PartitionDxe`), and the Mu shell can write the ESP. The owner waived the backup (P1 in BOOT_TEST_PROCEDURE). | **B1** (any guest execution) | **C1:** compile-time `NVME_READ_ONLY=1` for m1n1. Guest WRITE commands are refused and logged; READ and FLUSH still work. Rebuild the J457 debug profile into a separate directory (`dist/j457/debug-off-ro/`). |
> | **BL-2 (functional, fails safe)** | `run_uefi.py` always publishes a launch descriptor with target **J313** (`tools/j313_launch_descriptor.py:10,40`). Our J457 m1n1 accepts only target J457 (`m1n1_windows/src/hv_launch_j313.h:13-19`, `hv_launch_j313.c:163`). So `run_uefi.py` stops with "m1n1 rejected the J313 launch descriptor" **before** `hv_init()` (`run_uefi.py:189-202`). | B1 and B2 | **C2:** `--target j313\|j457` in `run_uefi.py` and a `target` argument in `pack_descriptor()`. |
> | **BL-3 (functional)** | There is no "stop before guest start" option. Checkpoints 2 and 3 are captured inside `hv.start()`, right before the jump into the guest (`run_uefi.py:374-377`, `hv/__init__.py:2318-2344`). | B2 | **C3:** `--stop-before-start`. It exits from the pre-guest hook after checkpoint 3, before `hv_start`. |
> | **BL-4 (required guard)** | `run_uefi.py` never checks that the live firmware base and boot-args address match the addresses baked into Mu (`run_uefi.py:150-163`; delta doc §7.2, item H4). If the stub firmware changed, PrePi would read garbage. | B1 and B2 | **C4:** about six lines: refuse to continue unless live `guest_base == 0x8510b4000` and `bootargs_base == 0x853454000`. The check runs before anything is published to m1n1. |
>
> **Order once unblocked:** B2 first (no guest instruction executes), then B1 in a separate power cycle.

## Scope

1. **B2: contract snapshot.** Run `hv_init()` and stage-2 setup with our J457 m1n1 and capture launch-contract
   checkpoints 0–3 (PRE_HV_INIT, POST_HV_INIT, POST_MAPS, PRE_GUEST). Then **stop before the first guest
   instruction**. The capture is the input for the hand-written `m1n1_windows/src/hv_launch_golden_j457.c`.
2. **B1: assisted boot to the Mu UEFI shell.** The MacBook Pro (J293) drives the launch of our J457 hypervisor and the
   J457 Mu firmware. The guest **stops at the UEFI Shell** (or Mu's front page).
   - No Windows boot, no installer, no RAM disk.
   - No disk writes. The read-only bridge (C1) enforces this.

**Out of scope. Do not do these:**
- Standalone boot; installing any `boot.bin` on the ESP (`scripts/install-esp.sh`).
- The Windows USB stick, WinPE, partitioning.
- `--ramdisk`, `--display-mode physical|both`.

Each of those needs its own document and approval.

Labels:
- **[V]** verified from the cited source (path:line in `~/BootCampBuild/windows-on-m1`, root `20ca2a2d`,
  `m1n1_windows` `2815cb18`, `mu` `e735b6cf`, read on 2026-12-02).
- **[I]** inference, or not yet verified on this machine.
- **[C]** sources conflict.

Path shorthands: `W/` = `~/BootCampBuild/windows-on-m1/`. `M/` = `W/m1n1_windows/`. `S/` = `M/src/`.
`HV` = `M/proxyclient/m1n1/hv/__init__.py`. `AS/` = `W/mu/Silicon/Apple/AppleSiliconPkg/`.
`FDF` = `W/mu/Platform/iMac2021TwoPortPkg/iMac2021TwoPort.fdf`.

---

## 0. What Phase B changes, at a glance

| # | Step | Changes | Reversible? |
|---|---|---|---|
| E1 | Engineering: code changes C1–C4, rebuild the J457 debug profile with `NVME_READ_ONLY=1` (on the iMac, in macOS) | Build-tree files, a new `dist/j457/debug-off-ro/` | Yes (git) |
| B0.2 | Read-only check of the stub ESP (`diskutil mount readOnly`) | Nothing | — |
| B2.1, B1.1 | Startup Options → `Windows` (one-time choice) | Nothing persistent | — |
| B2.2, B1.2 | `chainload.py` our J457 m1n1 | Target **RAM**. Plus the PMU boot-error counter reset done by `m1n1.setup` (`M/proxyclient/tools/chainload.py:19`, `M/proxyclient/m1n1/setup.py:29,33`), as in Phase A | Power off |
| B2.3, B1.3 | Read-only re-capture of `boot_args`/carve-outs (Phase A script) | Nothing (proxy reads) | — |
| B2.4 | `run_uefi.py --stop-before-start` | RAM; EL2/CPU state from `hv_init()`; secondary CPUs started; m1n1 brings up the ANS (NVMe) coprocessor. That is admin commands only: create/delete queues and Identify (`S/nvme.c:294-410,583-600`). PMGR DVFS (`cpufreq_init`). **No guest instruction runs.** | Power off |
| B1.5 | `run_uefi.py` guest launch | As B2.4, plus Mu runs. Disk **reads**; writes are refused by the C1 build | Power off |
| end | Shell `reset`, or hold power | — | — |

**Never touched by this procedure:**
- disk contents: no ESP write, no partition change;
- Apple NVRAM/NOR, LocalPolicy/boot policy, SIP;
- the macOS volumes, `disk0s1` and `disk0s3`.

The ESP stays in the Phase A state (`m1n1/boot.bin` renamed so the stub waits in proxy mode). Restoring it is
BOOT_TEST_PROCEDURE A9 / [RECOVERY §2](RECOVERY.md).

---

## 1. Safety analysis (findings that drive the blockers)

### 1.1 Internal SSD exposure through the vNVMe bridge

- **[V] Always enabled in assisted mode.**
  - `HV.init()` unconditionally calls `self.map_pci()` (`HV:1820`).
  - `map_pci()` calls `p.hv_pci_init()`. It raises `RuntimeError("NVMe backend or PCI ECAM initialization failed")`
    if the backend is not up (`HV:1841-1857`). The only override is the escape hatch
    `WOM1_ALLOW_LEGACY_HV_INIT_ZERO=1`, which is forbidden in §7.
  - `hv_pci_init()` always initializes the Apple ANS backend: `hv_nvme_init_backend()` → `nvme_init()`, Identify
    namespace 1 (`S/hv_pci.c:185-208`, `S/hv_nvme.c:281-307`).
- **[V] Read-write, whole disk.**
  - Backend ops map guest I/O straight to the real namespace 1: `nvme_read/nvme_write/nvme_write_blocks(1, lba, …)`
    and `nvme_flush(1)` (`S/hv_nvme.c:81-109`, wired at `:270-279`).
  - `process_io` serves READ and WRITE for any LBA inside the namespace (`S/hv_nvme_queue.c:390-440`, write path
    `:410-415`).
  - Dataset Management (TRIM) is accepted as a no-op (`:397-398`).
  - Admin commands are limited to Identify, logs, queues, features, abort and AER. There is no Format or Sanitize
    (`S/hv_nvme_queue.c:358-386`).
  - **There is no read-only flag anywhere** (`grep -i "read.only\|readonly"` in `S/hv_nvme*.c`, `S/hv_pci*.c`: none).
- **[V] What the internal disk is to Mu.** Mu binds the generic stack to the bridge: `NvmExpressDxe`, `PartitionDxe`,
  `DiskIoDxe`, `Fat` (`FDF:193,257-259`; `AS/AppleSiliconPkg.dsc.inc:672-682`, "Native ANS2/SART stays in m1n1").
  - The native ANS driver is commented out (`FDF:192`).
  - Mu has no APFS driver, so macOS volumes are invisible. The FAT32 stub ESP is mounted.
- **Write paths reachable during a boot to the shell:**
  1. **[V] GPT self-repair.** If exactly one of the primary/backup GPT copies fails validation, `PartitionDxe` rewrites
     the other one with `DiskIo->WriteDisk` (`W/mu/MU_BASECORE/MdeModulePkg/Universal/Disk/PartitionDxe/Gpt.c:294-310`,
     `:605-680`).
     - **[I]** Apple's GPT should be valid (both copies), so this should not trigger. But it is an automatic write to
       the disk holding macOS, and it depends on the bridge reporting exactly the right namespace size.
  2. **[V] FAT.** Mounting only *reads* the dirty flag (`…/FatPkg/EnhancedFatDxe/Init.c:386`). The FAT/dirty bit is
     written only when a file is modified (`FileSpace.c:207-209`, `Flush.c:419-421`). So the ESP is written only if
     someone writes a file (shell commands, or a launched EFI application).
  3. **[V] WindowsAutoBootDxe** only reads and `LoadImage`s `\EFI\BOOT\BOOTAA64.EFI`
     (`AS/Drivers/WindowsAutoBootDxe/WindowsAutoBootDxe.c:60-142`). Anything it starts (Windows Boot Manager,
     installer) could write. See §1.3.
  4. **[V] BootLaunchApp** is not in the firmware volume. It runs only if typed (`iMac2021TwoPort.dsc:62-67`; absent
     from `FDF`). Out of scope.
  5. **[V] UEFI variables do not go to disk** (§1.2).
  6. **[I]** A bug in the untested J457 hypervisor (PRP or LBA translation, queue state) can corrupt data only on a
     guest WRITE. With C1, writes never reach the backend.
- **Recommendation (BL-1 → C1).** Refuse every guest WRITE in m1n1 (compile-time flag) and log it.
  - Disabling the bridge instead (skipping `map_pci()`) is **worse**. The ECAM window 0x690000000 then falls back to
    the `/arm-io` pass-through map (`HV:1761-1763`, comment at `HV:1845-1848`), so Mu's PCI enumerator would program
    the **real** PCIe host bridge [I].
  - C1 is a C change plus a rebuild. It cannot be done from Python.
  - With C1, the shell can still list the ESP (reads). A GPT repair fails harmlessly with an I/O error.

### 1.2 NVRAM / NOR / UEFI variables

- **[V] Mu keeps variables in RAM only.**
  - `PcdEmuVariableNvModeEnable|TRUE` (`AS/AppleSiliconPkg.dsc.inc:86-89`). `VariableRuntimeDxe` is labelled "Fake
    Variable Services" (`:611-612`, `FDF:130`).
  - There is no FVB, FTW, NOR or SPI driver in the FDF (grep `FaultTolerant|NorFlash|Spi|Fvb`: none).
  - The platform DSC says so too: "there is no non-volatile variable storage -- the firmware is reloaded into RAM on
    every run" (`W/mu/Platform/iMac2021TwoPortPkg/iMac2021TwoPort.dsc:104-114`).
- **[V] No Apple-NVRAM writer exists in the path.**
  - `grep -i nvram` in `S/`: only a comment in `hv_psci.c:1677` and the Linux-FDT description in `kboot.c:923-960`.
    `kboot` is not used by the hypervisor path.
  - The proxyclient mentions NVRAM only in `fw/dcp/ipc.py` (DCP IPC field names). Mu `Silicon/Apple`: none.
- **[I] Residual risk:** the guest's stage-2 maps every `/arm-io` range as hardware pass-through (`HV:1761-1763`), and
  that includes the SPI controller behind the NOR. Mu has no driver that touches it. A guest bug writing random MMIO is
  the only path. This is unchanged from upstream J313.

### 1.3 Auto-boot: how Mu could boot Windows by itself, and how this procedure prevents it

- **[V] WindowsAutoBootDxe is always in the J457 FV** (`FDF:263`). **No key, PCD or variable can stop it.**
  - It registers a SimpleFileSystem protocol notify (`WindowsAutoBootDxe.c:276-291`) and a ReadyToBoot hook
    (`:297-305`).
  - On the first **non-removable** filesystem that contains `\EFI\BOOT\BOOTAA64.EFI`, it `LoadImage`/`StartImage`s it
    immediately (`:144-187`; removable media skipped at `:164-167`).
- **[V] BDS boot order is USB → PXE4 → PXE6 → HDD** (`AS/Library/MsBootPolicyLib/MsBootPolicyLib.c:32-37,441-448`).
  - `FrontpageButtonsVolumeUp` (button spoof to the front page) is **not** packaged (`FDF:199` commented). No
    "settings boot" is forced, and BDS tries media before falling back.
  - Boot timeout is 3 s (`AS/AppleSiliconPkg.dsc.inc:84`).
- **Candidates for an unwanted auto-boot, and their status:**

  | Candidate | Status |
  |---|---|
  | Windows USB stick, or any USB storage, on the hub | **Must be unplugged.** BDS tries USB first [V] |
  | Embedded FV RAM disk (`AS/RAMDisk/ramtest.img`, `FDF:323-332`) | **Safe [V].** Parsed read-only on 2026-12-02: FAT12 root holds only `FALLBACK`, `.fseventsd`, `HELLO.TXT`, `ACPIVIEW.EFI`. No `EFI\` directory, no `startup.nsh` |
  | Preloaded RAM disk at 0x8e0000000 | Only if `--ramdisk` is passed (`W/run_uefi.py:296-315`). **Never pass it.** Without the `ASIRAMDK` magic the helper falls back to the FV image (`AS/Drivers/BootRamdiskHelperDxe/BootRamdiskHelperDxe.c`) |
  | Internal SSD: stub ESP (FAT32) | **[I] safe.** The Asahi "UEFI environment only" ESP holds `m1n1/`, `vendorfw/` and `asahi/`; the installer source has no `EFI/BOOT` writer (grep of `upstream/asahi-installer/src`). **Verified read-only in step B0.2** |
  | Internal SSD: macOS/APFS volumes | Invisible to Mu (no APFS driver) [V] |
  | A Windows ESP on the internal SSD | Does not exist yet. When one exists, WindowsAutoBootDxe will boot it with no escape; a later phase must add a gate |

- **Landing point.** With no bootable media, BDS falls through to the built-in shell ("Boot0003 Internal UEFI Shell",
  `iMac2021TwoPort.dsc:91-94`; Shell in FV `FDF:301`, `AS/FrontpageFdf.inc:26-28`) [V config, I on J457].
  - The shell offers "press ESC to skip startup.nsh" only if a `startup.nsh` exists; none is expected.
- **Keyboard.** Only the boot-protocol `UsbKbDxe` is packaged (`FDF:224`; no USB HID class driver in the FDF). The RGB
  keyboard (320f:505b) that failed in U-Boot may fail here too [I].
  - **No local keyboard is needed:** Mu's serial console is the hypervisor's virtual UART (`TerminalDxe`/`SerialDxe`,
    `FDF:147,162`; the vUART is mapped at `HV map_vuart`).
  - It is reachable from the MacBook Pro on the second ACM device. `W/scripts/reset-assisted.sh:40-48` already types
    `reset` into the shell this way [V].
  - The hub keyboard/mouse are still needed for **Startup Options** (iBoot), as in Phase A.

### 1.4 Display

- **[V]** The pinned m1n1 firmware table ends at macOS 15.0 and has no `mBoot-20457` entry (`S/firmware.c:35-43`).
  The physical guest-display handoff (`--display-mode physical|both` → `display_prepare_guest_surface`,
  `W/run_uefi.py:363-369`) has never run on J457. **Not used in Phase B.**
- **[V] Fallback: the virtual display.** With `--display-mode virtual` (the `run_uefi.py` default, `:30-31`):
  - Mu's GOP framebuffer is ordinary guest RAM at 0x85f000000 (2560×1600, stride 10240;
    `config/j457-guest-layout.json`).
  - m1n1 streams it over the proxy USB link (`p.hv_fb_stream_config`, `:370-373`).
  - The MacBook Pro writes `fb.raw` and `fb-info.json` (`W/virtual_display.py:79-91`).
  - `scripts/display-assisted.sh` serves them at `http://127.0.0.1:8766/` on the MacBook Pro.
- `HV.start()` shuts m1n1's own iBoot-framebuffer console down (`HV:2315`). The iMac panel may freeze or go dark;
  that is expected [I].
- B2 uses `--display-mode none` (no guest runs).
- If the 16 MiB/frame stream over the USB 2 link starves the proxy in B1, re-run with `--display-mode none` and use the
  serial shell only [I].

### 1.5 Carve-outs: assisted mode bypasses the new m1n1 checks

- **[V] The J457 board check and the carve-out overlap check run only in the standalone runtime.**
  - `hv_board_target_matches(…"J457")` and `hv_carveouts_clear()` are called only from the VALIDATE stage of
    `S/hv_autonomous_runtime.c:361-440`.
  - `grep` finds no other caller.
  - `run_uefi.py`/`HV` never call them. **Assisted mode does not run either check.**
- **[V] Assisted-mode stage-2 maps carve-out memory into the guest.**
  - `load_raw()` maps `RAM-LOW` (0x800000000 → `ba.phys_base`) and `RAM-HIGH` (`phys_base` → `mem_size_actual`) as
    pass-through (`HV:2116-2117`).
  - It unmaps only the MCC TZ carve-outs (`HV:2059-2071`, `2118`), not `/chosen/carveout-memory-map`. Item 2c of
    J457_PHASE_A_CAPTURE.md is still open.
- **[V] What still protects the coprocessor memory in assisted mode: the Mu reservation.**
  - The J457 DSC compiles `APPLE_RESERVE_ADT_CARVEOUTS` (`iMac2021TwoPort.dsc:39`).
  - PrePi reserves every `region-id-*` that falls inside `[phys_base, phys_base+mem_size)`. It skips only a region that
    covers all of RAM (`…/T810XFamilyPkg/Library/MemoryInitPeiLib/MemoryInitPeiLib.c:339-397`, skip rule `:381`).
  - It ASSERTs if the map is missing (`:353-357`).
  - System-memory bounds come from the guest `boot_args` (`AS/PrePi/AdtParser.c:35-36`), i.e. 0x850000000 to
    0x9d7a24000 (`HV:2165-2166`, `mem_size = mem_top - phys_base`).
  - **Expected log:** 13 carve-outs reserved. That count is computed from `build-output/m1-j457-capture/facts-chainloaded.json`.
    region-id-24 (0x802078000–0x9d7a24000) is skipped as the OS-RAM region.
- **[V] Host-side writes avoid every captured carve-out.** These are the FD at 0x8510b4000, SEPFW/TC/preoslog/boot args
  up to 0x853458000, the ADT at 0x851000000, the framebuffer memset at 0x85f000000, and the low-memory backing at
  0x8a0100000–0x8e0000000 (J457_PHASE_A_CAPTURE.md overlap table). The m1n1 Python heap below 0x850000000 is also clear:
  no carve-out in 0x802078000–0x860500000 except region-24.
- **These guarantees hold only while the firmware, and therefore the carve-out map, is unchanged.** Step B2.3 re-checks
  that before every run. Porting the check into `run_uefi.py` is C5 (recommended).

### 1.6 Other write paths touched by the run tools

| Path | Effect | Source |
|---|---|---|
| `chainload.py`, `reboot.py`, `probe.py`, `shell.py` → `m1n1.setup` | Writes 0 to the PMU boot-error counter (as in Phase A) | `M/proxyclient/tools/chainload.py:19`, `reboot.py:6,9`, `m1n1/setup.py:29,33` [V] |
| `run_uefi.py` | Does **not** import `m1n1.setup` → no PMU write | `W/run_uefi.py:126-131` [V] |
| `p.cpufreq_init()` | Raises cluster performance states (PMGR, volatile) | `W/run_uefi.py:136-139` [V] |
| `HV.map_essential()` | Hooks PMGR power-state registers for UART0/ATC (volatile) | `HV` `map_essential` [V] |
| Guest PSCI SYSTEM_RESET / SYSTEM_OFF (shell `reset`) | m1n1 `reboot()`, a watchdog reset; **no** NVRAM/boot-policy write. The Mac then boots its default (macOS) | `S/hv_psci.c:1604-1621,1715-1724` [V] |
| Apple SMC | Not touched. `handle_smc` in `HV` is the ARM `SMC` instruction trap (PSCI), not the Apple SMC | `HV:1044-1082` [V] |
| Mu `AppleUsbTypeCBringupDxe` | DWC3 MMIO on drd1 only (volatile); skips index 0 | `AS/Drivers/AppleUsbTypeCBringupDxe/AppleUsbTypeCBringupDxe.c:227-262` [V] |
| Boot policy / ESP / NVRAM | Nothing in `run_uefi.py`, `HV`, `chainload.py` or Mu calls `bputil`/`kmutil`/`nvram` or writes the ESP | grep [V] |

---

## 2. Which command, and does it honour `--layout`?

- **[V] Use `run_uefi.py` directly.** It takes the FD as its positional `payload` and honours `--layout`
  (`W/run_uefi.py:24,27-28,68-83`). From the layout it uses:
  - `phys_base` (pin);
  - the virtual framebuffer;
  - the RAM-disk window (only for preflight and `--ramdisk`);
  - the low-memory window;
  - `ram_end` (preflight only).

  `firmware_base`/`boot_args_base` are not checked today (BL-4).
- **[V] Do not use `scripts/run-assisted.sh` or `scripts/run-windows.sh` for J457.**
  - They do not pass `--layout` (`run-assisted.sh:162-165`).
  - They default to `dist/j313/...` (`:59-60`).
  - They enable `--low-mem` by default (fine).
  - They verify the artifact manifest against `--display/--debug` (`:126-133`). The J457 `debug-off` manifest says
    `display: physical, debug: off`, so `--display virtual --debug uart` would be rejected.
- **[V] `--low-mem` is mandatory.** Mu declares IPA 0x100000+0x3ff00000 as system memory
  (`J457GuestLayout.dsc.inc`, `MemoryInitPeiLib.c:421-437`). The hypervisor maps it only with `--low-mem`
  (`run_uefi.py:317-323`). The J313 golden was captured with it (low-memory region size 0x3ff00000,
  `S/hv_launch_golden_j313.c:63-64`).
- **Capture tool.** `run_uefi.py --contract-output FILE` writes CRC-framed records from proxy op `P_HV_LAUNCH_CAPTURE`
  (0xc1e) (`run_uefi.py:63-64,208-220`; `S/proxy.c:514-521`). It runs after the descriptor is published with
  `P_HV_LAUNCH_PUBLISH` (0xc1d).
  - Checkpoint 0: before `hv.init()`.
  - Checkpoint 1: after `hv.init()`.
  - Checkpoints 2 and 3: in the pre-guest hook (`:222,267,374-375`).
  - Decode with `tools/launch_contract.py decode FILE --output FILE.json` (`W/tools/launch_contract.py:226-243`).
  - The standalone golden needs exactly these four (`S/hv_launch_preflight.h:8`).

---

## 3. Prerequisites (all must be true before step B0)

| ID | Prerequisite | How to check | Status |
|---|---|---|---|
| PB1 | **C1–C4 implemented, reviewed and host-tested** (§9) in the build tree. The J457 debug profile rebuilt with `NVME_READ_ONLY=1` into `dist/j457/debug-off-ro/`, `SHA256SUMS` valid, manifest records read-only. | `git log` in root and `m1n1_windows`; `shasum -a 256 -c SHA256SUMS` in that directory | **Open** |
| PB2 | Stage 1 and Phase A complete; the stub ESP's `m1n1/boot.bin` is still renamed (stub waits in proxy mode). | B0.2 | Done per owner |
| PB3 | **No macOS or firmware update since Phase A.** System firmware is still `mBoot-20457.41.3`. Carve-outs come from system firmware [I]; a change invalidates the validated layout. | Software Update history; re-checked by B2.3 | Owner |
| PB4 | **No USB storage connected to the iMac** (Windows stick, BCSTAGING stick, SD card in the hub). Asahi: a hub with an empty SD slot can hard-reset the Mac. | Look | Owner |
| PB5 | MacBook Pro bundle (`~/wom1`) refreshed from the **same commits** as PB1. It needs `run_uefi.py`, `guest_layout.py`, `launch_profile.py`, `virtual_display.py`, `hang_telemetry.py`, `tools/`, `extra/`, `scripts/display-assisted.sh`, `config/`, `m1n1_windows/proxyclient/`, `dist/j457/debug-off-ro/`, Phase A `capture_j457_phase_a.py`, and the committed `build-output/m1-j457-capture/facts-chainloaded.json`. `proxyenv` as in Phase A (construct 2.10.70, pyserial 3.5). | `ls`; record `git rev-parse HEAD` values | Owner |
| PB6 | Power: iMac on mains; MacBook Pro charged and on its charger. | — | Owner |
| PB7 | Phase A results still valid: `config/j457-guest-layout.json` = `firmware_base 0x8510b4000`, `boot_args_base 0x853454000`, `ramdisk_base 0x8e0000000`. | `cat` | Done [V] |
| PB8 | Explicit owner approval of **this** document (B2 and B1 may be approved separately). | — | **Open** |

**STOP SB0:** if any of PB1–PB8 is not met, do not start.

---

## 4. Cables and ports

Same as Phase A (BOOT_TEST_PROCEDURE §3):

| Socket | Device | Why |
|---|---|---|
| **drd0** ("USB-C Back-right") | **MacBook Pro** (debug host) | m1n1 proxy and vUART. `HV.setup_adt()` deletes the proxy port's own `usb-drd%d`/`atc-phy%d`/`dart-usb%d`/`hpm%d` nodes from the guest ADT (`HV:2000-2030`) |
| **drd1** ("Back-left") | **Keyboard/mouse hub**, nothing else | The guest's xHCI is drd1 (0x502280000; Mu skips index 0, `AppleUsbTypeCBringupDxe.c:227-233`). The hub is needed for Startup Options |

- No USB storage anywhere (PB4).
- Cable: the verified data-capable USB-C cable used in Phase A.

---

## 5. Step-by-step

Every step that changes state has this block:
**What changes · Why necessary · Reversible? · Recovery · What could go wrong · User interaction.**

Work in a private output directory on the MacBook Pro, for example `~/j457-phaseb/`. Logs can contain board
identifiers: keep them private and run `scripts/privacy-scan.sh` before committing any derived file.

> **Prerequisite (added 2026-12-02 after a failure on the MacBook Pro):** the debug host needs **Python 3.10 or newer** (bundle tested on 3.12.16 and 3.15.0a2; upstream documents 3.10–3.12 for builds).
> Apple's Command Line Tools Python is 3.9.6, and `run_uefi.py` then fails in upstream `virtual_display.py:84`
> (`str | os.PathLike[str]`, PEP 604). Phase A worked on 3.9 only because it did not import that module. Install a current Python from
> python.org and create `proxyenv` with that version, e.g. `python3.15 -m venv proxyenv`.

> **Prerequisite (added 2026-12-02):** `chainload.py` assembles a stub on the debug host and needs **clang, ld.lld,
> llvm-objcopy and llvm-nm**. If Homebrew is installed, proxyclient uses Homebrew LLVM, so run `brew install llvm lld`.
> Check with `ls $(brew --prefix llvm)/bin/clang $(brew --prefix llvm)/bin/llvm-objcopy $(brew --prefix lld)/bin/ld.lld`.

### B0.1: Host-only dry run (MacBook Pro), no iMac involvement

```sh
cd ~/wom1
proxyenv/bin/python run_uefi.py --dry-run --layout config/j457-guest-layout.json --low-mem
proxyenv/bin/python run_uefi.py --help | grep -E -- '--target|--stop-before-start'   # C2/C3 present
cd dist/j457/debug-off-ro && shasum -a 256 -c SHA256SUMS && cd ../../..
grep -E '"platform"|"profile"|"nvme_read_only"|m1n1_windows_commit|mu_commit' dist/j457/debug-off-ro/MANIFEST.json
```

- The dry run exits before importing the proxyclient (`run_uefi.py:117-118`).
- Expect `virtual framebuffer : 0x85f000000..0x85ffa0000` and `preflight validation : OK`.

**STOP SB1:** stop if the flags are missing, the checksums fail, or the manifest does not say J457 + read-only.

### B0.2: Read-only check of the stub ESP (owner, in macOS on the iMac)

```sh
diskutil list                                   # the ~500 MB EFI partition on disk0 -> disk0sN (the only EFI-type one)
sudo diskutil mount readOnly disk0sN
ESP="$(diskutil info disk0sN | sed -n 's/^ *Mount Point: *//p')"; echo "$ESP"
ls -la "$ESP" "$ESP/m1n1"                       # expect boot.bin.asahi-stock, NO boot.bin
ls -la "$ESP/EFI" 2>&1                          # expect "No such file or directory"
find "$ESP" -iname 'BOOTAA64.EFI' -o -iname 'startup.nsh'   # expect no output
diskutil unmount disk0sN
```

- `readOnly` keeps macOS from writing `.fseventsd`/Spotlight data to the ESP.
- **STOP SB2:** stop if `boot.bin` is present (the stub would boot U-Boot, not proxy) or if any `BOOTAA64.EFI` or
  `startup.nsh` exists. Report it: WindowsAutoBootDxe would launch it (§1.3).

---

### Part B2: contract snapshot (no guest execution)

#### B2.1: Cabling and boot the stub into proxy mode

1. Shut the iMac down. Cable per §4.
2. iMac: hold power → Startup Options → select **`Windows`** (one time).
3. MacBook Pro:
   ```sh
   cd ~/wom1
   ls /dev/cu.usbmodem*
   proxyenv/bin/python tools/proxy_port_roles.py      # line 1 = proxy, line 2 = vUART
   export M1N1DEVICE=/dev/cu.usbmodemXXXX             # proxy path from line 1
   ```

| | |
|---|---|
| **What changes** | Nothing persistent. A one-time Startup Options choice does not change the default. |
| **Why necessary** | Stage 1 in proxy mode is the only entry point for an assisted launch. |
| **Reversible?** | Yes: power off. |
| **Recovery** | U-Boot instead of proxy → `boot.bin` not renamed (re-check B0.2). No devices → re-plug or check ports. [RECOVERY §1](RECOVERY.md) to return to macOS. |
| **What could go wrong** | Wrong socket (no enumeration); macOS host asks to allow the accessory (allow). |
| **User interaction** | Power-button hold; hub keyboard/mouse in Startup Options. |

#### B2.2: Chainload our J457 m1n1 (read-only build) into RAM

```sh
proxyenv/bin/python m1n1_windows/proxyclient/tools/chainload.py dist/j457/debug-off-ro/m1n1.macho
# wait for re-enumeration (a few seconds), then:
proxyenv/bin/python tools/proxy_port_roles.py
export M1N1DEVICE=/dev/cu.usbmodemXXXX                 # new proxy path
```

| | |
|---|---|
| **What changes** | Target RAM (our m1n1 replaces stage 1 in memory) and the PMU boot-error counter reset (§1.6). |
| **Why necessary** | The stock stage 1 has no J457 hypervisor and no `P_HV_LAUNCH_*` ops. The contract must come from our binary. |
| **Reversible?** | RAM: power off. PMU counter: nothing to restore. |
| **Recovery** | Hold power ~10 s; boot macOS. |
| **What could go wrong** | Same as Phase A A5 (black screen or hang in RAM). Wrong file: `Bad Command` later. |
| **User interaction** | None on the iMac. |

#### B2.3: Re-verify Phase A facts (read-only gate)

```sh
CAPTURE_LABEL=phaseb-recheck proxyenv/bin/python capture_j457_phase_a.py \
    ~/j457-phaseb/facts-recheck.json ~/j457-phaseb/private
proxyenv/bin/python -I - ~/j457-phaseb/facts-recheck.json build-output/m1-j457-capture/facts-chainloaded.json <<'EOF'
import json, sys
a, b = (json.load(open(p)) for p in sys.argv[1:3])
keys = [("carveout_memory_map",), ("boot_args", "phys_base"), ("boot_args", "mem_size"),
        ("boot_args", "devtree_size"), ("memory_map", "TrustCache"), ("memory_map", "SEPFW"),
        ("memory_map", "preoslog"), ("chosen", "system-firmware-version"), ("root", "target-type")]
def get(d, k):
    for x in k: d = d[x]
    return d
bad = []
for k in keys:
    va, vb = get(a, k), get(b, k)
    if k[0] == "memory_map":          # addresses move on chainload; sizes must not
        va, vb = va[1], vb[1]
    if va != vb: bad.append((k, va, vb))
print("MISMATCH:" if bad else "OK: identical to Phase A", *bad, sep="\n")
EOF
```

- No state change: proxy reads only. The script avoids `m1n1.setup`.
- **STOP SB3** on any `MISMATCH`. The layout and carve-out analysis (§1.5) no longer apply. Power off and return to
  engineering.

#### B2.4: Run the hypervisor to PRE_GUEST and stop (no guest instruction)

```sh
mkdir -p ~/j457-phaseb
PYTHONUNBUFFERED=1 proxyenv/bin/python -u run_uefi.py dist/j457/debug-off-ro/J457_EFI.fd \
    --layout config/j457-guest-layout.json --target j457 --low-mem \
    --display-mode none --debug-mode uart \
    --contract-output ~/j457-phaseb/j457-contract.bin \
    --stop-before-start >~/j457-phaseb/hv-b2.log 2>&1
echo "exit=$?"
```

In a second terminal: `tail -f ~/j457-phaseb/hv-b2.log`.

Expected `hv-b2.log` milestones, in order. **STOP SB4 means: hold the iMac power ~10 s and stop.** It applies at the
first deviation.

1. `CPU frequency preflight: clusters raised …`
2. C4 gate passes, then `LAUNCH_CONTRACT checkpoint=0 sequence=1 captured`.
   - `rejected` or a layout-mismatch exit → SB4. Nothing was initialized yet.
3. `pinned phys_base : 0x850000000` and `=> build the FD for : 0x8510b4000`.
4. `Initializing hypervisor over iodev …`.
5. `HV: NVMe backend: READ-ONLY …` banner (C1) and `HV: NVMe backend: namespace 1, … x 4096-byte blocks`; `backend=1`.
   - **SB4 if the READ-ONLY banner is missing.**
6. `Removing ADT node /arm-io/usb-drd0` and its siblings (**drd0**, not drd1).
   - **SB4 if `usb-drd1` is removed:** cables are swapped.
7. `LAUNCH_CONTRACT checkpoint=1 sequence=2 captured`.
8. `Unmapping TZ carveouts…` (record the list), `Firmware address matches the prediction.`
   - **From the stage-2 fix (2c, 2026-12-02) on:** six `Unmap carve-out hole [0x860500000..0x863013fff]` …
     `[0x86d094000..0x86f517fff]` lines, then **`J457 stage-2: 6 carve-out hole(s) removed from guest RAM`**.
     **SB4 if the count is not 6** (the carve-out map changed; capture it again before going on).
9. `Mapping low memory: 0x100000 + 0x3ff00000 -> 0x8a0100000`.
10. `Starting guest...` is printed **by `run_uefi.py` before `hv.start()`** (`run_uefi.py:379`); it does not mean the
    guest started. Then `Uploading ADT`, `Shutting down framebuffer...`, `Running pre-guest-start hook...`.
11. `LAUNCH_CONTRACT checkpoint=2 sequence=3 captured`, `checkpoint=3 sequence=4 captured`, then the C3 line
    `STOP-BEFORE-START: … guest NOT started`; `exit=0`.
12. **Must not appear:** `Enabling SPRR`, `Jumping to entrypoint`.

| | |
|---|---|
| **What changes** | Volatile only. `hv_init()` (EL2 config, secondaries started), stage-2 tables, vUART/PCI hooks, ANS coprocessor brought up by m1n1 (admin commands only), FD/SEPFW/TrustCache/boot args/ADT copied into guest RAM, m1n1 console framebuffer shut down. **No guest code runs, so no guest disk I/O is possible.** |
| **Why necessary** | `hv_launch_golden_j457.c` must be written from these four checkpoints. Until then the standalone path fails closed by design (`S/hv_launch_golden_j457.c:13-25`). |
| **Reversible?** | Yes: power off. |
| **Recovery** | Hold power ~10 s → the Mac boots macOS (default). Hang or desynchronized proxy: same. |
| **What could go wrong** | `secondary CPU startup failed`; `Apple ANS initialization failed`; descriptor rejected (C2 missing); C4 mismatch (stub changed); USB desync. All are fail-stop; none writes persistent state. |
| **User interaction** | None on the iMac. |

#### B2.5: End B2

- Do **not** reuse this boot for B1. The hypervisor is already initialized.
- Hold the iMac power button ~10 s. The `reboot.py` alternative resets the PMU counter again.
- Boot macOS (default).

#### B2.6: Decode and sanity-check (offline, MacBook Pro)

```sh
proxyenv/bin/python tools/launch_contract.py decode ~/j457-phaseb/j457-contract.bin \
    --output ~/j457-phaseb/j457-contract.json
```

Expected (**STOP SB5** on mismatch; record and report):

| Field | Expected J457 value | Source of expectation |
|---|---|---|
| records | 4, checkpoints 0–3, sequences 1–4 | `run_uefi.py:222,267,374-375` |
| identity.target | `0x3735344a` ("J457"; the decoder labels only J313 until C2's cosmetic fix) | `S/hv_launch_j313.h:14` |
| boot.ram_base / ram_size | 0x850000000 / **0x187a24000** | J457_PHASE_A_CAPTURE.md |
| boot.guest_entry | **0x8510b4000** | layout |
| boot.args[0] | **0x853454000** | layout |
| regions | RAM, heap 16 MiB @0x850000000, FW 0x8510b4000+0x1d88000, ADT 0x851000000+0x5c000, boot args 0x853454000+0x4000, FB 0x85f000000+0xfa0000, low memory 0x8a0100000+0x3ff00000, DART tables (unobserved) | `run_uefi.py:171-182` |
| irq_routes | exactly one: 857 → 857, level (no Apple-input route) | `S/hv_irq_routes.c:10-14` |
| cpus | 8 MPIDRs 0..3, 0x10100..0x10103; sysregs (HACR/MDCR/AMX/APVMKEY/APSTS/ACTLR) expected equal to J313's from checkpoint 1 on [I] | `S/hv_launch_golden_j313.c:9-33` |
| devices | ECAM 0x690000000, xHCI 0x502280000, DART 0x502f00000, vUART 0x235200000, display 0x85f000000 2560/1600/10240; `nvme_bar_base` 0 (BAR not yet programmed) | `run_uefi.py:183-184` |
| adt size | ≈ 0x59818 (built ADT; informational, not compared) | Phase A |

Hand the JSON (privacy-scanned) to engineering for `hv_launch_golden_j457.c` (delta doc §4 B4).

---

### Part B1: assisted boot to the Mu shell (guest executes)

Separate power cycle and separate owner approval. Requires C1 verified in B2 step 5.

#### B1.1: Boot the stub into proxy mode

Same as B2.1.

#### B1.2: Chainload the read-only J457 m1n1

Same as B2.2. Then record both paths:

```sh
proxyenv/bin/python tools/proxy_port_roles.py
export M1N1DEVICE=/dev/cu.usbmodemPPPP        # line 1
export M1N1VUART=/dev/cu.usbmodemVVVV         # line 2
```

#### B1.3: Re-verify Phase A facts

Same as B2.3. **STOP SB3** on any mismatch.

#### B1.4: Start the serial console and the display viewer *before* the guest (MacBook Pro)

The vUART drops bytes while the host side is not open, and Mu prints during PrePi (`W/documentation/RUN.md`,
"reader-before-guest").

- **Terminal 2:** the shell's *keyboard* (input only).
  ```sh
  cd ~/wom1
  script -q ~/j457-phaseb/guest-uart-b1.log \
      proxyenv/bin/python -m serial.tools.miniterm --eol CR "$M1N1VUART" 115200
  ```
  **Corrected after the first B1 run (2026-12-02):** this window stays silent. In this fork the firmware's console
  *output* goes to the m1n1 console, i.e. `hv-b1.log` with a `TTY> FW>` prefix (`m1n1_windows/src/hv_vuart.c`,
  `handle_vuart_passthrough`). The VUART port only carries host *input* to the firmware (`URXH`) until kdcom takes it.
  Keys typed here appear as output in `hv-b1.log` and on the virtual display. If miniterm exits with
  `device reports readiness to read but returned no data`, the CDC port went away (iMac reset, or the port re-enumerated
  when the hypervisor started): re-run `tools/proxy_port_roles.py` and reopen miniterm on line 2.
- **Terminal 3:** the virtual display.
  ```sh
  cd ~/wom1 && scripts/display-assisted.sh
  ```
  It opens `http://127.0.0.1:8766/` and serves `fb.raw` from `~/wom1`.

No target state change.

#### B1.5: Launch Mu (terminal 1)

```sh
cd ~/wom1
PYTHONUNBUFFERED=1 proxyenv/bin/python -u run_uefi.py dist/j457/debug-off-ro/J457_EFI.fd \
    --layout config/j457-guest-layout.json --target j457 --low-mem \
    --display-mode virtual --debug-mode uart \
    --contract-output ~/j457-phaseb/b1-contract.bin >~/j457-phaseb/hv-b1.log 2>&1 &
echo $! > ~/j457-phaseb/run_uefi.pid
tail -f ~/j457-phaseb/hv-b1.log
```

- Do not pipe `run_uefi.py` through `tee`. Ctrl-C would then hit both processes; `RUN.md` "foreground" note.
- Do not run any other proxy client (`probe.py`, `shell.py`, capture script) while it runs.

**Gates in `hv-b1.log`:** the same as B2.4 items 1–9, including the **READ-ONLY banner**, then:
- `Asynchronous framebuffer stream enabled: 15.62 MiB/frame`;
- `LAUNCH_CONTRACT checkpoint=2/3 captured`;
- `Enabling SPRR`, `Enabling GXF`, `Jumping to entrypoint at 0x8510b4000`.

**Expected in `hv-b1.log` as `TTY> FW> …` lines** (not in miniterm; Mu DEBUG build; `PcdDebugPrintErrorLevel 0x80000447` includes INFO,
`iMac2021TwoPort.dsc:102`):

| # | Expected line(s) | STOP SB6 (hold power ~10 s) if… |
|---|---|---|
| 1 | `UEFI Memory Base = …`, `Beginning memory hand off block setup.` | nothing after ~60 s |
| 2 | `MemoryInitPeiLib: reserving carve-out region-id-19 0x860500000-0x863014000` … **`13 carve-out(s) reserved inside system memory`** | the count is not 13, or `carveout-memory-map is missing` |
| 3 | `reserving preloaded RAMDisk window 0x8e0000000 + 0x40000000`, `low DRAM window 0x100000 + 0x3ff00000, backed by 0x8a0100000` | other addresses |
| 4 | `BootRamdiskHelperDxe: no preloaded RAMDisk at 0x8e0000000, falling back to the FV` | `preloaded RAMDisk at …` (stale magic) |
| 5 | `WindowsAutoBootDxe: ReadyToBoot hook Success`, later `WindowsAutoBootDxe: checking N filesystems` | **`WindowsAutoBootDxe: starting \EFI\BOOT\BOOTAA64.EFI`** |
| 6 | BDS attempts (USB/HDD find nothing), then the shell banner and `Shell>`; `Press ESC … startup.nsh` may appear and time out | anything that looks like Windows Boot Manager or Setup |
| 7 | `hv-b1.log`: **no** `NVMe write REFUSED` lines (expected zero writes) | any refused write. The data is safe, but record LBA/count and stop to analyse (GPT repair attempt?) |
| 8 | (stage-2 fix on) no guest data abort at an address in **0x860500000–0x86f518000** (an `Exception`/`Unhandled` dump naming such a FAR/IPA) | any such abort: the firmware touched coprocessor memory. The hole stopped it. Hold power, keep the log, and stop for analysis |
| 9 | no `Guest exception: EXCEPTION_LOWER/SERROR` (B1 run 2 hit one at `NvmExpressDriverBindingStart`, FAR 0x400000000, fixed by the NVMe BAR TLB sync) | any SError: hold power; the log's `L2C_ERR_ADR` names the physical address that faulted |

The virtual display should show the Mu console or shell (2560×1600).

| | |
|---|---|
| **What changes** | Volatile: everything in B2.4, plus Mu running at EL1. It reads the internal SSD (GPT, stub ESP) through the bridge; **writes are refused by the C1 build**. xHCI drd1 handed to the guest; hub enumerated by Mu. |
| **Why necessary** | First proof that our J457 hypervisor and J457 Mu boot on this iMac (delta doc H6), using the carve-out-safe layout. |
| **Reversible?** | Yes: reset or power off. |
| **Recovery** | Shell `reset` (B1.7), or hold power ~10 s → macOS. Black screen or dead proxy: same. Never `pkill run_uefi.py` (`RUN.md` §6). |
| **What could go wrong** | PrePi hang (layout); DXE ASSERT; USB stream starving the proxy (re-run with `--display-mode none`); keyboard not working in Mu (use serial); unexpected auto-boot (gated by B0.2, PB4; harmless to the disk under C1). |
| **User interaction** | None until the shell. Type only through the serial console (or the hub keyboard if it works). |

#### B1.6: Read-only observation in the shell (optional)

Allowed (read-only):
- `ver`, `map -r`, `map`, `devices`, `drivers`, `devtree`, `memmap`, `pci`;
- `smbiosview -t 1` (expect iMac21,2);
- `ls FSn:` / `dir FSn:`;
- `FSn:\ACPIVIEW.EFI` from the **embedded RAM-disk** filesystem, **without** `-d`.

Record:
- `memmap`: the 13 carve-outs as Reserved;
- `pci`: 00:00.0 1B36:0010 NVMe;
- which `FSn:` is the RAM disk and which is the stub ESP.

Forbidden in the shell: see §7, rule 10.

#### B1.7: End B1

1. In the serial console type `reset` and Enter.
   - PSCI SYSTEM_RESET → m1n1 `reboot()` (§1.6).
   - The iMac restarts into **macOS** (the default since Stage 1 Step 6).
   - `run_uefi.py` exits when the proxy disappears.
2. If the shell is unresponsive: hold the iMac power button ~10 s.
3. On the MacBook Pro: stop the display server if desired (`pkill -f extra/display_server.py`; host-only process).
   Close miniterm with Ctrl-].
4. Keep `hv-b1.log`, `guest-uart-b1.log`, `b1-contract.bin` private. Decode `b1-contract.bin` as in B2.6 and compare
   with B2's JSON (`tools/launch_contract.py compare`). Differences are expected only where the display mode differs.

**STOP SB7: end of Phase B.**
- Optional: restore the stock stage 2 (BOOT_TEST_PROCEDURE A9 / [RECOVERY §2](RECOVERY.md)), or leave it renamed for
  the next phase.
- Update `docs/PROJECT_LOG.md`.
- Phase C (golden validation in standalone, RAM-disk WinPE, any disk write) needs a new document and approval.

---

## 6. Success criteria

- **B2:** `j457-contract.json` with 4 records matching the table in B2.6, captured with no `Jumping to entrypoint` in
  the log.
- **B1:**
  - `hv-b1.log` (`FW>` lines) shows `13 carve-out(s) reserved`, no WindowsAutoBootDxe `starting`, and `Shell>`;
  - `hv-b1.log` shows the READ-ONLY banner and zero refused writes;
  - the virtual display shows the shell;
  - the iMac returns to macOS after `reset`.
- **Both:**
  - macOS boots normally afterwards;
  - `diskutil list` is unchanged;
  - optionally, B0.2 repeated shows the ESP unchanged (the `boot.bin.asahi-stock` SHA-256 equals the Phase A record).

## 7. Hard rules (never do these in Phase B)

1. Never run any guest (B1) with an m1n1 that lacks the C1 read-only banner. Never use `dist/j457/debug-off/` or
   `dist/j457/release/` m1n1 for B1.
2. Never use J313 artifacts (`dist/j313/…`) or the default (J313) layout. Always pass `--layout
   config/j457-guest-layout.json --target j457`.
3. Never run `scripts/run-assisted.sh`, `scripts/run-windows.sh`, `scripts/supervise-assisted.sh`,
   `scripts/install-esp.sh`, `scripts/build-standalone.sh` against the target, or `proxyclient/tools/run_guest.py` /
   `linux.py`.
4. Never pass `--ramdisk`, `--display-mode physical` or `both`, `--no-pin`, `--phys-base`, `--wdt-cpu`.
5. Never set `WOM1_ALLOW_LEGACY_LAUNCH_CONTRACT`, `WOM1_ALLOW_LEGACY_HV_INIT_ZERO` or `HANG_TELEMETRY_INLINE`. The
   first two disable fail-closed gates (`run_uefi.py:191-197`, `HV:1739-1741,1855-1859`).
6. Never connect USB storage or an SD card to the iMac during Phase B.
7. Never run a second proxy client while `run_uefi.py` owns the proxy. Never `pkill run_uefi.py` as a reset.
8. Never run `bputil`, `csrutil`, `kmutil`, `nvram`, `diskutil partition*/erase*`, or mount the ESP read-write.
9. Never continue past a STOP point. Never re-use a B2 boot for B1.
10. In the Mu shell, never run anything that writes:
    - `cp`, `mv`, `rm`/`del`, `mkdir`, `edit`, `hexedit`, `>`/`>>` redirection;
    - `bcfg`, `setvar`, `dmpstore -s/-d/-l`, `mm` (memory/MMIO **write**), `acpiview -d`;
    - `BootLaunchApp.efi`, or any `.efi` from the internal disk;
    - `exit` to BDS.
11. Never commit raw ADTs, `hv*.log` or `guest-uart*.log` without `scripts/privacy-scan.sh`.

## 8. Risks and contradictions found while writing this

1. **[C]** Delta doc §4 B2 shows `run_uefi.py --platform j457`. That flag does not exist; the correct flags are
   `--layout` plus C2's `--target`. Its B3 command `launch_contract.py <file>` also lacks the required `decode`
   subcommand and `--output` (`tools/launch_contract.py:226-235`).
2. **[C]** BOOT_TEST_PROCEDURE A5 names `dist/j457/debug/m1n1.macho`. The real directory is `dist/j457/debug-off/` (and
   `release/`).
3. **[C]** J457_PHASE_A_CAPTURE.md row 5 says the assisted J457 launch is "flag, not code". That is incomplete: the
   descriptor target (BL-2) and the layout asserts (BL-4) need code.
4. **[I]** The J313 golden says it was "captured from the clean eight-core assisted launch"
   (`S/hv_launch_golden_j313.h:8-10`). Standalone schemas drop mappings (`S/hv_launch_j313.c:71-121`). How
   assisted-only regions (heap 16 MiB at `phys_base`, DART tables unobserved) translate to the standalone golden
   follows the J313 precedent and is an engineering step after B2.
5. **[I]** USB 2 link bandwidth vs 16 MiB virtual frames (same as J313 development; unmeasured here).
6. **[I]** The bridge reports namespace 1's real block count; GPT backup validity under the bridge is unverified (moot
   under C1).
7. **[I]** The MCC TZ carve-out list (`unmap_carveouts`) on J457 has not been seen; B2.4 item 8 records it.

## 9. Open questions / required code changes before running

None of this has been implemented or built. These are proposals for engineering review. Each must keep J313
byte-identical, like the earlier increments.

### C1 (BL-1): read-only vNVMe build flag (m1n1, C)

- `M/Makefile`, next to the `PLATFORM` block (`:194-200`):
  ```make
  ifeq ($(NVME_READ_ONLY),1)
  CFLAGS += -DHV_NVME_READ_ONLY
  endif
  ```
- `S/hv_nvme.c`: `backend_write()` and `backend_write_blocks()` (`:87-103`) under `#ifdef HV_NVME_READ_ONLY`.
  - They return `false`, so the guest gets `VNVME_SC_INTERNAL` (`S/hv_nvme_queue.c:410-415`).
  - They increment a counter and `printf("HV: NVMe write REFUSED (read-only build) lba=0x%lx blocks=%u n=%lu\n", …)`
    for the first 16 refusals.
  - `hv_nvme_init_backend()` (`:281-307`) prints `HV: NVMe backend: READ-ONLY build, guest writes are refused`.
  - `nvme_flush()` stays (no data).
  - Optional: set NSATTR bit 0 (write-protected) in `identify_namespace()` (`S/hv_nvme_queue.c:240-248`, byte 99).
- `scripts/build-standalone.sh`: forward `NVME_READ_ONLY=1` into the m1n1 make, publish to a distinct profile directory
  (`dist/j457/debug-off-ro`), and record `"nvme_read_only": true` in `MANIFEST.json` (`tools/artifact_manifest.py`).
  - **Never** pack a read-only m1n1 into a `boot.bin` meant for Windows installation.
- Host test: a `hv_nvme_queue` test that a WRITE with read-only ops returns an error and never calls the backend.

### C2 (BL-2): descriptor target (Python)

- `tools/j313_launch_descriptor.py`: add `J457_TARGET = 0x3735344A` and a keyword `target=J313_TARGET` to
  `pack_descriptor()`. Use it at `:40` instead of the constant.
- `run_uefi.py`: `ap.add_argument("--target", choices=("j313", "j457"), default="j313")`. Pass the matching constant at
  `:168`. Message at `:202`: "m1n1 rejected the {target} launch descriptor".
  - Recommended: refuse `--target j457` unless the layout's `boot_args_base == 0x853454000`, so a J457 launch can never
    silently use the J313 layout.
- `tools/launch_contract.py:186`: label 0x3735344A as "J457".
- Tests: `tests/test_j313_launch_descriptor.py` J457 case.

### C3 (BL-3): `--stop-before-start` (Python, `run_uefi.py`)

```python
ap.add_argument("--stop-before-start", action="store_true",
                help="capture launch-contract checkpoints 0-3, then exit before the first guest instruction")
...
def configure_display_consumers():
    ...                                  # unchanged, ends with capture_contract(2, 3); capture_contract(3, 4)
    if args.stop_before_start:
        print("STOP-BEFORE-START: checkpoints 0-3 captured; guest NOT started")
        raise SystemExit(0)              # propagates out of hv.start() before SPRR/GXF and p.hv_start()
```

- Require `--contract-output` when this flag is set.
- The hook runs after `pt_update()`, the ADT upload and `fb_shutdown` (`HV:2303-2320`). The captured state is exactly
  PRE_GUEST, and `p.hv_start()` (`HV:2344`) is never reached.

### C4 (BL-4): live-vs-layout guard (Python, `run_uefi.py` after `:163`, before `hv_launch_publish`)

```python
if not args.no_pin and (guest_base != layout.firmware_base
                        or bootargs_base != layout.boot_args_base
                        or len(payload_bytes) > layout.firmware_max_size):
    sys.exit(f"live layout differs from {args.layout}: firmware 0x{guest_base:x} "
             f"(layout 0x{layout.firmware_base:x}), boot args 0x{bootargs_base:x} "
             f"(layout 0x{layout.boot_args_base:x}); Mu has these addresses baked in")
```

### C5 (recommended, not blocking): carve-out check in assisted mode

- Port `hv_carveouts_clear()` to `run_uefi.py`. Read `u.adt["/chosen/carveout-memory-map"]`. Refuse if any carve-out
  (other than the one covering the whole window) overlaps:
  - ADT, firmware, boot args, framebuffer;
  - the low-memory backing;
  - the RAM-disk window.
- This makes assisted mode fail closed like standalone, instead of relying on B2.3.

### Later (not for Phase B)

- Hypervisor stage-2 exclusion of the carve-out span (Phase A item 2c).
- A gate for WindowsAutoBootDxe before any Windows ESP exists on the internal SSD.
- `--layout`/`--platform` support in `run-assisted.sh`/`run-windows.sh`.
- The physical DCP path on J457.

## 10. Sources

Build tree `~/BootCampBuild/windows-on-m1` (root `20ca2a2d`, `m1n1_windows` `2815cb18`, `mu` `e735b6cf`):
- `run_uefi.py`, `guest_layout.py`, `launch_profile.py`, `virtual_display.py`
- `tools/j313_launch_descriptor.py`, `tools/launch_contract.py`, `tools/artifact_manifest.py`
- `scripts/run-assisted.sh`, `scripts/run-windows.sh`, `scripts/reset-assisted.sh`, `scripts/display-assisted.sh`
- `extra/uart-reader.py`
- `documentation/RUN.md`, `INSTALL.md`, `DEBUGGING.md`
- `config/j457-guest-layout.json`; `dist/j457/{debug-off,release}/MANIFEST.json`, `BUILD-METADATA.json`
- m1n1:
  - `src/hv_nvme.c`, `hv_nvme_queue.c`, `hv_pci.c`, `nvme.c`, `proxy.c`/`proxy.h`
  - `hv_launch_j313.{c,h}`, `hv_launch_golden_j313.{c,h}`, `hv_launch_golden_j457.c`, `hv_launch_contract.h`,
    `hv_launch_preflight.h`
  - `hv_autonomous_runtime.c`, `hv_carveout_check.h`, `hv_board_target.h`, `hv_psci.c`, `firmware.c`, `Makefile`
  - `proxyclient/m1n1/hv/__init__.py`, `proxyclient/m1n1/setup.py`, `proxyclient/tools/chainload.py`, `reboot.py`
- Mu:
  - `Platform/iMac2021TwoPortPkg/{iMac2021TwoPort.dsc, iMac2021TwoPort.fdf, J457GuestLayout.dsc.inc}`
  - `Silicon/Apple/AppleSiliconPkg/{AppleSiliconPkg.dsc.inc, FrontpageDsc.inc, FrontpageFdf.inc}`
  - `Drivers/{WindowsAutoBootDxe, BootRamdiskHelperDxe, AppleUsbTypeCBringupDxe}`, `Application/BootLaunchApp`,
    `Library/MsBootPolicyLib`, `PrePi/{PrePi.c, AdtParser.c, AArch64/ModuleEntryPoint.S}`, `RAMDisk/ramtest.img`
  - `Silicon/Apple/T810XFamilyPkg/Library/MemoryInitPeiLib/MemoryInitPeiLib.c`
  - `MU_BASECORE/MdeModulePkg/Universal/Disk/PartitionDxe/Gpt.c`
  - `Common/TIANO/FatPkg/EnhancedFatDxe/{Init.c, FileSpace.c, Flush.c}`

Project: `docs/BOOT_TEST_PROCEDURE.md`, `docs/RECOVERY.md`, `docs/BUILD_REPORT.md`,
`research/J457_PHASE_A_CAPTURE.md`, `research/J457_HYPERVISOR_DELTA.md`,
`build-output/m1-j457-capture/facts-{stage1-direct,chainloaded}.json`, `upstream/asahi-installer/src` (grep for
`EFI/BOOT`).
