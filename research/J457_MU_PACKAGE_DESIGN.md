# J457 Mu platform package: design

Target: iMac 24" M1 2021, two-port, `iMac21,2`, board **J457AP**, T8103 B1, 8 GB.
Base stack: `~/BootCampBuild/windows-on-m1` (root `1599c225c` = tag `j313-8core-native-input-v1` + one build-script patch),
m1n1 `m1n1_windows/` @ `9cd80ac6`, Mu `mu/` @ `8b4dc4b4`. Design only: nothing was built or changed.

Legend: **[V]** verified (file:line, or a read-only command on this iMac); **[I]** inference.
Path shorthands: `W/` = `~/BootCampBuild/windows-on-m1/`, `MU/` = `W/mu/`, `AIR/` = `MU/Platform/MacBookAirMid2020Pkg/`,
`MINI/` = `MU/Platform/MacMini2020Pkg/`, `SIL/` = `MU/Silicon/Apple/`, `DTS/` = `upstream/linux/arch/arm64/boot/dts/apple/`.
"Live ADT" = `ioreg -p IODeviceTree -l -w0` on this iMac (macOS 27.2.1, iBoot mBoot-20457.41.3).

**Caveat on live ADT values [I]:** under the Asahi stub, the ADT is built by the stub's iBoot2 (13.5), not by the
macOS 27 iBoot that produced the live dump. SoC-fixed values (MMIO bases, AIC numbers, MPIDRs) are the same silicon and
are safe to take from the live ADT. Sizes, carve-outs and boot_args values are **not** safe to take from it; see
`J457_HYPERVISOR_DELTA.md` section 4.

---

## 0. Key findings (read first)

1. **The J313 package is a thin layer.** It has 10 hand-written files plus one generated include. Everything
   SoC-level (MADT/GTDT/PPTT, PrePi, MemoryInitPeiLib, SimpleFbDxe, USB bring-up, ACPI loader) lives in
   `SIL/T810XFamilyPkg` and `SIL/AppleSiliconPkg` and is reused unchanged. [V: file list in section 1]
2. **Every DSDT MMIO and AIC value the J313 DSDT uses is identical on J457**, verified against the live ADT:
   - usb-drd1 = 0x502280000, IRQ 857
   - dart-usb1 = 0x502f00000/0x502f80000
   - uart0 = 0x235200000
   - MPIDRs 0..3 and 0x10100..0x10103

   The DSDT changes are therefore:
   - drop `AINP` (APPL0001)
   - fix the COM0 IRQ to **605**
   - rename the OEM table ID
   [V: section 2]
3. **The SMBIOS PCDs are dead at this pin.** `SmbiosInfoDxe.c` hard-codes "Not Specified" strings and Type 3 chassis
   `0x0A` (Laptop), and no C file reads `PcdSmbiosSystem*`. Setting "iMac21,2" in the DSC alone changes nothing that
   Windows sees. A small `SmbiosInfoDxe` patch is needed. [V: section 2.4]
4. **The 30-bpp question does not apply to this stack.** The guest never sees the iBoot framebuffer:
   - m1n1 gives the guest a 32-bpp XRGB **virtual** framebuffer in guest RAM.
   - In physical mode, DCP scans that buffer out as `FMT_BGRA` with hardware scaling.
   - The iBoot 30-bpp buffer is used only by m1n1's own text console.

   On J457 the J313 2560x1600 surface already works as-is: it is pillarboxed to 4032x2520 at x=224. A 2560x1440
   surface fills the 16:9 panel with no memory-map change. [V: section 3]
5. **Mu has no hard-coded RAM size or framebuffer geometry.** RAM and framebuffer come from the boot_args that m1n1
   writes. What *is* hard-coded:
   - `PcdBootArgsPointer`
   - `PcdAdtPointer`
   - the FD base (`0x8510B4000`)

   These three come from the guest layout, and the layout depends on the stub ADT, TrustCache, SEPFW and preoslog
   **sizes**, which can only be measured on J457 under m1n1. [V: section 4]

---

## 1. Inventory and J457 classification

### 1.1 Files in `AIR/` (MacBookAirMid2020Pkg)

