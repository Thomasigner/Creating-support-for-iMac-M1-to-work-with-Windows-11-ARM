# J457 hypervisor / m1n1 / packer delta (J313 → J457)

This document lists every J313-specific spot in the build tree and the smallest change needed to move it to J457.
Companion to `J457_MU_PACKAGE_DESIGN.md`. Design only: nothing was built, run on hardware or modified.

Scope: `~/BootCampBuild/windows-on-m1` (root `1599c225c`, the j313-8core-native-input-v1 tag plus one build-script patch).
Its m1n1 is `m1n1_windows/` @ `9cd80ac6`.

Legend: **[V]** verified (file:line, or a read-only command on this iMac). **[I]** inference.
Shorthands: `W/` = repo root. `M/` = `W/m1n1_windows/`. `S/` = `M/src/`.
Searches used (case-insensitive): `J313`, `j313`, `0x3331334a`, `MacBookAir`, `J31x`, `golden`, `adt_digest`, `ram_size`, `2560`, `1600`, `10240`.
Searched trees: `M/`, `W/config`, `W/tools`, `W/scripts`, `W/tests`, and the root `*.py` files.

---

## 0. Headline findings

1. **No code checks the board identity against hardware.**
   - `HV_J313_TARGET` (0x3331334a = "J313" little-endian) is only compared with itself. In standalone mode the target
     is copied from the compiled-in golden (`S/hv_autonomous_runtime.c:51`). In assisted mode it is a Python constant
     (`W/tools/j313_launch_descriptor.py:10`). `S/hv_launch_j313.c:149,163` then checks it against the same constant [V].
   - So a J313 image is not rejected on a J457 *because it is a J457*. It fails later on value mismatches, or does not
     fail at all.
   - **Delta:** add a J457 target and a real check of the ADT `target-type` [V: live ADT `target-type` = "J457"].
2. **The ADT digest and ADT size are never compared.**
   - The comparison schemas (`S/hv_launch_j313.c:14-64`, `:71-102`, `:107-121`) contain no ADT field [V].
   - The standalone path also never computes a digest: the state is zeroed in `S/hv_autonomous_runtime.c:49` and only
     `adt_size` is set (`:57`) [V].
   - The J313 digest in `S/hv_launch_golden_j313.c:13-18` is documentation only. For J457, capture it for the record;
     it is not a gate.
3. **Three exact checks that will fail on J457 with J313 values:**
   - `BOOT_RAM_SIZE` (golden 0x18f708000)
   - `BOOT_GUEST_ENTRY` = `firmware_base` 0x8510b4000
   - `BOOT_ARG[0]` = `boot_args_base` 0x8533e8000

   They come from rules at `S/hv_launch_j313.c:72-76` and data at `S/hv_launch_golden_j313.c:42-47`. A separate
   layout-equality check sits in `S/hv_autonomous_runtime.c:221-227`. All three depend on values from the **stub**
   (iBoot2 13.5) that can only be captured on J457 under m1n1 (section 4).
4. **USB, xHCI, DART, UART and IRQ values are SoC-level and identical on J457.**
   Live ADT values: usb-drd1 0x502280000 with IRQ 857, dart-usb1 0x502f00000 and 0x502f80000, uart0 0x235200000 with
   IRQ 605. All match the `J313_*` constants [V]. Only the **cables** must swap (section 3).
5. **Prior-audit items that are not in this pin:**
   - The DCP `J313AP` gate (`dcp.c:601`, `display.c:366`): `grep -rn J313AP S/` returns nothing. The only board
     checks in `display.c` are for J473, J474s, J475c, J180d and J475d (`S/display.c:253-258, 710`) [V].
   - The ESP LBA and ESP GUID PCDs.
   - `config/j313-{agx,ans}*.json`: `W/config/` holds only `j313-apple-input.json` and `j313-guest-layout.json` [V].

   These exist only on the unbuildable `main`.

---

## 1. Inventory of J313-specific spots

Column "Kind": **ID** = identity, **LAY** = guest layout, **GLD** = golden/contract, **USB**, **INP** = Apple SPI input, **DSP** = display, **PKG** = packaging/naming.

### 1.1 `m1n1_windows/` (C)

