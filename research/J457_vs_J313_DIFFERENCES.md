# J457 (iMac 24" 2-port, M1) vs J313 (MacBook Air M1): what differs

**Why J313 matters:** it is the M1 machine with the most community work, and much existing Windows-on-M1 research assumes a MacBook. Both boards share `t8103.dtsi` and `t8103-jxxx.dtsi`, so every difference lives in the per-board `.dts` plus a few drivers.

Legend:
- **[V]** = verified, with a source cited
- **[I]** = inference

Pinned sources:
- AsahiLinux/linux `201be96df5654336bdcbe1da2103f193d7a0b940`
- AsahiLinux/m1n1 `5d915bad073d11bac9b349a1796155b35ddaf4a5`
- AsahiLinux/docs `91f1406b16b0cd0d2ff9c08d9f3cabc041b33e47`
- speakersafetyd `a87e6da5627150edd3ac45c622739c5998ebc3a1`

Files compared:
- `upstream/linux/arch/arm64/boot/dts/apple/t8103-j457.dts` (152 lines)
- `t8103-j313.dts` (195 lines)
- shared `t8103-jxxx.dtsi` (307 lines)

## 1. Side-by-side

| Area | J313 MacBook Air | J457 iMac 2-port | Source [V] | Windows consequence [I] |
|---|---|---|---|---|
| Top-level compatible / chassis | `apple,j313`, `laptop` | `apple,j457`, `all-in-one` | j313:17-19; j457:16-18 | SMBIOS/ACPI chassis type: desktop. No lid or battery ACPI devices |
| Internal panel | `apple,panel-j313`, 286x179 mm, 420 nits | `apple,panel-j457`, **522x294 mm, 525 nits** | j313:38-45; j457:25-32 | Same DCP path. Larger 4480x2520 framebuffer means more FB memory and different GOP mode |
| Panel bridge | eDP panel, no TCON chip in DT | **Parade DP855A DisplayPort TCON** on the display board (ADT `parade,DP855`). No Linux node | iFixit guide 142907 step 8; no `dp855` hits in linux/m1n1 | Owned by DCP firmware. No Windows driver needed |
| Backlight | via DCP (`dcp_backlight.c`). `fpwm1` is used for the **keyboard** backlight LED | via DCP only. **No fpwm/LED node** | j313:25-36, 60-62; j457 (absent) | Brightness requires a DCP driver in both cases. No keyboard-backlight driver on iMac |
| Keyboard / trackpad | **SPI HID** on spi3 (`apple,spi-hid-transport`, CS delays, spien GPIO AP 195, IRQ NUB 13) | **none**. External Magic Keyboard/Trackpad over BT or USB | j313:76-95; j457 (absent) | iMac needs **no SPI-HID driver**, but input during install depends on **USB** (or BT, which is much harder). A wired USB keyboard is mandatory for bring-up |
| Battery / power | battery + charger via SMC (`hwmon-laptop.dtsi`: TB0T, TCHP, SBAV, PHPC, TW0P) | **no battery**, AC only. Only `hwmon-common` keys (PSTR, PDTR, PMVR, TH0x, VD0R, ID0R) | j313:190; t8103.dtsi:2016 (`hwmon-common.dtsi`) | No ACPI battery or Control Method Battery work needed. Simpler power policy |
| Lid / sleep trigger | lid switch (SMC) | none | [I] from chassis; SMC `macsmc-input` | Sleep is button/OS-initiated only |
| Fans | fanless (no fan hwmon) | **has a fan** (TI DRV10975 BLDC driver on iFixit). DT exposes **no fan hwmon**. SMC controls it autonomously | j457 (no `hwmon-fan*.dtsi` include); iFixit step 11 | No fan driver needed for safety. SMC firmware runs the thermal loop [I]. Optional SMC sensor driver |
| Speakers | **2x TI TAS5770L** on i2c1 (0x31) and i2c3 (0x34), shutdown GPIO AP 181, IRQ AP 182, I/V-sense slots. macaudio cfg `enable=true`, `SPKR_1W`, stereo, gain 10 | **4x Analog Devices SSM3515** ("2x 1W+1T"). **Not declared in DT.** macaudio cfg `enable=false`, gain 9 "TODO". **No V/I sense** | j313:97-120, 159-176; macaudio.c:1555-1557, 1579-1581, 1613-1633 | J313 speaker protection can be closed-loop (IV sense). J457 can only use an open-loop thermal model (speakersafetyd j457.conf "NO VISENSE! TODO"). **Ship J457 with speakers disabled first** |
| Speaker safety config | `speakersafetyd/conf/apple/j313.conf`: visense_pcm=2, 4 channels, real VSENSE/ISENSE controls | `j457.conf`: 8 channels, 4 speakers in 2 groups (woofer z=7.0 Ω, tweeter z=5.5 Ω), all sense entries `# TODO` | speakersafetyd conf/apple | Any Windows APO limiter must reproduce at least the j457.conf thermal parameters |
| DSP/FIR profiles | `asahi-audio/firs/j313` exists | **none for j45x** | asahi-audio `firs/` listing | No tuned EQ available |
| Headphone jack codec | CS42L83 on **i2c3** @0x48 | CS42L83 on **i2c1** @0x48 (same reset NUB 11, IRQ AP 183) | j313:122-131; j457:87-98 | Same codec driver, different SPB bus in ACPI |
| Microphones | AOP PDM mics with beamforming (feature page: linux-asahi) | AOP mics with `apple,no-beamforming`. Driver returns -ENODEV unless `mic_check_123` (feature page: **WIP**) | j313:154-157; j457:120-124; aop_audio.rs:989-992; m1.md:83 | iMac mic support is less mature on Linux too |
| WiFi/BT module | BCM4378, board-type `apple,shikoku` | BCM4378, board-type **`apple,santorini`** | j313:52-58; j457:47-53 | Different firmware/NVRAM/CLM files (`brcmfmac4378b?-pcie.apple,santorini-*`) |
| PCIe topology | port00 = WiFi/BT only. port01/02 disabled (inherited `status="disabled"`) | port00 = WiFi/BT. **port01 disabled** (iommu-map rewritten). **port02 = BCM57762 Ethernet** (bus 2) + `pcie0_dart_2` enabled | jxxx:284-301; j457:39-45, 73-85; t8103.dtsi:1960-2010 | iMac needs a PERST/link sequence for a second port, and an Ethernet driver (tg3 → NDIS, no ARM64 vendor driver found) |
| Ethernet | none | 1 GbE BCM57762 (ADT `lan0` placeholder). Asahi feature table: 5.17 | m1.md:81; j457:73-85 | Unit-specific: verify the device enumerates on our machine (Ethernet-in-brick was optional on 2-port) [I] |
| USB-C ports | 2x TB/USB4 (`Left-back`, `Left-front`), CD321x @0x38/0x3f | 2x TB/USB4 (`Back-right`, `Back-left`), same CD321x @0x38/0x3f. **No hpm2/hpm3, no ASM3142** (those are J456-only) | j313:68-74; j457:59-65; j456.dts diff | Identical USB stack to J313. Port labels only |
| Camera / ISP | `isp-imx248.dtsi`, `apple,platform-id = <1>` (720p) | **`isp-imx364.dtsi`**, `apple,platform-id = <2>` (1080p) | j313:191-195; j457:148-152 | Different sensor setfiles (`0x364` → `8720_01XX`/`8723_01XX`) |
| GPU | default `apple,perf-base-pstate = <1>` (t8103.dtsi). 7- or 8-core by SKU | override **`perf-base-pstate = <3>`**. 7 cores [M] | j457:144-146; t8103.dtsi:~495 | Only relevant to a future GPU driver's DVFS table |
| SEP alias | `aliases { sep = &sep; }` | sep enabled but no alias | j313:21-23; j457:116-118 | Not needed |
| Keyboard backlight | `pwm-leds` on fpwm1 | none | j313:25-36 | |
| NFC | absent [I] | NXP SN210V present (iFixit step 4), unused | iFixit | Ignore |