| File | What it carries (J313 value) | J457 action | J457 value + source |
|---|---|---|---|
| `MacBookAirMid2020.dsc` | `PLATFORM_NAME=MacBookAirMid2020`, `PLATFORM_GUID=482c40bb-…`, `OUTPUT_DIRECTORY`, `FLASH_DEFINITION` (AIR/…dsc:23-31) [V] | **parameter change** (copy as `iMac2021TwoPort.dsc`) | `PLATFORM_NAME=iMac2021TwoPort`, new GUID, `OUTPUT_DIRECTORY=Build/iMac2021TwoPort-$(ARCH)` |
| ″ | `AIC_BUILD=TRUE` (:33), overridden to FALSE by the build (`W/scripts/build-standalone.sh:261` `BLD_*_AIC_BUILD=FALSE`) [V] | copy unchanged | Same: vGIC build. GIC PCDs come from `SIL/T810XFamilyPkg/T810XFamilyPkg.dsc.inc:44-60` [V] |
| ″ | `-DSILICON_PLATFORM=8103` (:38) [V] | copy unchanged | T8103: live ADT `chip-id`=0x8103, `platform-name` t8103 [V MACHINE_PROFILE] |
| ″ | SMBIOS PCDs: `"MacBook Air (Mid 2020)"`, `"MacBookAir10,1"`, `"MacBook Air (MacBookAir10,1)"` (:42-44) [V] | parameter change (has no effect until the §2.4 patch) | `"iMac (24-inch, M1, 2021)"` [V live ADT `/product` `product-name`], `"iMac21,2"` [V `sysctl hw.model`; root `model`], `"iMac (iMac21,2)"` |
| ″ | `PcdAppleNumDwc3Controllers|2` (:49) [V] | copy unchanged | 2: live ADT has `usb-drd0@82280000` and `usb-drd1@2280000` [V] |
| ″ | `PcdInitializeRamdisk|TRUE` (:52) [V] | copy unchanged | — |
| ″ | Component `MacBookAirMid2020Pkg/AcpiTables/DeviceAcpiTables.inf` (:57) [V] | rename path | `iMac2021TwoPortPkg/AcpiTables/DeviceAcpiTables.inf` |
| ″ | BootLaunchApp / WindowsAutoBootDxe / AcpiViewApp components (:64-74) [V] | copy unchanged | — |
| ″ | `!include MacBookAirFamilyPkg/MacBookAirFamily.dsc.inc` (:82) [V] | **replace** | `!include iMacFamilyPkg/iMacFamily.dsc.inc` (new, §1.3) |
| ″ | `!include MacBookAirMid2020Pkg/J313GuestLayout.dsc.inc` (:84) [V] | **replace** | `!include iMac2021TwoPortPkg/J457GuestLayout.dsc.inc` (generated, §4) |
| ″ | `PcdDebugPrintErrorLevel 0x80000447`, `PcdResetOnMemoryTypeInformationChange FALSE` (:96-111) [V] | copy unchanged | Hypervisor-generic bench fixes |
| `MacBookAirMid2020.fdf` | `[FD.J313MacBookAirMid2020_EFI]` (:30) → output `J313MACBOOKAIRMID2020_EFI.fd`, which the build script consumes (`build-standalone.sh:315`) [V] | parameter change | `[FD.J457iMac2021TwoPort_EFI]` → `J457IMAC2021TWOPORT_EFI.fd` |
| ″ | `BaseAddress = 0x8510B4000`, `Size = 0x1E00000` (:37-38). Must equal layout `firmware_base`/`firmware_max_size`, checked by `W/guest_layout.py:134-148` [V] | **parameter change (capture-dependent)** | `firmware_base` = `phys_base + 16 MiB + align16K(ADT size) + align16K(TrustCache size)` (`m1n1_windows/src/hv_assisted_layout.c:28-43`) [V]. Must be measured on J457 (DELTA doc §4) |
| ″ | Linux-image header, FV layout, DXE list, PrePi, ACPI INFs (:63-354) [V] | copy unchanged except 3 paths | Rename `MacBookAirMid2020Pkg/AcpiTables/DeviceAcpiTables.inf` (:274) and `MacBookAirFamilyPkg/AcpiTables/DeviceFamilyAcpiTables.inf` (:291). Keep `T810XFamilyPkg/AcpiTables/CPUAcpiTables.inf` (:275) and `GenericAcpiTables.inf` (:284) |
| ″ | `SECTION RAW = MacBookAirMid2020Pkg/Resources/RegulatoryLogos.png` (:320) [V] | copy unchanged | The Mini/MBP/Studio FDFs reference the Air copy too (`MINI/MacMini2020.fdf:261`) [V] |
| `MacBookAirMid2020Pkg.dec` | `PACKAGE_NAME = MacBookAirFamilyPkg` (:3). This is a **copy-paste bug**: the name should be MacBookAirMid2020Pkg. Token GUID `2cedbdbc-…` (:11) [V] | rewrite (trivial) | `PACKAGE_NAME = iMac2021TwoPortPkg`, new package and token GUIDs |
| `PlatformBuild.py` | `PackagesSupported`, `Scopes`, DSC path, `GetName`, `ACTIVE_PLATFORM`, `PRODUCT_NAME` (:33, :36, :123, :126, :158, :181, :195-196) [V] | parameter change | `iMac2021TwoPort…`. Otherwise identical. It differs from `MINI/PlatformBuild.py` only in names, imports and the CLI `ACTIVE_PLATFORM` override [V `diff`] |
| `J313GuestLayout.dsc.inc` | **Generated** by `W/tools/generate_guest_layout.py:15-19`. PCDs: `PcdBootArgsPointer 0x8533e8000`, `PcdAdtPointer 0x851000000`, ramdisk `0x860000000`/`0x40000000`, low-memory window `0x100000`/`0x3ff00000` → `0x8a0100000` (:6-15) [V] | **regenerate** | `J457GuestLayout.dsc.inc` from `config/j457-guest-layout.json`. `PcdAdtPointer` stays 0x851000000 [V: `HV_ASSISTED_GUEST_OFFSET` 16 MiB, `hv_assisted_layout.h:10`]. `PcdBootArgsPointer` is capture-dependent. Ramdisk and low-memory window are unchanged (valid for 8 GB, §4) |
| `AcpiTables/DeviceAcpiTables.inf` | `FILE_GUID 3ff4732c-9411-4e10-a10c-8b39df282e83`. **Must stay**: every platform uses it and `AcpiPlatformDxe` finds the table set by GUID PCD (`SIL/AppleSiliconPkg/Drivers/AcpiPlatformDxe/AcpiPlatform.c:185`) [V] | copy unchanged | Sources DBG2/MCFG/DSDT |
| `AcpiTables/DSDT.asl` | J313 DSDT (§2.1) | **parameter change + delete block** | §2.1 |
| `AcpiTables/J313AppleInput.asl.inc` | **Generated** (`W/tools/generate_apple_input_contract.py:18`). `AINP`/`APPL0001`: SPI3 0x23510C000, GPIO 0x23C100000, 0x23D1F0000, GSIV 0x361=865, `_DSD` GPIO 195/13, parent IRQ 330 (:1-46) [V] | **drop** | J457 has no SPI keyboard. The live ADT has `spi1`, `spi4`, no `spi3`/`ipd` [V `ioreg`]. `DTS/t8103-j457.dts` has no spi-hid node [V] |
| `AcpiTables/DBG2.aslc` | ARM PL011 subtype 0x3 at `PcdAppleUartBase + 0x1000` = 0x235201000, served by m1n1 `hv_pl011`/`hv_vuart` (:88-93) [V] | copy unchanged | UART base 0x235200000 on J457: live `uart0` reg 0x35200000 through arm-io range 0x0→0x200000000 [V] |
| `AcpiTables/MCFG.aslc` | ECAM 0x690000000, bus 0..0 (:34-37). This is the synthetic hv_pci root (vNVMe) [V] | copy unchanged | Hypervisor-defined, board-independent |
| `Resources/RegulatoryLogos.png` | — | copy unchanged | — |
| `__pycache__/PlatformBuild.cpython-312.pyc` | build artefact | ignore | — |