| file:line | What it is / checks | Kind | Minimal J457 change |
|---|---|---|---|
| `S/hv_launch_j313.h:9-10` | `HV_J313_TARGET 0x3331334aU`, `HV_J313_SCHEMA_REVISION 1` | ID | Add `HV_J457_TARGET 0x3735344aU` ("J457" LE). Better: `HV_LAUNCH_TARGET` comes from the generated layout header (new JSON key `"target"`) |
| `S/hv_launch_j313.h:12-18` | HACR, MDCR, MDSCR, AMX and ACTLR required masks | GLD | None. These are m1n1/SoC register bits [I] |
| `S/hv_launch_j313.c:14-64` | Assisted schema: EXACT target, RAM base and size, guest entry, arg0; SET MPIDR, IRQ route, mapping; MASKED sysregs; RELATIVE heap, framebuffer and DART regions | GLD | None (the schema is board-neutral) |
| `S/hv_launch_j313.c:71-102` / `:107-121` | Standalone schemas. Same rules, minus mappings | GLD | None |
| `S/hv_launch_j313.c:149`, `:163` | `set_base_state` / `publish_descriptor` reject any target ≠ `HV_J313_TARGET` | ID | Compare against `HV_LAUNCH_TARGET` (the compiled-in board). Optional rename `hv_launch_j313_*` → `hv_launch_*`; that is not needed for J457 |
| `S/hv_launch_golden_j313.c:6` | `GOLDEN_J313_TARGET` | ID/GLD | New `hv_launch_golden_j457.c` with `0x3735344a` |
| `S/hv_launch_golden_j313.c:9-11` | MPIDRs 0..3 and 0x10100..0x10103 | GLD | **Same on J457** [V: live ADT cpu `reg` and `cluster-id`] |
| `S/hv_launch_golden_j313.c:13-18` | J313 ADT sha256 | GLD (informational) | J457 capture (section 4), or leave zero. Not compared |
| `S/hv_launch_golden_j313.c:20-33` | Per-CPU sysreg golden values: HACR 0x317000000014000, MDCR 0xf00, AMX, APVMKEY, APSTS, ACTLR | GLD | Same expected [I]. Confirm with the J457 contract capture |
| `S/hv_launch_golden_j313.c:43-47` | `ram_base 0x850000000`, **`ram_size 0x18f708000`**, **`guest_entry 0x8510b4000`**, **`args[0] 0x8533e8000`** | GLD | **Capture-only** (section 4). `ram_size` = min(0xa00000000, `ba.phys_base` + `ba.mem_size`) − 0x850000000 |
| `S/hv_launch_golden_j313.c:48` | `adt_size 0x5941c` | GLD (informational) | Capture-only. Not compared |
| `S/hv_launch_golden_j313.c:51-67` | Regions: RAM, heap 16 MiB, FW 0x1d88000, ADT 0x5c000, boot args, **FB 0x85f000000 / 0xfa0000**, low memory, DART | GLD/LAY | RAM: capture. ADT: capture. FW 0x1d88000 is unchanged if the FDF region layout is copied: the J313 FD file is exactly 0x1D88000 (= 0x8000 + 0x1D80000, `AIR/MacBookAirMid2020.fdf:63,77`; `ls -l W/dist/j313/release/J313_EFI.fd` = 30965760) [V]. FB comes from the layout. **Generate these from the layout header instead of literals.** FB size is compared exactly (`S/hv_launch_contract.c:120-124`) [V] |
| `S/hv_launch_golden_j313.c:73-83` | IRQ routes: {857→857 level}, plus Apple input when declared | GLD | J457: {857→857} only. `spi3/ipd` is absent [V], so `apple_input_declared` is false (`S/hv_autonomous_runtime.c:376-377`) |
| `S/hv_launch_golden_j313.c:84-93` | devices: ECAM 0x690000000, xHCI 0x502280000, DART 0x502f00000, vUART 0x235200000, display 0x85f000000 2560/1600/10240 | GLD | MMIO unchanged [V live ADT]. Display comes from the layout |
| `S/hv_launch_golden_j313.h:11-13` | prototype | ID | Add a J457 prototype, or a generic `hv_launch_golden_init()` chosen at build time |
| `S/hv_autonomous_runtime.c:12-13, 37, 47, 86, 104-105, 112-113, 378, 388` | Standalone uses the J313 golden, J313 schemas, J313 state type | ID/GLD | Point to the selected platform's golden and schema (build-time `#if`) |
| `S/hv_autonomous_runtime.c:45, 206, 306, 344` | `&J313_AUTONOMOUS_LAYOUT` (generated symbol) | LAY | Rename the symbol in the generator to `AUTONOMOUS_LAYOUT`, or emit `J457_AUTONOMOUS_LAYOUT` per platform |
| `S/hv_autonomous_runtime.c:215-228` | **Exact** layout check: `firmware_base`, `adt_base`, `boot_args_base` == layout; `top_of_kernel_data` ≤ ramdisk | LAY | Values from J457 capture (section 4) |
| `S/hv_autonomous_runtime.c:264-282` | Guest boot_args: `phys_base`, `mem_size`, `video.*` = virtual framebuffer at 32 bpp | LAY/DSP | None (layout-driven) |
| `S/hv_autonomous_runtime.c:347-363` (VALIDATE stage) | layout version, RAM end resolution | ID | **Add**: read the ADT root `target-type`. Refuse if it is not the compiled `HV_LAUNCH_TARGET` string ("J457"). Also refuse if the manifest target ≠ compiled target (section 1.4) |
| `S/hv_autonomous_runtime.c:372-377` | comment "Some J313 ADTs…"; `/arm-io/spi3/ipd` probe | INP | None (J457 has no spi3, so the route is skipped) |
| `S/hv_autonomous_runtime.c:449` | `hv_vgic_rearm_j313_xhci_trace()` | USB | None (SoC value) |
| `S/hv_autonomous_runtime.c:454-469` | clears and presents the virtual framebuffer (physical via DCP, virtual via USB stream) | DSP | None |
| `S/hv_autonomous_layout.generated.h` | generated `J313_AUTONOMOUS_LAYOUT` | LAY | Regenerate from `config/j457-guest-layout.json` when building for J457 |
| `S/hv_vgic.c:47-51` | `J313_XHCI1_BASE 0x502280000`, low-DMA and DART-IOVA limits, `J313_DART_USB1_{0,1}_BASE 0x502f00000/0x502f80000` | USB | **Same values on J457** [V live ADT `usb-drd1` reg[0], `dart-usb1` reg]. Rename to `T8103_*` (cosmetic) |
| `S/hv_vgic.c:92-133, 134-213, 215-225, 227-255, 257-280, 660-670, 2466` | xHCI DMA/DART handoff, trace hook and route-enable handoff for drd1. DARTs come from the ADT path `/arm-io/dart-usb1` (:115-116) | USB | None |
| `S/hv_vgic.h:614, 682` | prototypes `hv_trace_j313_xhci_tick`, `hv_vgic_rearm_j313_xhci_trace` | USB | None (names only) |
| `S/hv_exc.c:2255` | calls `hv_trace_j313_xhci_tick()` | USB | None |
| `S/hv_irq_routes.c:10-14` | static route `{857 → 857, level}` (drd1) | USB | None [V live ADT drd1 IRQ 857] |
| `S/hv_diag.h:19-20`, `S/hv_diag.c:94,106` | `HV_DIAG_J313_XHCI_HW_IRQ/VINTID 857` | USB | None |
| `S/hv_launch_transport.h:8` | frame magic `"J313CONTRACT"` | ID/PKG | Keep (wire format). The decoder already prints the target separately |
| `S/proxy.c:14, 514-521` | `P_HV_LAUNCH_PUBLISH` / `CAPTURE` require `sizeof(struct hv_launch_j313_descriptor)` | ID | None (struct is board-neutral) |
| `S/hv_apple_input.c:227, 259` | J313 SPI clock and GPIO comments; feature gated on `spi3/ipd` | INP | None. Inert on J457 [V: no spi3] |
| `S/hv_autonomous_profile.c:50-55` | comment "J313 guest xHCI shares … power sequence". `power_platform = true` → `usb_init()` (`S/hv_autonomous_boot_runtime.c:113-114`) | USB | None |
| `S/usb_dwc3_bulk_state.h:16` | comment | — | None |
| `S/display.c:252-258, 701-760` | board → display config. J457 takes the default `display_config_m1`. `display_init` uses disp0 (live ADT has `disp0@30000000`, `dcp@31C00000`) [V]. Branch "SFW ≥ 15 and stub < 15 → power-cycle and modeset" (:752-756) | DSP | None. Must be validated on hardware [I] |
| `M/Makefile:146, 181` | links `hv_launch_golden_j313.o`, `hv_launch_j313.o` | PKG | Add `hv_launch_golden_j457.o`, or select the object with `PLATFORM=` |
| `M/proxyclient/m1n1/hv/__init__.py:2006-2030` | **Assisted `setup_adt` deletes the proxy port's own** `usb-drd%d`, `atc-phy%d`, `dart-usb%d`, `hpm%d` and related nodes from the guest ADT | USB | None in code. The **debug host must be on drd0** (section 3) |
| `M/proxyclient/m1n1/proxy.py:1149` | comment | — | None |

