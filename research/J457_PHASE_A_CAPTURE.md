# J457 Phase A capture: results (2026-12-02 UTC)

Read-only capture over the m1n1 proxy from the MacBook Pro M1 (J293) debug host, following
[docs/BOOT_TEST_PROCEDURE.md](../docs/BOOT_TEST_PROCEDURE.md) Phase A. Raw facts (no serials/UUIDs):
[build-output/m1-j457-capture/](../build-output/m1-j457-capture/). Raw ADT dumps stay private on the debug host.

- **Capture #1 `stage1-direct`:** Asahi stub m1n1 stage 1 in proxy mode (ESP `boot.bin` renamed).
- **Capture #2 `chainloaded`:** our J457 m1n1 (`dist/j457/debug-off`, m1n1 `6a55d379`) chainloaded into RAM.
  **Our J457 m1n1 runs on this iMac** and answers the proxy.

## Sanity checks (procedure A7): all pass

| Field | Expected | Captured |
|---|---|---|
| target-type / sub-type | J457 | `J457` / `J457AP`, model `iMac21,2` ✓ |
| CPUs | 8 | 8 ✓ |
| dram-base / size | 8 GiB | 0x800000000 / 0x200000000 ✓ |
| system-firmware-version | mBoot-20457.41.3 | ✓ |
| stub firmware-version | iBoot-8422.141.2 (13.5) | **not decoded** (256-byte NUL-padded field; capture script's decoder skipped it). Open item: read it from the private ADT on the debug host |
| usb-drd0 | 0x382280000 / IRQ 777 | 0x382280000 / 0x309 ✓ |
| usb-drd1 | 0x502280000 / IRQ 857 | 0x502280000 / 0x359 ✓ (dart-usb1 0x502f00000, IRQ 0x35d) |
| uart0 | 0x235200000 / IRQ 605 | 0x235200000 / 0x25d ✓ (matches the J457 DSDT fix) |
| CPU, board-id, chip-id | — | board-id 0x2a, chip-id 0x8103 |

Capture #1 vs #2: `boot_args`, carve-outs and video are identical. Sizes are equal (TrustCache 0x58000, SEPFW 0x5d8000,
preoslog 0x40000, DeviceTree 0x5c000). Only SEPFW/preoslog/BootArgs addresses move, because our m1n1 relocates them on
chainload. The raw ADT hash differs (expected: the memory-map entries change).

## Platform values

| Value | J457 | J313 golden (for comparison) |
|---|---|---|
| `ba.phys_base` / `mem_size` | 0x802078000 / 0x1d59ac000 | — |
| platform RAM end (`phys_base + mem_size`) | **0x9d7a24000** | 0x9df708000 (derived) |
| guest `ram_end` = min(0xa00000000, platform end) | **0x9d7a24000** | — |
| guest `ram_size` = ram_end − 0x850000000 | **0x187a24000** (6.12 GiB) | 0x18f708000 |
| ADT size (built / raw) | 0x59818 / 0x5c000 | 0x5941c |
| TrustCache size | 0x58000 | 0x58000 |
| SEPFW size | **0x5d8000** | ≈0x56c000 (derived) |
| `top_of_kernel_data` (iBoot) | 0x805a94000 | — |
| framebuffer (iBoot) | 4480×2520, stride 17920, depth 0x1001e (30-bit), base 0x9daa24000 = carve-out 14 | — |

## Guest layout computed with `hv_assisted_layout.c` (guest base 0x850000000, FD 0x1d88000)

| Field | J457 | Same as J313? |
|---|---|---|
| `adt_base` | 0x851000000 | yes |
| `trust_cache_base` | 0x85105c000 | yes |
| **`firmware_base`** (FDF `BaseAddress`, golden `guest_entry`) | **0x8510b4000** | **yes** |
| `sepfw_base` | 0x852e3c000 | — |
| `preoslog_base` | 0x853414000 | — |
| **`boot_args_base`** (`PcdBootArgsPointer`, golden `args[0]`) | **0x853454000** | **no** (J313 0x8533e8000) |
| `top_of_kernel_data` | 0x853458000 | — |

Consequence: the J457 Mu FDF base can stay; `PcdBootArgsPointer` and the J457 layout's `boot_args_base` must change
to 0x853454000; golden `ram_size` = 0x187a24000.

## Blocking finding: coprocessor carve-outs inside the guest RAM window

13 carve-outs from `/chosen/carveout-memory-map` lie inside the guest window [0x850000000, 0x9d7a24000):

| region-id | range | size |
|---|---|---|
| 19 | 0x860500000–0x863014000 | 43.08 MiB |
| 23 | 0x864000000–0x864004000 | 16 KiB |
| 158 | 0x864004000–0x864204000 | 2.00 MiB |
| 167 | 0x864204000–0x86bc04000 | 122.00 MiB |
| 163 | 0x86bc08000–0x86bc48000 | 256 KiB |
| 165 | 0x86bc4c000–0x86c08c000 | 4.25 MiB |
| 159 | 0x86c090000–0x86d090000 | 16.00 MiB |
| 181 | 0x86d094000–0x86d0a4000 | 64 KiB |
| 190 | 0x86d0a4000–0x86d0b4000 | 64 KiB |
| 182 | 0x86d0b4000–0x86d0fc000 | 288 KiB |
| 176 | 0x86d0fc000–0x86d4fc000 | 4.00 MiB |
| 180 | 0x86d4fc000–0x86f4fc000 | 32.00 MiB |
| 179 | 0x86f4fc000–0x86f518000 | 112 KiB |

Span 0x860500000–0x86f518000 (240.1 MiB). Against the provisional layout:

| Guest region | Range | Overlap |
|---|---|---|
| ADT … boot args | 0x851000000–0x853458000 | none |
| virtual framebuffer | 0x85f000000–0x85ffa0000 | none |
| **RAM disk** | 0x860000000–0x8a0000000 | **all 13 carve-outs** |
| low-memory backing | 0x8a0100000–0x8e0000000 | none |

- Display (DCP) carve-outs known to m1n1 (`kboot.c` `disp_reserved_regions_t8103`: 49, 50, 57, 94, 95) are **outside**
  the window. The 13 above are other coprocessors' memory [V: not in m1n1's DCP tables; identity unknown].
- **Assisted (MacBook Pro-driven) launches bypass the m1n1 carve-out check** (it lives in the standalone runtime only); there, only Mu's reservation applies (docs/PHASE_B_PROCEDURE.md).
- The pinned hypervisor and Mu do **not** exclude carve-outs from guest RAM (grep: carve-out handling only in m1n1
  `display.c`, `memory.c`, `kboot.c`, which are not the hv stage-2 or Mu memory map) [V].
- Risk if launched unchanged: the RAM-disk load and later Windows allocations would overwrite memory that live
  coprocessors (possibly storage/ANS, SMC/AOP, others) own. Outcomes could range from coprocessor crashes to corruption
  of data those coprocessors handle, **including internal-SSD I/O** [I]. **No guest may launch on J457 until this is fixed.**
- Hypothesis [I]: placement comes from the *system* firmware (mBoot-20457, macOS 27), not the 13.5 stub. The design
  phase saw carve-outs in the same area from macOS 27's ADT. If so, the upstream J313 layout may be affected on
  current firmware too.

## Implementation status (2026-12-02)

| # | Change | Status | Where |
|---|---|---|---|
| 1 | RAM disk moved to 0x8e0000000–0x920000000 | **Done** | `config/j457-guest-layout.json`, generated Mu `J457GuestLayout.dsc.inc` and m1n1 `hv_autonomous_layout_j457.generated.h` (root `20ca2a2d`) |
| 2a | Mu reserves every ADT carve-out inside system memory | **Done (J457 only)**: compiled into J457 `PrePi/Sec.efi`, absent from J313 | `MemoryInitPeiLib.c` `APPLE_RESERVE_ADT_CARVEOUTS`, enabled by `iMac2021TwoPort.dsc` (Mu `e735b6cf`) |
| 2b | m1n1 refuses launch if any carve-out overlaps a fixed guest region (ADT, firmware, boot args, FB, RAM disk, low-mem) | **Done (J457 only)** | `hv_carveout_check.h` + VALIDATE stage (m1n1 `2815cb18`); host test with the captured carve-outs |
| 2c | Hypervisor stage-2 does not map the carve-out span into the guest | **Done (J457 only), hardware check pending**: the 13 in-window carve-outs merge into 6 stage-2 holes, unmapped in both launch paths (assisted: `run_uefi.py` deletes the RAM tracers over each hole before `pt_update()`; standalone: `map_stage2()` calls `hv_unmap()` per hole, fail-closed). Host tests run the proxyclient's real `pt_update()`. Carve-outs above the RAM end (14 iBoot framebuffer, 50 DCP) stay mapped as before (outside the guest's memory map) | m1n1 `hv_carveout_check.h` `hv_carveout_holes()`, `hv_autonomous_runtime.c`; `run_uefi.py`, `tools/assisted_launch_guards.py` |
| 3 | `boot_args_base` 0x853454000, `firmware_base` 0x8510b4000 | **Done** | J457 layout + `PcdBootArgsPointer` |
| 4 | J313 unaffected | **Verified**: J313 release with pinned m1n1 tag byte-identical to M0 | BUILD_REPORT |
| 5 | Assisted (MacBook Pro-driven) launch uses J457 layout | **Not done. Needs code, not just a flag** (corrected 2026-12-02): `--layout config/j457-guest-layout.json` exists, but `run_uefi.py` always sends a J313 launch descriptor (`tools/j313_launch_descriptor.py:10,40`), which J457 m1n1 rejects, and it has no live-address guard. See docs/PHASE_B_PROCEDURE.md BL-2/BL-4 | Phase B procedure |
| 6 | J457 golden contract (Phase B snapshot) | **Not done**. Standalone launch still fails closed by design | Phase B |

## Original list of required changes (design, written before implementation)

1. **Move the RAM disk** out of the carve-out span, e.g. to 0x8e0000000–0x920000000 (inside the guest window,
   carve-out-free, above the low-memory backing). Update `config/j457-guest-layout.json` and the generated Mu include.
2. **Exclude the carve-out span from the guest:** Mu must report 0x860500000–0x86f518000 as reserved (not usable) in
   the UEFI memory map, and the hypervisor's stage-2 must not map it as guest RAM. Generic fix: derive exclusions
   from `/chosen/carveout-memory-map` at runtime, rather than a fixed J457 list.
3. Set `boot_args_base` 0x853454000 (`PcdBootArgsPointer`), keep `firmware_base` 0x8510b4000; golden RAM values as above.
4. Re-check the J313 build is unaffected (byte-identical gate).
5. Then Phase B (contract snapshot) under a new, separately approved procedure.

## Open items

- Stub firmware version (13.5) not yet confirmed from the capture (decoder gap).
- Identity of carve-out regions 19, 23, 158, 159, 163, 165, 167, 176, 179, 180, 181, 182, 190.
- Whether the same carve-outs exist on J313 with current firmware (would show the issue is upstream-wide).