### 1.2 J313-specific files elsewhere in `MU/`

Command: `grep -rn -i 'j313|MacBookAir|0x3331334a|APPL0001|j31x'` over `MU/`, excluding MU_BASECORE, Common and Build. [V]

| Location | Content | J457 action |
|---|---|---|
| `MU/Platform/MacBookAirFamilyPkg/MacBookAirFamily.dsc.inc` | `PcdSmbiosSystemFamily "MacBook Air"` (:2); `PcdFrameBufferWidth/Height/PixelBpp 2560/1600/30` (:4-6); `PcdVideo*Resolution 2560x1600`, ConOut 150x150 (:15-22); component family ACPI INF (:25) [V] | **replace** with `iMacFamily.dsc.inc` (§1.3) |
| `MU/Platform/MacBookAirFamilyPkg/AcpiTables/FADT.aslc` | `EFI_ACPI_6_4_PM_PROFILE_MOBILE` (:38); PSCI-compliant, SMC conduit (:75) [V] | **replace** with the desktop FADT (copy of `MU/Platform/MacMiniFamilyPkg/AcpiTables/FADT.aslc`, which differs only at :39 `PM_PROFILE_DESKTOP` plus comments) [V `diff`] |
| `MU/Platform/MacBookAirFamilyPkg/AcpiTables/DeviceFamilyAcpiTables.inf` | `FILE_GUID 2f0f9a5f-f300-420a-9284-41898e9c376a`, required by `AcpiPlatform.c:283` [V] | copy unchanged into iMacFamilyPkg |
| `MU/Platform/MacBookAirFamilyPkg/MacBookAirFamilyPkg.dec` | token GUID `25c79ad2-…` [V] | new `iMacFamilyPkg.dec` |
| `MU/.gitmodules` | branches `dep/*-j313` (:4-16) [V] | no change. These are submodule branch names only |
| `MU/Platform/{MacBookProEarly2023,MacStudio2022,MacBookProLate2020,MacMini2020}Pkg/*.fdf` | `SECTION RAW = MacBookAirMid2020Pkg/Resources/RegulatoryLogos.png` [V] | none. Do not delete the Air package |
| `SIL/AppleSiliconPkg/Drivers/AppleUsbTypeCBringupDxe/AppleUsbTypeCBringupDxe.c:227-233` | skips DWC3 index 0 and 2 ("DFU port") [V] | **copy unchanged** if the debug host moves to the drd0 port (see DELTA §3). Otherwise this becomes a code change |
| `SIL/AppleSiliconPkg/Drivers/SmbiosInfoDxe/SmbiosInfoDxe.c:170-172, 205-208` | hard-coded strings; chassis `0x0A` Laptop [V] | **patch** (§2.4) |
| `SIL/T810XFamilyPkg/*` (MADT, GTDT, PPTT, CSRT, BERT, MemoryInitPeiLib, dsc.inc) | SoC-level; no J313 string [V grep] | copy unchanged (§2.2) |

There are **no** `0x3331334a`, `APPL0001` or `J313` hits in `SIL/` [V grep]. The audit's `PcdAnsInstalledEspStartLba=0x1D5AF00`
and fixed ESP GUID **do not exist at this pin** (`grep -rn 'EspStartLba|1d5af00'` over `MU/Platform` and `SIL/` returns nothing) [V].
Those belong to the unbuildable `main` only.

### 1.3 New packages (proposed layout)

```
mu/Platform/iMacFamilyPkg/
  iMacFamilyPkg.dec                      new GUIDs
  iMacFamily.dsc.inc                     from MacMiniFamilyPkg.dsc.inc
  AcpiTables/FADT.aslc                   = MacMiniFamilyPkg FADT (PM_PROFILE_DESKTOP)
  AcpiTables/DeviceFamilyAcpiTables.inf  FILE_GUID 2f0f9a5f-… (unchanged)
mu/Platform/iMac2021TwoPortPkg/
  iMac2021TwoPort.dsc / .fdf / Pkg.dec / PlatformBuild.py   from AIR/, renamed
  J457GuestLayout.dsc.inc                generated from config/j457-guest-layout.json
  AcpiTables/{DSDT.asl, DBG2.aslc, MCFG.aslc, DeviceAcpiTables.inf}
```

Package name `iMac2021TwoPortPkg` follows `docs/COMPONENT_REUSE_PLAN.md` row 5. The family name matches the unmerged NT-for-ASi PR #17
(`research/AUDIT_NT-for-ASi.md:22`).