### 1.2 `config/`

| file:line | Content | Change |
|---|---|---|
| `W/config/j313-guest-layout.json:1-25` | full guest layout (`phys_base` … `cpu_count`) | New `j457-guest-layout.json`. Add `"target": "J457"`. Capture-dependent: `firmware_base`, `boot_args_base`, `adt_max_size`. Framebuffer: option A, then B (Mu doc section 3.2). The rest is unchanged (Mu doc section 4.2) |
| `W/config/j313-apple-input.json` | SPI3/GPIO/AIC 330/vINTID 865 contract | Not used for J457. The build must not require it |

### 1.3 `tools/`, root Python, `scripts/`, Docker

| file:line | What / check | Change |
|---|---|---|
| `W/guest_layout.py:1, 10` | default path `config/j313-guest-layout.json` | Take `--layout`/platform. Keep J313 as default |
| `W/guest_layout.py:46-47` | requires `cpu_count == 8` ("J313 guest") | Wording only (J457 also has 8) [V `hw.ncpu` = 8] |
| `W/guest_layout.py:192` (`render_c`) | emits `J313_AUTONOMOUS_LAYOUT` | Emit a platform-neutral name, plus the `target` fourcc |
| `W/tools/generate_guest_layout.py:15-20` | hard-wired CONFIG, header, Mu include and FDF paths | Add `--platform j313\|j457`. Map j457 to `mu/Platform/iMac2021TwoPortPkg/{J457GuestLayout.dsc.inc, iMac2021TwoPort.fdf}` |
| `W/tools/j313_launch_descriptor.py:10-12, 31` | `J313_TARGET 0x3331334A`; `J313_MPIDRS`; requires 8 MPIDRs | Take `target` from the layout JSON (J457 = 0x3735344A). MPIDRs are unchanged |
| `W/tools/launch_contract.py:15, 186` | decodes `J313CONTRACT`; prints "J313" if the target matches | Also print "J457" |
| `W/run_uefi.py:28` | help text "canonical J313 guest-layout JSON" | Default the layout per `--platform` |
| `W/run_uefi.py:130, 165-188, 202` | builds and publishes the descriptor. Target is J313. `adt_digest = sha256(u.adt.build())`; `adt_size = len(u.adt.build())` | Target from the layout |
| `W/run_uefi.py:152, 160-163` | `guest_base` and `bootargs_base` computed from **live** TC, SEPFW and preoslog sizes | **Add asserts** `guest_base == layout.firmware_base` and `bootargs_base == layout.boot_args_base`. Today a mismatch silently hangs PrePi, because Mu has those addresses baked in |
| `W/run_uefi.py:271` | tracer label "J313-XHCI-C-HOOK" at 0x502280000 | None (same address) |
| `W/tools/artifact_manifest.py:12-28, 94-101, 129, 158, 174` | `J313_GUEST_CONTRACT` pins framebuffer 2560/1600/10240 (and more). `"platform": "j313"`. File name `J313_EFI.fd` | Per-platform contract dict; `platform` field `j457`; `J457_EFI.fd` |
| `W/tools/generate_apple_input_contract.py:15-19` | writes the J313 m1n1 header, the **AIR** ASL include and the Windows header | Do not run for J457. The m1n1 generated header must still exist for compilation; keep the J313 one [I] |
| `W/tools/verify_apple_input_acpi_aml.py` (called at `W/scripts/build-standalone.sh:268-269`) | **requires** APPL0001 in the DSDT | J457: skip it and assert that APPL0001 is **absent** |
| `W/tools/apple_input_*inventory.py`, `apple_input_contract.py` | J313 input | Unused on J457 |
| `W/tools/platform_stability.py:2`, `W/standalone_image.py:1`, `W/Dockerfile.build:1,34` | docstrings, comments | Cosmetic |
| `W/tools/pack_boot.py:42-51` | `--layout` (checks only `layout_version`); manifest flags | Pass the J457 layout. **Add** the target fourcc to the manifest's `reserved` u32 (`S/hv_autonomous_manifest.h:35`). Zero keeps meaning J313 |
| `W/scripts/build-standalone.sh:194-216` (dry-run text), `252, 260-261, 268-269, 273, 313, 315, 320, 329, 338-346` | PlatformBuild path, FD name `J313MACBOOKAIRMID2020_EFI.fd`, layout JSON, `dist/j313`, `J313_EFI.fd`, AppleInput AML gate | Add `--platform`; switch every listed path. m1n1 must be **rebuilt per platform**, because the layout is compiled in via the generated header |
| `W/scripts/run-assisted.sh:59-60`, `supervise-assisted.sh:2,51-60,131`, `build-development.sh:53-55`, `run-windows.sh:98` | `dist/j313/...` defaults | Platform variable |
| `W/probe.py` | read-only identity probe (template for section 4) | Extend into a read-only capture tool (section 4) |