## 2. Things that are the *same* (so J313 research transfers directly)
**[V]** Every node in `t8103.dtsi` + `t8103-jxxx.dtsi` is shared:
- AIC, DARTs, ANS NVMe/SART, PCIe root complex, DCP + dcpext + display-crossbar, AGX, MCA/ADMAC/NCO, AOP, SMC, SPMI, PMGR, pinctrl, I2C0 hpm0/hpm1, DWC3 x2, ATC PHY x2, USB4 ACIO/NHI x2
- UART serial0/serial2, NVRAM NOR on spi1, `nco_clkref` = 900 MHz

**So all of these carry over unchanged:** the core Windows enablement (the EL2 GIC shim, PSCI, the ANS Storport miniport, PCIe bring-up for port00, the USB host path and DCP framebuffer handling).

## 3. Machine-specific bring-up notes for J457 (inference)
1. **Input during Windows Setup** must come from USB: there is no built-in keyboard. USB host mode with the ATC PHY + CD3217 handling is therefore on the **critical path** for J457, earlier than it would be on J313. Alternatives: an unattended install (autounattend.xml), or a USB keyboard enumerated by firmware-configured xHCI.
2. **No battery or lid** makes ACPI power simpler. But shutdown and reboot still need SMC/PMU (or the WDT) via the EL2 shim / UEFI ResetSystem.
3. **Audio:** target the jack (CS42L83 on i2c1) first. Keep the SSM3515 speakers muted until there is a validated open-loop thermal limiter. Even Asahi has not enabled them.
4. **Networking:** BCM57762 Ethernet is the most realistic onboard network for Windows: a tg3-derived NDIS miniport is far smaller than a WDI driver for BCM4378. Confirm the PHY is populated or used on our unit first. Otherwise use a USB-C Ethernet adapter.
5. **Display:** reuse the iBoot/m1n1 internal-panel framebuffer (4.5K, 30-bit). There is no HDMI on J457, so any external monitor needs dcpext + DP-alt/USB4, which is unsupported even on Linux (feature page "DP Alt Mode: WIP").