`iMacFamily.dsc.inc` contents:
- `PcdSmbiosSystemFamily "iMac"`.
- `PcdFrameBufferWidth/Height` = the guest virtual framebuffer, **not** the panel. These PCDs have no C consumer in
  AppleSiliconPkg [V grep], but keep them truthful.
- `PcdFrameBufferPixelBpp 32`.
- `PcdVideoHorizontal/VerticalResolution` = the guest virtual framebuffer, or **0** (= pick the highest GOP mode). If
  they mismatch the single GOP mode, GraphicsConsole falls back to 800x600 and then to the current mode
  (`MU/MU_BASECORE/MdeModulePkg/Universal/Console/GraphicsConsoleDxe/GraphicsConsole.c:460-531`) [V]. A mismatch is
  harmless but noisy.

### 1.4 Diff: J313 `AIR/` vs NT-for-ASi `MacMini2020Pkg` (J274), and what to borrow

The pinned Mu's `MINI/` is **byte-identical** to NT-for-ASi `861dcc49` `Platform/MacMini2020Pkg` (all 9 files `cmp`-equal) [V].
So the diff below is against NT-for-ASi.

| Aspect | J313 (`AIR/`) | J274 Mini (`MINI/`) | Borrow for J457? |
|---|---|---|---|
| FD base | 0x8510B4000, BlockSize 0x1000 × 0x1E00 (hypervisor guest) | 0x830000000, BlockSize 0x4000 × 0x780 (bare-metal AIC) [V fdf diff] | **No.** Keep the J313 hypervisor layout |
| FADT PM profile | MOBILE (`MacBookAirFamilyPkg/.../FADT.aslc:38`) | **DESKTOP** (`MacMiniFamilyPkg/.../FADT.aslc:39`; `MINI/AcpiTables/FADT.aslc` is identical) [V] | **Yes.** Windows applies desktop power policy and hides battery UI [I] |
| FADT placement | family package | Mini has it in both family and platform INFs (`MINI/AcpiTables/DeviceAcpiTables.inf:20-22`) [V] | Keep it in the family only, as J313 does |
| SMBIOS family | "MacBook Air" | "Mac Mini" | Use "iMac" |
| FB PCDs | 2560x1600x30 | 1920x1080x30 (family); the platform DSC lines are commented [V] | Neither. Use the guest geometry (§3) |
| `PcdAppleNumDwc3Darts` | not set (dec default 4, `AppleSiliconPkg.dec:61`) | `4` (`MINI/MacMini2020.dsc:49`) [V] | Not needed (same as default) |
| DSDT `XHC1` | `Name(_CRS)`, 0x502280000/1 MB, IRQ 857, `_HID EISAID("PNP0D15")` | `Method(_CRS)`, **same** 0x502280000/1 MB/857, `_HID "PNP0D15"` [V diff] | Identical resource. Keep J313 form |
| DSDT `PCI0`/`RES0` (vNVMe root) | present | absent | **Keep J313** (the hypervisor needs it) |
| DSDT `AINP` | present | absent | **Drop** (follow Mini) |
| DSDT COM0 IRQ | 1097 | 1097 [V `MINI/AcpiTables/DSDT.asl:156`] | Neither. Use **605** (§2.1) |
| DBG2 | PL011 subtype 3 @ UART+0x1000 (hv_pl011) | Apple UART subtype 0xA @ UART base [V diff] | **Keep J313** (kdcom speaks PL011 via the hypervisor) |
| FDF DXE set | +SerialDxe, +PCI/NVMe, +WindowsAutoBootDxe, −MuVarPolicyFoundationDxe, +GenericAcpiTables, +family tables, with bench fixes | older set; PCI/NVMe commented out; MuVarPolicyFoundationDxe enabled; `AppleEmbeddedGpioControllerDxe` [V diff] | **Keep J313.** Each J313 change is documented as a bench fix in its comments (AIR fdf :140-162, :239-252, :277-291) |
| `PlatformBuild.py` | names only | names only | either |

Conclusion: clone **J313's package** (it carries all the hypervisor fixes) and take only the **desktop FADT and family
SMBIOS** from the Mini.

---

## 2. ACPI

### 2.1 DSDT for J457 first boot

`DefinitionBlock("DSDT.aml","DSDT",0x02,"Apple","J457",0x8103)`. The J313 OEM table ID is "J31x" (AIR DSDT.asl:20) [V].