### 1.4 Packer / image-identity delta (new, small)

At present nothing prevents a J313 `boot.bin` from launching on J457. The only thing that would stop it is the golden
RAM-size mismatch, and that is accidental.

Proposed change:
1. Store the target fourcc in the manifest's reserved field.
   - Packer: `standalone_image.py` `_MANIFEST` `<8sHHIIIQQQII8s>`.
   - m1n1: `S/hv_autonomous_manifest.h:35` `reserved`.
2. In the VALIDATE stage, m1n1 checks: manifest target == compiled `HV_LAUNCH_TARGET` == ADT `target-type`.
3. Keep `layout_version` 1.

---

## 2. Values: derivable now vs J457-capture-only

| Value | J313 | J457 | Status |
|---|---|---|---|
| Board target | "J313" 0x3331334a | "J457" **0x3735344a** | [V] live ADT `target-type` = "J457", `target-sub-type` = "J457AP", board-id 0x2A |
| MPIDRs | 0..3, 0x10100..0x10103 | same | [V] live ADT cpu `reg` and `cluster-id` |
| xHCI (Windows) | drd1 0x502280000, IRQ 857 | same | [V] live ADT |
| xHCI DARTs | 0x502f00000 / 0x502f80000 | same (IRQ 861) | [V] live ADT `dart-usb1` |
| drd0 (proxy) | 0x382280000, IRQ 777 | same | [V] live ADT `usb-drd0`. `DTS/t8103.dtsi:1678-1683` [V] |
| vUART / UART | 0x235200000 | same, IRQ 605 | [V] live ADT `uart0` |
| AIC | 0x23B100000 (`aic,1`) | same | [V] live ADT |
| ANS | 0x277400000, IRQs 584/583/586/585/590 | same | [V] live ADT (vNVMe bridge uses m1n1's ADT-driven nvme) |
| DRAM | 8 GiB @ 0x800000000 | same | [V] `/chosen` `dram-base`/`dram-size`, `hw.memsize` |
| `boot_args.phys_base` / `mem_size` → **golden `ram_size`** | 0x800000000 / 0x1df708000 → 0x18f708000 | **capture** | macOS 27 iBoot puts the kernel region end at 0x9D7A24000 (estimate ≈ 0x187A24000 guest RAM) [V value, I applicability]. The stub 13.5 iBoot2 will differ |
| ADT size (`boot_args.devtree_size`) | 0x5941c (aligned 0x5c000) | **capture** | Not readable from macOS; it is also built by a different iBoot2 |
| TrustCache size | ≤ 0x58000 | **capture** | macOS shows `/chosen/memory-map` entries as `<>` [V ioreg] |
| SEPFW size | 0x56c000 | **capture** | Board-specific SEP image [I] |
| preoslog size | 0x40000 | **capture** | — |
| → `firmware_base` (FDF base, guest entry) | 0x8510b4000 | **derived from capture**: 0x851000000 + A(adt) + A(tc) | formula `S/hv_assisted_layout.c:28-43` [V] |
| → `boot_args_base` (`PcdBootArgsPointer`, arg0) | 0x8533e8000 | **derived**: `firmware_base` + 0x1D88000 + A(sepfw) + preoslog | `S/hv_assisted_layout.c:44-53`; FW size 0x1D88000 [V] |
| → `top_of_kernel_data` must be ≤ 0x860000000 | 0x8533ec000 | derived | `S/hv_autonomous_runtime.c:227` |
| ADT sha256 | `0912e589…d27c` | capture (informational) | Two flavours: assisted = sha256 of `u.adt.build()` (`run_uefi.py:186`). Raw = bytes at `boot_args.devtree` |
| iBoot framebuffer (`video.base/stride/depth`) | — | capture (only m1n1's console uses it) | macOS `vram` = 0x9DAA24000 + 0xA90C000 [V], 13.5 unknown |
| m1n1 natural `heap_top`, `u.base` | (below 0x850000000) | **capture**; must be < 0x850000000 | `run_uefi.py:144-148` |
| Stub OS firmware version | V13_5 | capture (expected 13.5) | `research/HARDWARE_MAP_J457.md:30` [V doc] |
| `/chosen/carveout-memory-map` under stub | — | capture; check nothing inside 0x850000000..ram_end | Mu does not read it at this pin (`MemoryInitPeiLib.c:305-320`) [V] |
| Post-`hv_init` CPU sysregs, stage-2 mapping set | golden | capture via the contract frames | expected identical [I] |
| xHCI handoff state (USBCMD/USBSTS/IMAN at handoff) | "halted, HSE\|PCD stale, interrupter disabled" (`M/tests/hv_xhci_handoff_test.c:44`) | capture | — |
| DCP accepts `FMT_BGRA` swap and scale | validated | **hardware test** | — |

---

## 3. USB port / cable delta (no code)

- Upstream design: `drd0` = m1n1 proxy and debug link, `drd1` = Windows.
  - Mu skips index 0 (`AppleUsbTypeCBringupDxe.c:227-233`).
  - DSDT `XHC1` and the hypervisor use drd1.
  - Assisted mode deletes the proxy's own controller (`hv/__init__.py:2006-2030`) [V].
- Measured on this iMac: **drd0 carries the keyboard hub, drd1 carries the debug MacBook Pro** (`docs/MACHINE_PROFILE.md` §6) [V].
- In the current cabling, assisted mode would remove `usb-drd1` from the guest ADT, and Windows would get no USB at all [V code, I outcome].
- **Delta: swap the cables.**
  - The J293 debug host goes to the drd0 port. Asahi label: `typec0` "USB-C Back-right" (`DTS/t8103-j457.dts:59-61`).
  - The keyboard hub goes to the drd1 port: `typec1` "Back-left" (:63-65).
  - The orientation of "left/right" is [I]. Confirm with `ioreg` after re-plugging.
- Rejected alternative: give drd0 to Windows. That touches six places:
  - DSDT: 0x382280000, IRQ 777
  - Mu skip index
  - `hv_irq_routes.c`: 777
  - `hv_vgic.c` macros: 0x382f00000/0x382f80000
  - golden devices
  - `run_uefi.py` tracer

---

## 4. Capture procedure on J457, with the MacBook Pro M1 (J293) as debug host

**Preconditions.** These are owner-run, outside this design, and write boot policy:
- Asahi stub with m1n1 stage 1 installed on J457, stub OS 13.5.
- The ESP has **no** `m1n1/boot.bin`, or a J313 one is renamed away. Stage 1 then stays in proxy mode.

Everything below was described as **read-only with respect to disks, NVRAM and boot policy**. **Corrected 2026-11-30:** two exceptions exist (ESP `boot.bin` rename to reach proxy mode; PMU counter reset by `m1n1.setup`), documented in docs/BOOT_TEST_PROCEDURE.md. It reads RAM and the ADT over the proxy.
A chainload only replaces RAM contents; a power cycle undoes it.

**Phase A: pure read**

| # | Step | Purpose |
|---|---|---|
| A1 | Cable the J293 to the J457 **drd0** port (section 3). Use a USB-C data cable, not a charge-only cable. | proxy link |
| A2 | Power on the J457. On the J293, list the ports with `ls /dev/cu.usbmodem*`. Identify the proxy with `python3 tools/proxy_port_roles.py` (read-only protocol probe). | find `M1N1DEVICE` |
| A3 | Optional, needed for heap/base facts: chainload the project's m1n1 into RAM with `python3 m1n1_windows/proxyclient/tools/chainload.py dist/<plat>/<profile>/m1n1.macho`. Use the debug profile, built with `--platform j457` but still holding the provisional layout. | the HV-hosting m1n1's own heap and base |
| A4 | ~~`M1N1DEVICE=… python3 probe.py`. It is already read-only~~ **Correction (2026-11-30):** `probe.py` (like `chainload.py`, `shell.py`, `reboot.py`) imports `m1n1.setup`, which resets a PMU boot-error counter on the target, so it is **not** strictly read-only (effect benign). Use `tools/capture_j457_phase_a.py` (avoids `m1n1.setup`) instead. Also: entering proxy mode requires renaming `m1n1/boot.bin` on the stub's ESP, a disk write (see docs/BOOT_TEST_PROCEDURE.md A1/A9). | sanity: J457, 8 CPUs, 8 GiB |
| A5 | New read-only `tools/capture_launch_facts.py`, derived from `probe.py` (proposed, about 80 lines). It prints and writes a JSON:<br>• `u.ba`: revision, phys_base, mem_size, devtree_size, top_of_kernel_data, video.{base, width, height, stride, depth}<br>• `u.adt["chosen"]["memory-map"]`: TrustCache, SEPFW, preoslog (base, size)<br>• `u.heap_top` (natural), `u.base`<br>• `len(u.adt.build())`, `sha256(u.adt.build())`; raw `sha256(iface.readmem(devtree, devtree_size))`<br>• `/chosen/carveout-memory-map` (all region-id base and size)<br>• reg and interrupts of `usb-drd0/1`, `dart-usb0/1`, `uart0`, `disp0`, `dcp`<br>• `target-type`, `target-sub-type`<br>• stub OS firmware version (also visible in m1n1's boot log)<br>It must **exclude** serial numbers, ECID/die-id, MAC addresses and UUIDs from output. | every capture-only row in section 2 |
| A6 | On the J293, offline: run `hv_assisted_layout_compute` arithmetic (or `tests/hv_assisted_layout_test` with the new inputs) to get `firmware_base` and `boot_args_base`. Check `top_of_kernel_data` ≤ 0x860000000 and natural `heap_top` ≤ 0x850000000. Write `config/j457-guest-layout.json`. Then run `python3 tools/generate_guest_layout.py --platform j457` and `run_uefi.py --dry-run --layout config/j457-guest-layout.json` (host-only). | layout |
| A7 | Power-cycle the J457 (restores the stage-1 state). | — |

**Phase B: contract snapshot for the golden**

Phase B executes `hv_init()` and stage-2 setup. That is volatile state only, and no guest instruction runs, but the
owner should approve it separately.

| # | Step |
|---|---|
| B1 | Build the J457 m1n1 and FD with the layout from A6. Add a `--stop-before-start` flag to `run_uefi.py` that returns before `hv.start()` (`run_uefi.py:380`). Checkpoints 0-3 are captured before that line (:222, :267, :374-375) [V]. |
| B2 | `python3 run_uefi.py --platform j457 --stop-before-start --contract-output captures/j457-contract.bin --display-mode none <J457_EFI.fd>` |
| B3 | `python3 tools/launch_contract.py captures/j457-contract.bin`: decode the 4 snapshots (target, RAM, regions, CPU sysregs, IRQ routes, mappings). |
| B4 | Hand-write `S/hv_launch_golden_j457.c` from the PRE_HV_INIT and POST_HV_INIT snapshots, as `hv_launch_golden_j313.c` was ("captured from the clean eight-core assisted launch", `hv_launch_golden_j313.h:8-10`). Reboot the J457 with `m1n1_windows/proxyclient/tools/reboot.py`. |

Phase C (first guest execution, Mu shell from RAM disk) is a separate, later approval.

---

## 5. Host unit tests that are J313-specific

| Test | J313 coupling | J457 counterpart |
|---|---|---|
| `M/tests/hv_launch_golden_j313_test.c` | guest entry 0x8510b4000, arg0 0x8533e8000, IRQ 857, Apple-input variant | `hv_launch_golden_j457_test.c`: captured entry and arg0; exactly 1 route (857); **no** input variant |
| `M/tests/hv_launch_j313_test.c` (:8-53, :72, :84-102) | J313 schemas, masks, target, region base | Parametrize on `HV_LAUNCH_TARGET`. Add a case that rejects a J313 target in a J457 build |
| `M/tests/hv_launch_snapshot_test.c:37` | target 0x3331334a | add 0x3735344a |
| `M/tests/hv_autonomous_memory_test.c:11-14` | J313 `mem_size` 0x1df708000 → 0x18f708000 | add the J457 captured `mem_size` |
| `M/tests/hv_assisted_layout_test.c:10-19` | J313 ADT, TC, FW, SEPFW and preoslog sizes → addresses | add J457 captured sizes → J457 layout addresses |
| `M/tests/display_guest_test.c:62-70` | panel 2560x1600 fits | add a 4480x2520 panel: 2560x1600 → 4032x2520 at x=224; 2560x1440 → full screen |
| `M/tests/hv_xhci_handoff_test.c:44` | "measured J313 handoff" register state | add the J457 measured state (Phase B) |
| `M/tests/hv_diag_test.c:191-199`, `hv_launch_contract_test.c:20-91` | J313 names, SoC values | none (rename optional) |
| `M/tests/hv_apple_input_contract_test.c` | J313 SPI input | not applicable to J457 |
| `W/tests/test_guest_layout_generation.py` (:11-13, :38-40, :132) | J313 layout, Mu include path, 2560/1600/10240 | J457 variant |
| `W/tests/test_j313_launch_descriptor.py:4-24` | target 0x3331334A, J313 MPIDRs | J457 target |
| `W/tests/test_launch_contract.py:19, 89` | magic, target "J313" | target "J457" decode |
| `W/tests/test_launch_contract_proxy.py:16-19` | J313 function names (source scan) | unchanged unless renamed |
| `W/tests/test_usb_acpi.py:8, 28` | AIR DSDT path, IRQ 857 | same assertions against the `iMac2021TwoPortPkg` DSDT, plus COM0 605, plus no APPL0001 |
| `W/tests/test_mu_windows_autoboot.py:7-8`, `test_mu_firmware_interrupt_backend.py:10, 19` | AIR DSC, FDF and build dir | J457 package paths |
| `W/tests/test_apple_input_{acpi,contract,hw,windows_package}.py`, `test_apple_spihid_protocol.py` | J313 input | J457: a single test asserting absence |
| `W/tests/test_display_mode_contract.py:51-58`, `tests/virtual_display_firmware_contract_test.c:20-23` | 0x85F000000 / 0xFA0000 / 2560 / 1600 / 10240 | add the J457 geometry (option B 2560x1440/10240/0xE10000) |
| `W/tests/test_artifact_manifest.py`, `test_build_standalone.py`, `test_public_scripts.py`, `test_public_documentation.py`, `test_standalone_image.py:127-188`, `test_bootstrap_image.py:136`, `test_install_esp.py:22` | `dist/j313`, the J313 layout path, `J313_EFI.fd`, the J313 manifest contract | platform-parametrized copies |
| `W/tests/test_j313_madt_topology.py` | MADT topology (SoC-level) | reuse as-is (the same MADT is used) |
| `W/tests/test_vgic_irq_queue_contract.py:188` | source-order check on `hv_prepare_j313_xhci_handoff` | none |

---

## 6. Ordered implementation plan (smallest compilable increments)

Each step builds. J313 outputs stay byte-identical (J313 is the default everywhere).

- **H1: platform selector in tooling, no behaviour change.**
  - `guest_layout.py`: optional `target` key, defaulting to "J313".
  - `render_c` emits a neutral `AUTONOMOUS_LAYOUT` plus `HV_LAUNCH_TARGET`.
  - `generate_guest_layout.py --platform`.
  - `build-standalone.sh --platform` (paths, `dist/<platform>`, FD name, AppleInput AML gate inverted for j457).
  - `artifact_manifest.py` per-platform contract.
  - Gate: J313 build reproduces the same `SHA256SUMS`; the Python tests pass.
- **H2: m1n1 target abstraction.**
  - Replace the literal `HV_J313_TARGET` comparisons with `HV_LAUNCH_TARGET` (`S/hv_launch_j313.c:149,163`).
  - The golden reads the framebuffer, FW base, boot args and RAM base from the generated layout instead of literals.
  - Add a VALIDATE-stage ADT `target-type` check.
  - Gate: `tests/run_host_tests.sh` green; J313 behaviour identical.
- **H3: J457 skeleton.**
  - `config/j457-guest-layout.json` (provisional: J313 numbers, `"target":"J457"`, framebuffer option A).
  - `hv_launch_golden_j457.c` (provisional `ram_size` 0; marked UNCAPTURED, so standalone fails closed at PRE_HV_INIT by design).
  - Makefile/`PLATFORM` object selection.
  - `j457` counterparts of the host tests from section 5.
  - Together with Mu doc steps 1-3, `build-standalone.sh --platform j457 --debug-build` compiles end-to-end.
- **H4:** manifest target fourcc (packer and m1n1), plus `run_uefi.py` asserts for `guest_base`/`bootargs_base` against the layout.
- **H5:** Phase A capture → final layout and FDF base. Phase B capture → golden.
- **H6:** assisted boot to the Mu shell (cables swapped, framebuffer option A), then framebuffer option B, then standalone.

## 7. Open questions / risks

1. **The stub-dependent layout is fragile.**
   - `firmware_base` and `boot_args_base` move whenever the stub ADT, TrustCache or SEPFW size changes. That happens
     with stub OS updates, and possibly with the Asahi installer version [I].
   - Pinning the stub is mandatory. Otherwise, adopt fixed-slot packing in `hv_assisted_layout.c` and in the Python
     `load_raw` (Mu doc section 4.2).
2. **Silent hang.** The assisted path has no check that Mu's baked `PcdBootArgsPointer`/FD base match the live
   computation [V]. H4 must land before the first J457 assisted run.
3. **DCP on J457** (power-cycle branch, BGRA swap, scaling through the DP855 TCON) is unvalidated [I]. Fallback:
   `--display-mode virtual`.
4. **CPU sysreg golden values** (`apvmkey*`, `apsts`) are compared EXACT. They are expected to be m1n1 constants and
   identical across T8103 boards [I]. Confirm in Phase B.
5. **"Back-left/right" orientation and DFU-port identity** on J457 are unconfirmed [I]. They only affect which
   physical socket each cable goes into.
6. **macOS 27 carve-outs inside 0x840500000..0x875b94000** (live ADT region-ids 45-48, 167, 191, 19, 180, 344)
   overlap the guest window [V values]. They are expected to be absent under the 13.5 stub iBoot2 [I]. Verify in A5,
   because Mu does not reserve carve-outs at this pin.
7. **GPU (AppleAgx), AppleAns StorPort and the DCP owner gate** are on newer branches only. They are out of scope at this pin.