| Device | J313 (AIR/AcpiTables/DSDT.asl) | J457 | Source of J457 value |
|---|---|---|---|
| `AINP` APPL0001 | `Include("J313AppleInput.asl.inc")` (:22-25) | **delete** | No spi3/ipd in live ADT [V]. The hypervisor already skips the route when `/arm-io/spi3/ipd` is absent (`m1n1_windows/src/hv_autonomous_runtime.c:376-377`) [V] |
| `CLPI`/`PLPI` packages | (:31-108), unreferenced (`_LPI` is commented out) | copy unchanged | — |
| `COM0` APPL8900 | MMIO 0x235200000-0x235200FFF (:129-132); **IRQ 1097** (:134) | MMIO unchanged; **IRQ 605** | Live ADT `uart0` `interrupts` = 605, reg child 0x35200000 → 0x235200000 [V]. `DTS/t8103.dtsi:876-881` `serial0` `AIC_IRQ 605` [V]. 1097 is a T600x value (`SIL/T600XFamilyPkg/DeviceTree/t600x-die0.dtsi:282`) [V]. In the vGIC, a hardware IRQ with no route keeps its number as the vINTID (`m1n1_windows/src/hv_irq_routes.c:56-59`) [V], and `hv_vuart` raises uart0's own AIC IRQ (`hv_vuart.c:46-51, 156-163`) [V]. Impact is cosmetic for first boot: kdcom uses DBG2's polled PL011 and no inbox driver binds APPL8900 [I] |
| `XHC1` PNP0D15 | 0x502280000-0x50237FFFF, 1 MB (:159-162); IRQ 857 level-high (:164); `_CCA 1` | **unchanged** | Live ADT `usb-drd1` reg[0] = 0x502280000 (size 0x11800), `interrupts` = 857 858 859 860 816 [V]. `DTS/t8103.dtsi:1827-1832` `dwc3_1` @0x502280000, `AIC_IRQ 857` [V]. `dart-usb1` = 0x502f00000/0x502f80000, IRQ 861 [V] |
| `PCI0` PNP0A08 + `_PRT` GSIV 64 + `_OSC` | bus 0, MMIO 0x400000000/512 MB, INTA→64 (:174-225) | copy unchanged | Synthetic root from `hv_pci` (layout `pci_bar_window`, `nvme_vintid` 64) |
| `RES0` PNP0C02 | ECAM 0x690000000/1 MB (:232-245) | copy unchanged | Same |
| `SOC`/`CLU0`/`CLU1`/`CPU0-7` ACPI0007 | UIDs 0-7, 4E + 4P (:251-353) | copy unchanged | Live ADT: cpu0-3 `reg` 0..3, cluster-id 0, `apple,icestorm`; cpu4-7 `reg` 0x100..0x103, cluster-id 1, `apple,firestorm` [V]. `hw.perflevel0/1.logicalcpu` = 4/4 [V sysctl] |

Not needed for first boot [I]:
- a second xHCI (drd0 stays with m1n1)
- PCIe Wi-Fi/BT (BCM4378 on `apcie`; the hypervisor exposes no real PCIe)
- audio, DCP, SMC, GPIO, battery, lid
- Ethernet (BCM57762 is not fitted on this unit, `docs/MACHINE_PROFILE.md` §8)

The Air's keyboard and trackpad are replaced by USB HID behind `XHC1`.

### 2.2 MADT / GTDT / PPTT / others (all in `SIL/T810XFamilyPkg/AcpiTables/`, reused unchanged)

| Table | Content | J457 assessment |
|---|---|---|
| MADT_Static.aslc | 8 GICC entries. MPIDR (0,0,0,0..3) for E and (0,1,1,0..3) for P, efficiency class 0/1, PMU GSIV 25 (:84-109). GICD `PcdGicDistributorBase` 0xf00000000, GICR 0xf10000000, ITS 0xF20000000 (:110-115) [V] | **Reuse.** The MPIDRs equal the live ADT cpu `reg` + cluster-id (0..3, 0x10100..0x10103) [V]. The GIC is virtual (hypervisor) |
| GTDT.aslc | arch timer PPIs from T810X PCDs 17/18/19/20 (`T810XFamilyPkg.dsc.inc:14-17`). `WATCHDOG_COUNT 0` (:62); its addresses are unused T600x values [V] | **Reuse** (SoC/hypervisor-level) |
| PPTT.aslc, CSRT.aslc, BERT.aslc | SoC topology and caches; no board strings [V grep] | **Reuse** |
| FADT | family-level (§1.4) | **Desktop** profile |
| DBG2, MCFG | §1.1 | **Reuse** |
| Generic tables (`AppleSiliconPkg/AcpiTables/GenericAcpiTables.inf`) | — | **Reuse** |

### 2.3 Physical port for `XHC1` (drd1)

- Asahi labels `typec0` (hpm0, dwc3_0 = drd0) "USB-C Back-right" and `typec1` (hpm1, dwc3_1 = drd1) "USB-C Back-left"
  (`DTS/t8103-j457.dts:59-65`; wiring `DTS/t8103-jxxx.dtsi:73-141`) [V].
- Measured on this iMac: drd0 carries the keyboard hub and drd1 carries the debug-host MacBook Pro (`docs/MACHINE_PROFILE.md` §6) [V].
- Upstream gives drd1 to Windows, and the assisted proxy deletes *its own* controller's nodes from the guest ADT
  (`m1n1_windows/proxyclient/m1n1/hv/__init__.py:2006-2030`) [V].
- **Design choice: move the cables.** The debug host goes to the drd0 port and the keyboard hub to the drd1 port. The
  DSDT then stays as above. Re-assigning Windows to drd0 instead would touch DSDT, Mu, `hv_irq_routes.c`, `hv_vgic.c`
  and `run_uefi.py` (DELTA §3).
- Which physical side "Back-left/right" means (viewed from the front or the back) is [I] until the owner records it.

### 2.4 SMBIOS for iMac21,2

| Field | J313 now | J457 proposal | Source |
|---|---|---|---|
| Type 1 Manufacturer | "Apple Inc." | same | — |
| Type 1 Product Name | **"Not Specified"** (hard-coded, `SmbiosInfoDxe.c:170-172`) [V] | "iMac (24-inch, M1, 2021)" | live ADT `/product` `product-name` [V] |
| Type 1 Version / SKU | "Not Specified" | "iMac21,2" / "iMac (iMac21,2)" | `sysctl hw.model`; root `model`; root `compatible` = "J457AP","iMac21,2","AppleARM" [V] |
| Type 1 Family | "Not Specified" | "iMac" | — |
| Type 2 Board product | "Not Specified" | "J457AP" | root `target-sub-type` [V] |
| Type 3 Chassis type | `0x0A` Laptop (`SmbiosInfoDxe.c:205-208`) [V] | `0x0D` All-in-One (SMBIOS spec) | `DTS/t8103-j457.dts:18` `chassis-type = "all-in-one"` [V] |
| Type 4 CPU | `PcdSmbiosCpuIdentifier "T8103"`, `PcdSmbiosCpuModel "Apple M1"` (`T810XFamilyPkg.dsc.inc:19-21`) | same | chip-id 0x8103 [V] |
| Serial / UUID | none | **leave empty** (privacy; nothing is sourced from the ADT at this pin) | — |

**Finding [V]:** `grep -rn PcdSmbiosSystem` over `SIL/` (`*.c`, `*.inf`) returns nothing. The Air and Mini DSC SMBIOS
PCDs are never consumed. Required change, about 20 lines:
- `SmbiosInfoDxe.inf`: add `[FixedPcd]` entries for `PcdSmbiosSystemModel`, `ModelNumber`, `Sku`, `Family`, plus a
  new `PcdSmbiosChassisType` (UINT8, dec default 0x0A).
- `SmbiosInfoDxe.c`: assign `mSysInfoType1Strings[1,2,4,5]` from `FixedPcdGetPtr`, and `mEnclosureInfoType3.Type`
  from the PCD.

The default keeps J313 output byte-identical.

---

## 3. Framebuffer / GOP

### 3.1 What the code assumes today

| Layer | Assumption | Evidence |
|---|---|---|
| Guest layout | virtual FB at 0x85f000000, 2560x1600, stride 10240 (= 0xFA0000 bytes) inside guest RAM | `W/config/j313-guest-layout.json:16-19` [V] |
| m1n1 standalone | writes **guest** boot_args `video.base/width/height/stride` from the layout and `video.depth = 32` | `m1n1_windows/src/hv_autonomous_runtime.c:271-276` [V] |
| m1n1 assisted | same, through `hv.tba.video.* = fb.*`, `depth = 32` | `W/run_uefi.py:272-277` [V] |
| Mu PrePi | patches `PcdFrameBufferAddress/Size` from guest boot_args (16K-aligned size) | `SIL/AppleSiliconPkg/PrePi/AdtParser.c:39-40` [V] |
| Mu MemoryInitPeiLib | reserves that range as `EfiReservedMemoryType` after a range check (page-aligned, inside RAM) | `SIL/T810XFamilyPkg/Library/MemoryInitPeiLib/MemoryInitPeiLib.c:280-303`; `SIL/AppleSiliconPkg/Include/Library/VirtualDisplayValidation.h:93-118` [V] |
| Mu GOP (SimpleFbDxe) | reads guest boot_args at `FixedPcdGet64(PcdBootArgsPointer)` (:191). **Rejects depth ≠ 32 and stride < 4·width** (:204-213 → `VirtualDisplayValidateGeometry`, VirtualDisplayValidation.h:38-40, 74-90). Publishes one mode, `PixelBlueGreenRedReserved8BitPerColor` (:264) | `SIL/AppleSiliconPkg/Drivers/SimpleFbDxe/SimpleFbDxe.c` [V] |
| Windows | Microsoft Basic Display over the GOP framebuffer | `research/AUDIT_windows-on-m1.md` §2 [V doc] |
| m1n1 physical scan-out | `display_prepare_guest_surface()` validates depth 32, 16K-aligned base/size, `size == stride*height` (`display_guest.c:5-26`). It maps the guest buffer into DCP's DARTs and calls `dcp_ib_swap_set_layer` with **`FMT_BGRA`** and a scaled target rect (`display.c:401-440`, fit in `display_guest.c:53-69`) [V] | DCP hardware converts and scales; no CPU conversion |
| m1n1 own console | the only code that touches the 30-bpp iBoot FB: `rgb2pixel_30` and friends when `video.depth & 0xff != 32` | `m1n1_windows/src/fb.c:107-141, 413` [V] |
| Assisted virtual display | streams the guest FB over USB to the host viewer; any `stride*height ≤ 4 GiB` | `m1n1_windows/src/hv_fb_stream.c:26` [V] |
| Standalone contract | golden FRAMEBUFFER region size 0xfa0000 and display 2560/1600/10240, size compared **exactly** | `hv_launch_golden_j313.c:61-62, 89-92`; `hv_launch_contract.c:120-124` [V] |

**About 30-bpp [V/I].** The note in `docs/COMPONENT_REUSE_PLAN.md` row 4 ("30-bpp x2r10g10b10 … colour/format handling
needed") comes from the Linux/U-Boot path, where simplefb hands over the iBoot buffer directly. In this stack:
- The guest buffer is always 32-bpp BGRX in guest RAM.
- Nothing converts pixels in software.
- DCP composites the BGRA layer onto the 10-bit panel pipe.

The only J457 risk is that DCP on J457 (stub 13.5 firmware) must accept the `FMT_BGRA` swap and scaling. That was
validated on J313 only [I]. `display_init()` takes the "SFW ≥ 15, stub < 15 → power-cycle + modeset" branch on this
machine: system firmware is mBoot-20457 and there is no notch (`/product` has no `partially-occluded-display`) [V live ADT;
logic `display.c:752-756`]. J313 exercises the same branch.

The panel's native resolution is 4480x2520 (`system_profiler SPDisplaysDataType`: "Retina 4.5K (4480 x 2520)", built-in) [V].
macOS's iBoot `vram` carve-out is 0x9DAA24000, length 0xA90C000 (177 MB) [V live ADT `vram@DAA24000`]. The 13.5-stub
`boot_args.video` (base, stride, depth) is **capture-only** (DELTA §4).

### 3.2 J457 options

Guest framebuffer constraints [V `display_guest.c:12-20`, `VirtualDisplayValidation.h`, `guest_layout.py:50-104`]:
- depth 32
- base and size 16 KiB aligned
- `size == stride*height`
- inside guest RAM
- no overlap with ADT, firmware, boot args, RAM disk (0x860000000) or low-memory backing

| Option | Geometry | Size | Placement | Result on panel | Change cost |
|---|---|---|---|---|---|
| A. keep J313 | 2560x1600, stride 10240 | 0xFA0000 (15.6 MiB) | 0x85f000000 (unchanged) | 16:10 on 16:9: `display_guest_fit` gives **4032x2520 at x=224** (pillarbox) [V arithmetic on `display_guest.c:59-67`] | **zero** |
| **B. recommended first** | **2560x1440, stride 10240** | **0xE10000** (14.1 MiB, 16K-aligned ✓) | 0x85f000000 (fits the old slot) | full screen, scale 1.75 | layout JSON + golden + manifest constants + family PCDs |
| C. native | 4480x2520, **stride 18432** (4608 px; 17920 does not give a 16K-multiple size because 2520·17920 mod 16384 ≠ 0) | **0x2C4C000** (44.3 MiB) | must move: 0x85f000000 + 0x2C4C000 overlaps the RAM disk at 0x860000000. Use e.g. **0x85d000000** (end 0x85FC4C000) | 1:1, no scaling | as B, plus relocation. 2.8x Basic Display blit cost and 2.8x USB stream bandwidth in assisted mode [I] |

The memory cost of every option is negligible against about 6 GiB of guest RAM. The 1 GiB RAM disk and the 1 GiB low-memory alias
dominate (§4). A 30-bpp guest surface is **not** an option without changing SimpleFbDxe (`PixelBitMask`),
`VirtualDisplayValidateGeometry`, `display_guest_validate` and DCP `surface_fmt`. It would also be the first
non-BGRX GOP Windows bootmgr/MSBDD sees here [I]. Rejected.

Recommendation: ship **A** for the very first J457 boot (zero framebuffer delta), then **B** as the J457 default. Keep **C** for
later, when there is a reason to pay for 1:1.

---

## 4. Memory map

### 4.1 Facts

| Item | Value | Source |
|---|---|---|
| DRAM | 8 GiB = 0x200000000 at 0x800000000 | `sysctl hw.memsize` = 8589934592; live ADT `/chosen` `dram-base` = 0x800000000, `dram-size` = 0x200000000 [V] |
| Mu default RAM PCDs | `PcdSystemMemoryBase 0x800000000`, `PcdSystemMemorySize 0x200000000` (patchable) | `T810XFamilyPkg.dsc.inc:3-4` [V]. **Overwritten at runtime** from guest boot_args `phys_base`/`mem_size` (`PrePi/AdtParser.c:35-36`) [V]. No J457 change |
| J313 RAM size in hypervisor | `ram_size = 0x18f708000`, i.e. guest RAM 0x850000000..0x9DF708000 | `hv_launch_golden_j313.c:44, 52` [V]. Platform input `phys_base 0x800000000`, `mem_size 0x1df708000` (`m1n1_windows/tests/hv_autonomous_memory_test.c:11-14`) [V] |
| How guest RAM end is derived | `ram_end = min(layout.ram_end = 0xa00000000, boot_args.phys_base + boot_args.mem_size)` | `hv_autonomous_memory.c:5-22`; call at `hv_autonomous_runtime.c:355-363` [V]. The guest is told `mem_size = ram_end - 0x850000000` (:264-282) [V]. Assisted: `mem_top - phys_base` from live boot_args (`run_uefi.py:164-172`) [V] |
| J457 platform RAM end (macOS 27 iBoot) | the macOS kernel region (`carveout-memory-map` region 24) ends at **0x9D7A24000**; the carve-outs above are DCP, vram, GPU (0x9E6E20000 +0x19000000) and others | live ADT `/chosen/carveout-memory-map` [V] |
| J457 platform RAM end under the 13.5 stub | **unknown, capture-only** | DELTA §4 |

### 4.2 Is `phys_base 0x850000000 / ram_end 0xa00000000` valid on J457?

**Yes, as a layout [V arithmetic].**
- Every fixed region ends by 0x8E0000000:
  - ADT 0x851000000
  - firmware ≤ 0x852EB4000
  - boot args 0x8533e8000
  - framebuffer < 0x860000000
  - RAM disk 0x860000000..0x8A0000000
  - low-memory backing 0x8a0100000..0x8E0000000
- J457's platform RAM end is far above that: 0x9D7A24000 under macOS 27 iBoot [V], and it will be the same order under 13.5 [I].
- `ram_end = 0xa00000000` is only an upper clamp.
- `guest_layout.validate()` checks containment and overlap against `ram_end` (`guest_layout.py:93-101`) [V], so the JSON passes unchanged.
- Guest RAM on J457 ≈ 0x9D7A24000 − 0x850000000 = 0x187A24000 ≈ **6.12 GiB** (J313: 6.24 GiB) [I until captured].
- Of that, 1 GiB is the preloaded RAM-disk carve-out (`PcdPreloadedRamdisk*`). The 1 GiB low-memory window aliases RAM
  that is already counted.

**What is *not* valid on J457:**
1. **Golden `ram_size = 0x18f708000`.** It is matched EXACT in standalone (`hv_launch_j313.c:74, 110`) [V]. Standalone will
   fail at PRE_HV_INIT unless the J457 platform end happens to be 0x9DF708000. Needs the captured value (DELTA §2).
2. **`firmware_base` 0x8510b4000 and `boot_args_base` 0x8533e8000.** They are packed by
   `hv_assisted_layout_compute()` from the **stub** ADT size, TrustCache, Mu FD, SEPFW and preoslog sizes
   (`hv_assisted_layout.c:28-54`). J313 inputs: 0x5c000 / 0x58000 / 0x1d88000 / 0x56c000 / 0x40000
   (`m1n1_windows/tests/hv_assisted_layout_test.c:10-19`) [V]. The standalone path checks them **exactly** against the
   layout (`hv_autonomous_runtime.c:221-227`) [V]. Mu bakes them in as `PcdFdBaseAddress` (FDF :37) and
   `PcdBootArgsPointer` (layout inc :6) [V].
   - SEPFW is board-specific firmware [I], and macOS hides the memory-map values: every `/chosen/memory-map` entry
     reads `<>` in ioreg [V]. These numbers are therefore **J457-capture-only**.
   - The assisted script does **not** check that its computed `bootargs_base` equals the layout's
     (`run_uefi.py:160-176`; only `guest_base == loader` is asserted at :278-279) [V]. A mismatch would hang PrePi
     silently. Add that assert (DELTA §2).
3. **Region the m1n1 heap sits in.** Assisted pins `u.heap_top = 0x850000000` (`run_uefi.py:143-148`) and assumes the
   natural heap top is below it. Capture `u.heap_top` and `u.base` on J457 [I risk].

Robustness alternative (optional, larger delta): give each object a fixed slot instead of packing them. For example:
ADT at +16 MiB with a 1 MiB slot, TC with 1 MiB, FD at a fixed 0x851400000, SEPFW and preoslog after a fixed 32 MiB FD slot.
J457 then stops depending on stub sizes. This needs `hv_assisted_layout.c` **and** the Python `HV.load_raw()` arithmetic
(`run_uefi.py:151-163` mirrors it) to change in lock-step [I].

---

## 5. Ordered implementation plan (smallest compilable increments)

Each step builds and keeps all J313 outputs byte-identical.

1. **Packages, J313 layout** (compiles, not bootable on J457 yet):
   - Create `iMacFamilyPkg` (desktop FADT, family "iMac", FB PCDs = option A).
   - Create `iMac2021TwoPortPkg` as a renamed copy of `AIR/`, with `DSDT` minus `AINP`, COM0 IRQ 605, OEM ID "J457".
   - Copy `J313GuestLayout.dsc.inc` verbatim as `J457GuestLayout.dsc.inc` (provisional).
   - Gate: `stuart_build -c Platform/iMac2021TwoPortPkg/PlatformBuild.py … BLD_*_AIC_BUILD=FALSE`. Then
     `iasl -d` the DSDT.aml: no APPL0001, XHC1 857, COM0 605.
2. **Build-script platform switch:**
   - `build-standalone.sh --platform j313|j457`. It selects the PlatformBuild path, the FD name, the layout JSON, the
     `dist/<platform>` directory and `J457_EFI.fd`.
   - Skip `verify_apple_input_acpi_aml.py` for j457 and add an inverse check (APPL0001 must be absent).
   - J313 default unchanged.
3. **Layout generator per platform:**
   - Add `config/j457-guest-layout.json`, initially equal to J313 apart from an added `"target": "J457"`.
   - Make `generate_guest_layout.py --platform`; it writes the Mu include into the right package.
   - Extend `guest_layout.py` with the J457 validation messages.
4. **SMBIOS PCD plumbing** in `SmbiosInfoDxe` (J313 default output unchanged), then set the iMac strings and chassis 0x0D.
5. **Hypervisor identity and golden for J457** (DELTA §5, increments H1-H3).
6. **Hardware capture on J457** (DELTA §4). Write the captured ADT/TC/SEPFW/preoslog sizes, `mem_size` and heap facts into
   `j457-guest-layout.json`, the FDF base and the golden. Regenerate.
7. **First assisted boot** to the Mu shell from the RAM disk: framebuffer option A, no Windows on disk.
8. **Framebuffer option B** (2560x1440): layout, golden FB size, manifest constant, family PCDs, tests.
9. Standalone image for J457, then Windows.

## 6. Open questions / risks

1. **Stub-dependent sizes** (ADT, TrustCache, SEPFW, preoslog, `mem_size`, iBoot `video`) are unknown until m1n1 runs on J457 [I]. This blocks step 6 and everything after it.
2. **DCP `FMT_BGRA` swap and scaling on J457**, with stub 13.5 DCP firmware and the Parade DP855 TCON, has not been exercised [I]. Fallback: virtual display only (USB stream).
3. **Physical port identity** ("Back-left/right" orientation). Is the DFU port drd0 on J457, as Mu's comment assumes (`AppleUsbTypeCBringupDxe.c:230`)? [I]
4. **SmbiosInfoDxe patch** touches shared silicon code. Keep the default byte-identical for J313.
5. **COM0 IRQ 605** has never been exercised under the vGIC on any board. If Windows ever binds a driver to APPL8900, the route must exist [I].
6. **RAM-disk carve-out.** The 1 GiB `PcdPreloadedRamdisk*` costs real RAM. Consider shrinking it for J457 production profiles [I].
7. **Carve-outs inside the guest range.** Mu at this pin does **not** read `/chosen/carveout-memory-map`. Only cpu-impl-reg
   stacks are reserved (`MemoryInitPeiLib.c:305-320`) [V]. Any stub-iBoot carve-out inside 0x850000000..ram_end would be
   handed to Windows. Check the captured carve-out map [I risk; prior audit text saying Mu reads it is not true at this pin].
