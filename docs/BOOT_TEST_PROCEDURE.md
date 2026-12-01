# BOOT_TEST_PROCEDURE: boot infrastructure + Phase A read-only capture (iMac21,2 / J457)

Written 2026-11-30. **Owner-run.** Nothing in this document has been executed. It was written from read-only research.
Recovery for every step: [RECOVERY.md](RECOVERY.md).

## Scope

This document covers the **next physical stage only**:

1. **Stage 1:** install Apple-authorized boot infrastructure on the iMac's internal SSD:
   - an Asahi "stub" macOS container (macOS 13.5 firmware);
   - m1n1 stage 1, enrolled from 1TR with **Permissive Security for the stub only**;
   - an EFI System Partition (ESP) holding the stock Asahi stage 2 (m1n1 + U-Boot).
2. **Phase A:** a read-only capture over USB from the MacBook Pro (J293). It reads the boot arguments, the Apple Device
   Tree (ADT) and the memory map that iBoot gives m1n1 on this iMac. Our J457 firmware needs these values before it can
   be made bootable (`docs/BUILD_REPORT.md`, "Still not bootable on J457, by design").

**Out of scope. Do not do these in this stage:**
- Phase B (`hv_init`/contract snapshot), any guest launch, or Mu/Windows.
- Installing our `boot.bin` on the ESP.
- Creating Windows partitions or using the Windows USB stick.

Each of those needs its own document and approval.

Labels:
- **[V]** verified from the cited source (file path or URL, read 2026-11-30).
- **[I]** inference or not yet verified on this machine.
- **[C]** sources conflict.

---

## 0. What this stage changes, at a glance

| # | Step | Changes | Reversible? |
|---|---|---|---|
| 1 | Free disk space | Your files (deleted or moved) | Only from your backup |
| 2 | Installer: resize | macOS APFS container `disk0s2` shrinks (data stays) | Yes: `diskutil apfs resizeContainer disk0s2 0` after removal ([RECOVERY §4](RECOVERY.md)) |
| 3 | Installer: install "UEFI environment only" | New 2.5 GB APFS stub container + 500 MB ESP; stub becomes the **default startup disk** (NVRAM `boot-volume`) | Yes: delete both; set macOS as default |
| 4 | 1TR "Finish Installation" | Stub's own LocalPolicy → Permissive; m1n1 stage 1 enrolled as the stub's boot object | Yes: deleting the stub container removes them |
| 5 | Set macOS as default again | NVRAM `boot-volume` | Yes |
| A1 | Rename `m1n1/boot.bin` on the ESP | One file on the stub's ESP | Yes: rename it back |
| A4–A6 | Proxy session + chainload | Target **RAM only**, plus one PMU counter byte (see A5) | Power-off undoes RAM |

**Never touched by this procedure:**
- the macOS LocalPolicy (Full Security);
- macOS SIP;
- the macOS system and data volumes' contents;
- `disk0s1` (`Apple_APFS_ISC`, iSCPreboot);
- `disk0s3` (`Apple_APFS_Recovery`);
- system firmware.

---

## 1. macOS keeps Full Security: claim and evidence

**Claim.** After this stage, *Macintosh HD* still boots with Full Security and SIP on. Only the new stub container is
Permissive.

Evidence:
- [V] Apple: "security policies on a Mac with Apple silicon are for each installed operating system", and multiple
  installs "with different versions and security policies are supported on the same Mac".
  Permissive Security "can be accessed only from command-line tools" in recoveryOS.
  Source: Apple Platform Security, *Startup Disk security policy control*,
  https://support.apple.com/guide/security/startup-disk-security-policy-control-sec7d92dc49f/web
- [V] Each LocalPolicy is stored per volume group in iSCPreboot (`/<volume-group-uuid>/LocalPolicy/…`).
  Source: https://asahilinux.org/docs/fw/boot/
- [V] Asahi: "The SEP maintains a Boot Policy for each APFS container". Also: "We do not - and never will - alter
  the security settings of _any other_ OS volume" (`upstream/asahi-docs/docs/platform/security.md`, "Per-container
  security policies" and "How we uphold this agreement").
- [V] The installer's 1TR script targets only the stub's volume group: `bputil -nc -v "$VGID"` and
  `kmutil configure-boot … -v "$system_dir"`. It prints "The security level of your macOS install will not be
  affected." (`upstream/asahi-installer/src/step2/step2.sh`)
- [V] The paired recoveryOS only allows changes to the container it belongs to
  (`upstream/asahi-docs/docs/platform/security.md`, "Paired recovery").

**Caveats.** "Unaffected" means the macOS *security policy*. Two machine-wide things *do* change:
1. The macOS container gets smaller (step 2).
2. The default startup disk becomes the stub until you reset it (steps 3 and 5).

**Proof on this machine.** Record the macOS policy before step 2 and again after step 5, then compare
(prerequisite P13 and step 6).

The project has never inspected the current macOS policy: `docs/MACHINE_PROFILE.md` §3 says "presumed Full Security".
So the *before* reading is the baseline, not an assumption.

---

## 2. Prerequisites (all must be true before Step 1)

| ID | Prerequisite | How to check (read-only) | Status |
|---|---|---|---|
| P1 | **Time Machine backup** of the iMac to an external disk, completed after the last important change, with test restores of a few files. | Time Machine settings show a "Latest backup" time; open a few files from the backup | **Waived by owner on 2026-12-01** ("Skip the backup"; no Time Machine destination configured). Risk accepted: a failed resize or a DFU restore would lose data. |
| P2 | **No local snapshots** left over when the installer runs. They count as "overhead" and block the resize. The installer warns and points to https://alx.sh/tmcleanup | `tmutil listlocalsnapshots /` (empty on 2026-11-30 [V]) | Re-check right before Step 2 |
| P3 | **Free space in the macOS container** (computed in §2.1) | `diskutil apfs list` → "Capacity Not Allocated" of the container that holds Macintosh HD; `df -h /System/Volumes/Data` | **Met on 2026-12-01**: 57.9 GB free (was ~20 GiB on 2026-11-30) [V diskutil] |
| P4 | **FileVault recovery key** available (written down or in your Apple Account). FileVault stays on. | `fdesetup status` | Owner |
| P5 | **Machine Owner credentials**: an administrator who holds a Secure Token and can unlock the volume. | `sysadminctl -secureTokenStatus <your-short-username>`; `diskutil apfs listUsers /` | Owner |
| P6 | **Apple Account password** for the account that holds **Activation Lock** ("Enabled", MACHINE_PROFILE §3). A DFU *restore* reactivates the Mac against Apple, and you must sign in. | System Settings → Apple Account | Owner |
| P7 | **Stable power**: iMac on mains (a UPS if available); MacBook Pro charged **and** on its charger. Do not interrupt the resize or 1TR steps. | — | Owner |
| P8 | **Internet** on the iMac. The installer downloads itself, `installer_data.json`, and the needed parts of the macOS 13.5 restore image from Apple's CDN. No pending macOS update; do not update macOS during this stage. | System Settings → Software Update shows nothing staged | Owner |
| P9 | **Debug host ready** (§4.1): MacBook Pro M1 running macOS **14 or later** (also required for DFU recovery), Python 3.9+, project tree copied, venv built. | `sw_vers` on the MacBook Pro | Owner (macOS version not yet recorded [I]) |
| P10 | **Ports identified** (§3). | Looking at the back of the iMac plus System Information | Owner |
| P11 | **Rehearsal of Startup Options and Recovery** (no changes). See below the table. | — | Owner |
| P12 | **Windows USB stick unplugged** from the iMac for this whole stage. Otherwise stock U-Boot (step 5) may try to boot `BOOTAA64.EFI` from it, which is confusing but harmless [I]. Also remove any SD card from the hub. Asahi: "A hub with an empty SD-card slot can hard-reset the Mac" (https://asahilinux.org/docs/sw/u-boot/). | — | Owner |
| P13 | **Baseline record**, saved privately (the project repo is public; these outputs contain identifiers). See below the table. | — | Owner |

**P11 rehearsal steps.**
1. Shut down fully and wait 15 s.
2. Press and hold the power button until "Loading startup options" appears.
3. Check that the USB keyboard and mouse on the hub work in the picker.
4. Choose **Options** and log in. This confirms the credentials work in recoveryOS.
5. Choose Apple menu → **Restart**.

**P13 baseline commands.** Save the output privately.
```sh
diskutil list; diskutil apfs list
csrutil status; fdesetup status
sudo bputil -d          # display only; expect "Full Security" for Macintosh HD
```

### 2.1 Free-space arithmetic

Read from `upstream/asahi-installer/src/main.py` [V]. The installer is non-expert by default.

- The macOS container is offered for resize only if its free space is **> 38 GB + 0.5 GB**. `MIN_FREE_OS = 38GB` is
  kept free for macOS upgrades (`can_resize`, `get_min_free_space`).
- The amount you release must be **> 10 GB** (`MIN_INSTALL_FREE`). Otherwise: "That's not enough free space for an OS
  install".
- The "UEFI environment only" profile itself uses 2.5 GB (stub) + 500 MB (ESP). It is not expandable, so the rest of
  the released space stays unallocated (`osinstall.py`, `installer_data.json`).
- Units are decimal GB (`psize`, base 1000).

| Plan | Release now | Free space needed in the macOS container *before* the installer | You must free (vs ≈21.5 GB today) |
|---|---|---|---|
| **B (minimum, recommended for this stage):** boot infrastructure only | ~11–12 GB | **≥ ~50 GB** | ~29 GB |
| A: also reserve Windows space now (80–100 GB) | ~85–105 GB | ≥ ~123–143 GB | ~102–122 GB |

- **Plan B** leaves about 8 GB unallocated after the ESP. When the owner later decides the Windows size, run the
  installer's **Resize** action again and quit without installing. That creates a free extent between macOS and the
  stub [I]. windows-on-m1 says "Do not resize the APFS container separately with Disk Utility or `diskutil`"
  (`~/BootCampBuild/windows-on-m1/documentation/INSTALL.md`, "Safety model"). Using the installer for the second resize
  follows that guidance.
- **Not recommended:** expert mode (`EXPERT=1`). It lowers the macOS free-space floor to 1 GB and lets you pick
  older stub firmware. Low free space breaks macOS updates, and Asahi asks expert users not to file bugs.
- **Space tip [I]:** `~/BootCampBuild` and colima's data disk are large, and builds are not needed during this stage.
  Moving them to an external disk frees space without deleting anything.

**STOP S0:** if P1–P13 are not all satisfied, do not start Step 1.

---

## 3. Cables and ports

### 3.1 Which socket is which

| Fact | Source |
|---|---|
| `usb-drd0` (MMIO 0x382280000) currently carries the **keyboard hub**; `usb-drd1` (0x502280000) carries the **MacBook Pro** | [V] `docs/MACHINE_PROFILE.md` §6 (ioreg, 2026-11-30) |
| Asahi DTS: `typec0` (wired to `dwc3_0` = drd0) is labelled **"USB-C Back-right"**; `typec1` (`dwc3_1` = drd1) is **"Back-left"** | [V] `upstream/linux/arch/arm64/boot/dts/apple/t8103-j457.dts:59-65`, `t8103-jxxx.dtsi:80-91,118-129,151-187` |
| Apple: the DFU port on all 24-inch iMac models is "the rightmost USB-C port when you're facing the back of the Mac" | [V] https://support.apple.com/en-us/120694 |
| Whether "Back-right" in the DTS means *seen from behind* | **[I]**. This decides whether drd0 is also the DFU port |

**Owner check (P10), no tools needed.**
1. Face the back of the iMac. Note which socket the keyboard hub is in right now. That socket is **drd0**.
2. If the hub is in the **rightmost** socket, then drd0 = "Back-right" = Apple's DFU port. That is convenient: the debug
   cable and the DFU cable go in the same socket.
3. Record the result in `docs/MACHINE_PROFILE.md` §6.
4. Optional confirmation: re-plug and run `ioreg -p IOUSB -l -w0 | grep -E '"USB Product Name"|locationID'`. drd0
   devices have locationID 0x00…, drd1 devices 0x01… (MACHINE_PROFILE §6).

### 3.2 Cable plan per phase

| Phase | drd0 socket | drd1 socket | Why |
|---|---|---|---|
| Stage 1 (Steps 1–6) | keyboard hub (as today) | MacBook Pro may stay connected, or be unplugged | Keyboard and mouse needed for the installer, Startup Options and 1TR. The Windows stick stays **unplugged** (P12) |
| Phase A (Steps A2–A8) | **MacBook Pro** (debug host) | **keyboard hub** | Same layout later assisted boots need. Upstream gives drd1 to Windows and deletes the proxy's own controller from the guest ADT (`m1n1_windows/proxyclient/m1n1/hv/__init__.py:2006-2030`; `research/J457_HYPERVISOR_DELTA.md` §3). Phase A itself would work on either port [I: m1n1 brings up every `hpmX` port, `upstream/m1n1/src/usb.c`], but this validates the final layout. The keyboard is still needed to pick the stub in Startup Options |

**Cable:** the verified data-capable USB-C cable (USB 2 link, `MACHINE_PROFILE` / `FEASIBILITY_REPORT`).
- Apple requires a "USB-C cable that supports data and charging" and **not a Thunderbolt 3 cable** for DFU.
- Whether this cable also charges is [I]. An Apple USB-C Charge Cable is the safe choice.
  Source: https://support.apple.com/guide/platform-support/mac-firmware-revive-and-restore-supba4c7d7cc/web

---

## 4. Step-by-step

Every step that changes firmware, boot or disk state has this block:
**What changes · Why necessary · Reversible? · Recovery options · What could go wrong · User interaction required.**

### Step 1: Free space in macOS (owner)

Delete or move your own files until the container has the free space from §2.1 (Plan B: ≥ ~50 GB). Then re-check
P2 (`tmutil listlocalsnapshots /`).

| | |
|---|---|
| **What changes** | Your user files (deleted or moved to external storage). |
| **Why necessary** | The installer refuses to resize unless more than 38 GB stays free for macOS and more than 10 GB is released (§2.1). |
| **Reversible?** | Only from your backup (P1) or wherever you moved the files. |
| **Recovery options** | Time Machine restore of individual files. |
| **What could go wrong** | Deleting something you still need. Time Machine local snapshots holding on to "freed" space. |
| **User interaction** | Finder / Terminal as usual. |

### Step 2: Run the Asahi installer and resize macOS (owner, in macOS)

1. Log in **locally** at the iMac. The installer refuses SSH-only sessions (`main.py`).
2. Open Terminal and run `curl https://alx.sh | sh`. This is the official bootstrap. It downloads the current
   installer to `/tmp/asahi-install` and re-executes it with `sudo` (`upstream/asahi-installer/scripts/bootstrap-prod.sh`).
3. Enter your password for `sudo`.
4. Read the system summary it prints. Check that it shows `j457ap`, chip 0x8103, macOS 27.2.1, and the internal disk.
   **STOP S1** if the device is not J457.
5. Answer **No** to expert mode if asked. The prompt appears only if `EXPERT` is set.
6. At **Choose what to do**, select **Resize an existing partition to make space for a new OS** (`r`). Select the
   container holding **Macintosh HD**. If `r` is not offered, free space is insufficient: back to Step 1.
7. Read the "Total size / Free space / Available space / Overhead / Minimum new size" lines.
   - **STOP S2** if "Overhead" is large (the installer warns above 16 GB). Clean up snapshots per https://alx.sh/tmcleanup.
8. Enter the new **macOS** size so that the space released matches your plan (Plan B: release ~11–12 GB). The
   installer prints "Resizing will free up …" and asks to continue.
9. The system may appear frozen during the resize. **Do not power off.**

| | |
|---|---|
| **What changes** | `diskutil apfs resizeContainer` shrinks the macOS APFS container (`disk0s2`). Free space appears after it. |
| **Why necessary** | The stub container and ESP need unallocated space. Apple Silicon only boots third-party code from an internal APFS stub (research/BOOT_CHAIN_AND_USB.md Q1). |
| **Reversible?** | Yes. After removing the stub and ESP: `diskutil apfs resizeContainer disk0s2 0` ([RECOVERY §4](RECOVERY.md)). |
| **Recovery options** | On failure the installer says to repair from Recovery: `diskutil repairVolume disk0s2`; first unlock FileVault data volumes with `diskutil apfs unlockVolume` (`upstream/asahi-docs/docs/sw/partitioning-cheatsheet.md`). Restore from Time Machine as last resort. |
| **What could go wrong** | Latent APFS corruption makes the resize fail ("Storage system verify or repair failed"). Power loss mid-resize. FileVault: the Asahi docs do not discuss resizing a FileVault container explicitly [I]. Containers are resized, not volumes, and the Asahi installer is commonly run with FileVault on, but this is not verified here. Keep P1. |
| **User interaction** | `sudo` password; typing the size; confirming "Continue?". |

### Step 3: Install "UEFI environment only" into the free space (owner, in macOS)

1. When the installer returns to **Choose what to do**, select **Install an OS into free space** (`f`).
2. At **Choose an OS to install**, select **"UEFI environment only (m1n1 + U-Boot + ESP)"**.
   - Do not pick a Fedora image.
   - "UEFI environment only (previous version, 6.18 DTS)" and "Tethered boot" are expert-only and hidden.
   - Option list verified on 2026-11-30 from
     https://raw.githubusercontent.com/AsahiLinux/asahi-installer-data/prod/data/installer_data.json.
3. When asked for the OS name, enter **`Windows`**. This is the name used by windows-on-m1 `INSTALL.md` and the name
   you will look for in Startup Options.
4. Read the line **`Using macOS 13.5 for OS firmware`**. **STOP S3** if it shows any other version.
   - For J457 the installer can only pick 13.5. The UEFI profile's `supported_fw` is `["13.5","14.8.3"]`, and the
     14.8.3 image is restricted to M3 boards (`main.py` `IPSW_VERSIONS`).
   - Non-expert mode takes the newest allowed entry (`choose_ipsw`).
   - The whole J457 layout capture assumes a **13.5 stub**. The guest layout moves if the stub firmware changes
     (`research/J457_HYPERVISOR_DELTA.md` §7.1), and the proxyclient knows `iBoot-8422.141.2` = V13_5
     (`m1n1_windows/proxyclient/m1n1/proxyutils.py`).
5. Wait while it downloads and installs the stub and creates and fills the ESP.
6. If asked to "Report your install?", answer **No**. This is an optional anonymous statistics upload
   (`src/reporting.py`); declining is the privacy-preserving default.
7. The installer asks for your password again: `bless` sets the new stub as the default boot volume (`main.py`
   `bless()`).
8. Write down the **APFS VGID** and **EFI PARTUUID** it prints, in your private notes (identifiers; not for the public
   repo).
9. Read its final instructions and press Enter. The Mac **shuts down**.

| | |
|---|---|
| **What changes** | (a) New ~2.5 GB APFS container `Windows` (stub macOS 13.5: Preboot with iBoot2 and firmware, paired recoveryOS, near-empty System and Data volumes, APFS "bootable" flag set; `stub.py:290`). (b) New 500 MB FAT32 ESP: stock m1n1 stage 2 + U-Boot, vendor firmware, installer data. (c) NVRAM default boot volume → the stub. (d) The new system volume is hidden from the boot picker's "install" logic until step 2 (`prepare_for_step2`). |
| **Why necessary** | iBoot can only hand off to third-party code through a macOS-shaped container with its own LocalPolicy. The ESP holds the stage 2 that stage 1 chainloads (`chainload=<ESP PARTUUID>;m1n1/boot.bin`, `osinstall.py:187-192`). This is the vehicle windows-on-m1 uses (`INSTALL.md` Stage A). |
| **Reversible?** | Yes: [RECOVERY §4](RECOVERY.md) (delete container, delete ESP, give the space back). Default boot volume: Step 5. |
| **Recovery options** | Startup Options → Macintosh HD → hold Option → **Always Use** ([RECOVERY §1](RECOVERY.md)). Re-run the installer and choose **`p` Repair an incomplete installation** if step 4 is interrupted. |
| **What could go wrong** | Download failure (re-run). An incomplete install leaves a stub that boots into its recoveryOS (harmless; repair with `p`). On macOS 27 the stub might not appear in System Settings → Startup Disk if its bootable flag were missing. Current installers set it; if not, re-run the installer and choose **`7` Fix macOS 27 boot picker compatibility** (`main.py:468-490`, `1156-1158`). |
| **User interaction** | Menu choices; OS name; password for `bless`; Enter to shut down. |

### Step 4: Finish Installation in 1TR (owner, physical)

Follow the installer's printed steps exactly (`main.py` `step2_indirect`; windows-on-m1 `INSTALL.md` Stage B):

1. Wait **25 seconds** after the screen goes dark. The system must be fully off.
2. **Press and hold** the power button **once, without releasing**, until "Loading startup options…" or a spinner
   appears. A tap followed by a press is *not* 1TR. The script detects that and shuts down.
3. Select **`Windows`**, not Macintosh HD and not Options. Its paired recoveryOS starts.
4. If asked to "Select a volume to recover", choose **Macintosh HD**, click Next, and authenticate. This is where
   FileVault and the Machine Owner check happen.
5. The **Asahi Linux installer** window (Finish Installation) appears. It shows "The security level of your macOS
   install will not be affected" and asks for credentials **twice**:
   - `bputil -nc -v <VGID>`: the stub's LocalPolicy becomes Permissive and accepts a custom boot object.
   - `kmutil configure-boot -c boot.bin --raw --entry-point 2048 --lowest-virtual-address 0 -v <stub>`: enrolls
     m1n1 stage 1.
   - Both commands are quoted from `step2.sh` [V]. The exact meaning of the `-n`/`-c` flags is from Apple's `bputil`
     man page and is not re-verified here [I].
6. Do not close the window, power off, or go back to Startup Options while it runs. At "Installation complete! Press
   enter to reboot." press Enter.

| | |
|---|---|
| **What changes** | A new LocalPolicy **for the stub's volume group only** (Permissive; `coih` = hash of m1n1 stage 1), stored in iSCPreboot. The m1n1 stage 1 boot object is enrolled in the stub. `IAPhysicalMedia` is disabled and `SystemVersion.plist` restored on the stub. |
| **Why necessary** | Apple requires a physical-presence 1TR boot plus Machine Owner authentication to enroll a custom boot object (`coih`). There is no other path (Apple Platform Security, *Contents of a LocalPolicy file*: https://support.apple.com/guide/security/contents-a-localpolicy-file-mac-apple-silicon-secc745a0845/web). |
| **Reversible?** | Yes. Deleting the stub container removes its boot object and makes its LocalPolicy unusable ([RECOVERY §4](RECOVERY.md)). Or, in the stub's own 1TR, `csrutil enable` / Full Security removes m1n1. Asahi: choosing Full Security "will uninstall m1n1" (`asahi-docs/docs/sw/m1n1-user-guide.md`). |
| **Recovery options** | If the script says you are not in 1TR or the wrong recoveryOS, it shuts down: repeat Step 4 from 1. If credentials fail, it loops ("Did you mistype your password?"). If the machine shows "macOS needs to be reinstalled" or bootloops: fully shut down and repeat (installer text). If stuck: Startup Options → Macintosh HD, run the installer, choose `p`. |
| **What could go wrong** | Releasing the button too early (not 1TR). Typing the wrong admin user (must be a Machine Owner). Power loss while the policy is written: Startup Options still offers macOS; worst case [RECOVERY §6](RECOVERY.md). Activation Lock is not expected to block 1TR [I]. |
| **User interaction** | **Physical power-button hold**; selecting `Windows`; macOS credentials (up to 3 times in total); Enter to reboot. Keyboard via the hub. |

### Step 5: First boot of the stock UEFI environment (verification only)

After Step 4 the Mac boots the default (the stub) → m1n1 stage 1 → stock stage 2 → **U-Boot**.

- With no boot media attached (P12), U-Boot ends at its prompt or menu. That **proves stage 1 and the boot policy
  work** (windows-on-m1 `INSTALL.md`, "First stock UEFI boot").
- Do not type commands into U-Boot.
- To leave, **hold the power button about 10 s** until the Mac is off.

No state change. **STOP S4** if, instead of U-Boot, you see a recovery or "reinstall macOS" screen. Do not continue to
Phase A; go to [RECOVERY §1–2](RECOVERY.md) and repeat Step 4.

### Step 6: Make macOS the default again and verify (owner)

1. Hold the power button until "Loading startup options" appears.
2. Select **Macintosh HD**, **hold Option**, and click **Always Use**. Alternative: in macOS, System Settings →
   General → Startup Disk → Macintosh HD.
   Source: `asahi-docs/docs/sw/partitioning-cheatsheet.md`; windows-on-m1 `INSTALL.md`.
3. In macOS, verify (read-only) and save privately:
   ```sh
   diskutil list                      # expect: disk0s1 ISC, disk0s2 macOS (smaller), new ~2.5 GB APFS "Container diskN",
                                      #         new ~500 MB "EFI" partition, (free space), disk0s3 Apple_APFS_Recovery
   diskutil apfs list                 # the new container holds "Windows", "Windows - Data", Preboot, Recovery
   csrutil status                     # expect: enabled (unchanged)
   fdesetup status                    # expect: FileVault is On (unchanged)
   sudo bputil -d                     # expect: Macintosh HD still Full Security (compare with P13 baseline)
   ```
4. Optional: run `curl https://alx.sh | sh` and **quit (`q`)** at "Choose what to do". Its listing should show the
   stub with an m1n1 version instead of "incomplete install". The default marker `*` should be on Macintosh HD.
   Quitting changes nothing (`main.py` main loop).
5. Record in your private notes the ESP identifier (`disk0sN`) and the stub container (`diskM`). They can renumber
   after reboots, so always re-check with `diskutil list`.

| | |
|---|---|
| **What changes** | NVRAM default boot volume → Macintosh HD. |
| **Why necessary** | Normal power-on should boot macOS. The stub is chosen deliberately through Startup Options. |
| **Reversible?** | Yes (same action, choosing the other volume). |
| **Recovery options** | If Startup Options will not appear, use the **double-press-and-hold** (fallback recoveryOS) ([RECOVERY §1](RECOVERY.md)). |
| **What could go wrong** | Forgetting this step: every cold boot lands in U-Boot. Annoying, not harmful. |
| **User interaction** | Power-button hold; Option key; mouse click. |

**STOP S5: end of Stage 1.**
- Continue only if `bputil -d` for macOS matches the P13 baseline and macOS boots normally.
- Update `docs/PROJECT_LOG.md` with the outcome. Keep identifiers out: run `scripts/privacy-scan.sh` before any commit.

---

### Phase A: read-only capture

**Goal:** record what iBoot (13.5 stub) gives m1n1 on J457. These values are capture-only in
`research/J457_HYPERVISOR_DELTA.md` §2:
- `boot_args`: `phys_base`, `mem_size`, `top_of_kernel_data`, `devtree`/`devtree_size`, `cmdline` (= boot-args),
  `boot_flags`, `video.{base, display, stride, width, height, depth}` (framebuffer);
- ADT root `target-type` / `target-sub-type`;
- `/chosen` `firmware-version` (stub iBoot2) and `system-firmware-version`, board-id, chip-id, dram-base/size;
- `/chosen/memory-map`: **TrustCache**, **SEPFW**, preoslog, other regions;
- `/chosen/carveout-memory-map`;
- ADT size and SHA-256 (raw and rebuilt);
- reg and interrupts of `usb-drd0/1`, `atc-phy0/1`, `dart-usb0/1`, `uart0`, `disp0`, `dcp`;
- m1n1 base and heap base.

**Hard rules for Phase A.**
- No guest launch: do **not** run `run_uefi.py`, `scripts/run-windows.sh`, `scripts/run-assisted.sh`,
  `proxyclient/tools/run_guest.py`, `linux.py` or any `hv` tool.
- Do not run `scripts/install-esp.sh install`.
- Do not write NVRAM, run `bputil`/`csrutil`/`kmutil`, or partition anything.

#### Step A0: Prepare the debug host (MacBook Pro), no iMac state change

On the **iMac** (macOS):
1. Build the J457 debug profile:
   `source scripts/env.sh && scripts/build-standalone.sh --debug-build --platform j457` in `~/BootCampBuild/windows-on-m1`.
   - Phase A only needs the plain `m1n1.macho`; the release one in `dist/j457/release/` also works [I].
   - Check free space first (project rule: stop below ~10 GB).
2. Package for the MacBook Pro. Same commit, because the proxy ABI is not stable (Asahi `tethered-boot.md`).
   - Copy `m1n1_windows/proxyclient/`, `m1n1_windows/requirements.txt`, `tools/`, `probe.py`, `dist/j457/`,
     `config/` and the capture script (Appendix A) to the `BCSTAGING` stick or over the network.
   - Record `git rev-parse HEAD` for the root (`643ef8ff` at time of writing) and `m1n1_windows` (`6a55d379`).

On the **MacBook Pro**:
```sh
cd ~/wom1                                   # wherever you unpacked it
python3 -m venv proxyenv
proxyenv/bin/pip install -r m1n1_windows/requirements.txt   # construct 2.10.70, pyserial 3.5
ls /dev/cu.usbmodem* 2>/dev/null            # note what exists BEFORE the iMac is connected
```

#### Step A1: Make stage 1 stop in proxy mode (owner, in macOS on the iMac)

Stock stage 1 chainloads `<ESP>/m1n1/boot.bin` (stock m1n1 + U-Boot), and that boots U-Boot without a proxy window.
- If that file is absent, stage 1's `payload_run()` fails and m1n1 falls through to **"Running proxy…"**
  (`upstream/m1n1/src/main.c` `run_actions`; `src/chainload.c` `chainload_load` returns <0) [V source; the installer's
  shipped stage 1 build is assumed to match [I]].
- This is the precondition named in `J457_HYPERVISOR_DELTA.md` §4.

```sh
diskutil list                                   # find the ~500 MB "EFI" partition on disk0 -> disk0sN (exactly ONE EFI-type partition on disk0)
diskutil info disk0sN | grep -E "Type \(Bundle\)|Partition UUID|Disk Size|Volume Name"
                                                # Type msdos, ~500 MB, Partition UUID == EFI PARTUUID noted in Step 3
sudo diskutil mount disk0sN
ESP="$(diskutil info disk0sN | sed -n 's/^ *Mount Point: *//p')"; echo "$ESP"
ls -l "$ESP/m1n1/"                              # expect boot.bin
shasum -a 256 "$ESP/m1n1/boot.bin" | tee ~/Documents/esp-boot.bin.asahi-stock.sha256
cp -p "$ESP/m1n1/boot.bin" ~/Documents/esp-boot.bin.asahi-stock.backup     # private backup copy
sudo mv "$ESP/m1n1/boot.bin" "$ESP/m1n1/boot.bin.asahi-stock"
ls -l "$ESP/m1n1/"
diskutil unmount disk0sN
```

| | |
|---|---|
| **What changes** | One file on the stub's ESP is renamed. Nothing on macOS, nothing in boot policy or NVRAM. |
| **Why necessary** | The stock stage 2 boots U-Boot and never offers the proxy. Without a proxy there is no Phase A. The alternative, the stage-1 "backdoor" proxy (`csrutil disable` + `nvram boot-args=-v` in the **stub's** 1TR, `m1n1-user-guide.md`), changes more boot state and is not needed. |
| **Reversible?** | Yes: Step A9 (rename back; compare SHA-256). |
| **Recovery options** | macOS is unaffected and remains the default. If the stub is selected with the file renamed, it just waits in proxy mode: hold power to turn off. |
| **What could go wrong** | Selecting the wrong partition. Guard: it must be the only `EFI`-type partition on `disk0`, ~500 MB, with the PARTUUID from Step 3; **never** `disk0s1` or `disk0s3`. The ESP is unencrypted FAT32: do not store anything private there. |
| **User interaction** | `sudo` password. |

#### Step A2: Cabling for Phase A

Shut down the iMac. Then:
- MacBook Pro → iMac **drd0** socket (§3.1).
- Keyboard hub → **drd1** socket.
- Windows stick stays unplugged.

#### Step A3: Boot the stub into proxy mode and find the ports

1. On the MacBook Pro, keep a terminal ready.
2. iMac: **hold power** → Startup Options → select **`Windows`** (not the default; selected one time only).
3. The iMac screen shows m1n1 output ending in "Running proxy…".
   - Expected [I]: m1n1 may power-cycle and modeset the internal panel. Upstream handles "Internal display on t8103 …
     with Sequoia SFW" this way when the stub is older than 15 (`upstream/m1n1/src/display.c:661-665`).
4. On the MacBook Pro:
   ```sh
   ls /dev/cu.usbmodem*                         # two new ACM devices should appear
   proxyenv/bin/python tools/proxy_port_roles.py   # prints the proxy path, then the second (vUART) path
   export M1N1DEVICE=/dev/cu.usbmodemXXXX       # the proxy path printed above
   ```

| | |
|---|---|
| **What changes** | Nothing persistent. Choosing a volume once in Startup Options does not change the default. |
| **Why necessary** | Puts m1n1 stage 1 into proxy mode with the stub's iBoot2 (13.5) state. |
| **Reversible?** | Yes: power off. |
| **Recovery options** | No USB devices appear: try the other end of the cable, check P10, re-plug. On macOS hosts the names look like `/dev/cu.usbmodemP_01` (`asahi-docs/docs/sw/tethered-boot-macos-host.md`). If the iMac shows U-Boot instead, A1 did not take effect: boot macOS and re-check the ESP. |
| **What could go wrong** | The MacBook Pro may ask whether to "allow the accessory to connect": allow it. Wrong port: no enumeration. |
| **User interaction** | Power-button hold; selecting `Windows` with the hub keyboard or mouse. |

#### Step A4: Capture #1, stage 1 direct (read-only)

```sh
CAPTURE_LABEL=stage1-direct proxyenv/bin/python capture_j457_phase_a.py \
    ~/j457-capture/facts-stage1-direct.json ~/j457-capture/private
```

- The script (Appendix A) reads `boot_args` and the ADT and writes a facts JSON plus a **private** raw ADT
  (`chmod 600`).
- It deliberately avoids `m1n1.setup`, which also writes the PMU panic counter (see A5).
- If it fails with `Bad Command`, the installer's stage 1 and our proxyclient disagree on the proxy ABI [I]. Skip to
  A5; capture #2 is the authoritative one anyway.

No state change: proxy reads plus a Python-side heap reservation in target RAM.

#### Step A5: Chainload our J457 m1n1 into RAM (volatile)

```sh
proxyenv/bin/python m1n1_windows/proxyclient/tools/chainload.py dist/j457/debug/m1n1.macho   # or dist/j457/release/m1n1.macho
# wait for re-enumeration, then re-run tools/proxy_port_roles.py and update M1N1DEVICE
```

| | |
|---|---|
| **What changes** | Target **RAM only**: our m1n1 replaces stage 1 in memory. Plus one persistent side effect: `chainload.py`, `shell.py`, `reboot.py` and `probe.py` all import `m1n1.setup`, which runs `PMU(u).reset_panic_counter()`. That writes 0 to the primary PMU's boot error counter (`proxyclient/m1n1/setup.py`, `hw/pmu.py`). This is standard m1n1 tooling behaviour, not a disk, NVRAM or boot-policy write. |
| **Why necessary** | The assisted path the project will use later runs on *our* m1n1 after a chainload. Its natural `heap_top`/`u.base` and any chainload-induced ADT differences must be known (`J457_HYPERVISOR_DELTA.md` §4 A3). |
| **Reversible?** | RAM: yes, power off. PMU counter: there is nothing to restore; it only counts failed boots. |
| **Recovery options** | Hold power to turn off; boot macOS. |
| **What could go wrong** | Our m1n1 (pinned `m1n1_windows` fork) has **no firmware-table entry for macOS 27 system firmware** (`mBoot-20457.41.3`; its table ends at 15.0, `m1n1_windows/src/firmware.c:43`). It will report SFW "unknown". Its range checks parse the numbers, so display handling should still pick the power-cycle path [I]. Worst plausible outcome: a black screen or hang in RAM. Power off and you are back. |
| **User interaction** | None on the iMac. |

#### Step A6: Capture #2, chainloaded (read-only, authoritative for assisted mode)

```sh
CAPTURE_LABEL=chainloaded proxyenv/bin/python capture_j457_phase_a.py \
    ~/j457-capture/facts-chainloaded.json ~/j457-capture/private
```

Optional: `proxyenv/bin/python probe.py` (identity print). Note that it **also** resets the PMU counter
(`from m1n1.setup import *`), so it is not strictly read-only as `J457_HYPERVISOR_DELTA.md` A4 states [C].

#### Step A7: Sanity checks on the MacBook Pro (offline)

Expected values. **STOP S6** on any mismatch, and do not continue to Phase B.

| Field | Expected |
|---|---|
| `target-type` | `J457` |
| CPUs | 8 |
| `dram-size` | 8 GiB |
| `firmware-version` | contains `iBoot-8422.141.2` (13.5 stub) |
| `system-firmware-version` | `mBoot-20457.41.3` |
| drd1 | `0x502280000`, IRQ 857 |
| drd0 | `0x382280000`, IRQ 777 |
| uart0 | `0x235200000`, IRQ 605 |

Sources for the expected values: `J457_HYPERVISOR_DELTA.md` §2; `MACHINE_PROFILE.md`.

Compare capture #1 and #2: `devtree_size`, TrustCache size and SEPFW size should be equal [I]. Record any difference.
Note that standalone mode will chainload *from stage 1 to the ESP `boot.bin`*. That is a third path, close to
capture #2 but not identical [I]. The Phase B design must account for it.

#### Step A8: End the session

```sh
proxyenv/bin/python m1n1_windows/proxyclient/tools/reboot.py   # or hold the iMac power button ~10 s
```

Then boot **macOS** normally (it is the default since Step 6). Move the hub back to drd0 if you prefer the everyday
layout.

#### Step A9: Restore the stock stage 2 (owner, in macOS)

Recommended right after Phase A. You may instead leave it renamed until Phase B, because the stub is not the default.

```sh
diskutil list                                    # re-identify the ESP: disk0sN may have changed
sudo diskutil mount disk0sN
ESP="$(diskutil info disk0sN | sed -n 's/^ *Mount Point: *//p')"
sudo mv "$ESP/m1n1/boot.bin.asahi-stock" "$ESP/m1n1/boot.bin"
shasum -a 256 "$ESP/m1n1/boot.bin"               # must equal ~/Documents/esp-boot.bin.asahi-stock.sha256
diskutil unmount disk0sN
```

The block is the same as A1, in reverse. Optional proof: boot `Windows` once and see U-Boot (Step 5).

#### Step A10: Hand-off of results (offline)

- `facts-*.json` contain no serial numbers, ECID, MAC addresses or UUIDs, by construction.
  - Run `scripts/privacy-scan.sh` before committing them, for example under `build-output/m1-j457-capture/`.
  - The raw ADT files in `~/j457-capture/private/` **contain identifiers: never commit, never upload**. Keep them on
    the MacBook Pro and/or the `BCSTAGING` stick.
- Engineering then follows `J457_HYPERVISOR_DELTA.md` §4 A6: compute `firmware_base` and `boot_args_base` and check
  `top_of_kernel_data ≤ 0x860000000`. Write `config/j457-guest-layout.json`.
  - Check the macOS 27 carve-outs inside the guest window (§7.6) against the 13.5 `carveout-memory-map`.

**STOP S7: end of this procedure.**
- Phase B (contract snapshot; it runs `hv_init`) and any guest execution need a new document and explicit owner
  approval.

---

## 5. Things never to do in this stage

- Never use the **Disk Utility app** on these partitions. Use `diskutil` (`partitioning-cheatsheet.md`).
- Never touch `disk0s1` (`Apple_APFS_ISC` / iSCPreboot) or `disk0s3` (`Apple_APFS_Recovery`), never edit iSCPreboot,
  never delete the paired Recovery volumes.
- Never choose "Full Security" when a recoveryOS prompt offers it for the **stub** unless you intend to remove m1n1.
- Never run the installer in expert mode, and never pick stub firmware other than 13.5.
- Never copy J313 artifacts (`dist/j313/…`) or our J457 `boot.bin` to the ESP in this stage.
- Never commit raw ADTs, `bputil -d` output, `nvram -p` output or installer logs to the public repo.

## 6. Risks and contradictions found while writing this

1. **Free space blocks Stage 1 today.** The installer needs > 38.5 GB free *after* reserving at least 10 GB, so about
   50 GB is required. Currently about 21.5 GB (20 GiB) is free [V]. The brief's ~31 GB is out of date.
2. **Installer default boot.** The installer makes the stub the **default** startup disk (`bless`). Step 6 must
   reset it, or every cold boot lands in U-Boot (or, during Phase A, in proxy mode).
3. **Phase A needs an ESP write.** The precondition "ESP has no `m1n1/boot.bin`" in `J457_HYPERVISOR_DELTA.md` §4 is
   a disk change (rename). It is listed here with its block (A1/A9).
4. **`probe.py` is not strictly read-only.** `m1n1.setup` resets the PMU panic counter. `chainload.py`, `shell.py`
   and `reboot.py` do the same. This contradicts `J457_HYPERVISOR_DELTA.md` A4 ("already read-only") [C]. It is
   benign, but documented.
5. **Pinned `m1n1_windows` predates macOS 27 firmware tables.** Upstream m1n1 (5d915bad) knows `mBoot-20457.41.3`;
   the fork does not [V]. Display behaviour under our m1n1 on SFW 27 is unvalidated [I].
6. **Three memory-layout paths.** stage1-direct, chainloaded (assisted) and stage1→ESP (standalone) may differ in heap
   and base. Capture both available paths; the standalone one comes only in a later phase [I].
7. **Physical orientation.** DTS "Back-right" for drd0 vs Apple's "rightmost facing the back" DFU port is [I] until
   P10 is done.
8. **DFU hold time.** [C] `research/BOOT_CHAIN_AND_USB.md` says hold "about 3 s" (older Apple Configurator page).
   Apple's current pages say "up to 10 seconds" until the host shows DFU. RECOVERY.md uses the current Apple text.
9. **FileVault + resize** is not explicitly documented by Asahi [I]. The backup (P1) is the mitigation.
10. **The installer is fetched live** (`alx.sh`, `installer_data.json`). Option names and the firmware choice were
    verified on 2026-11-30 and can change. STOP S3 guards the firmware version.

## 7. Sources

Apple:
- Apple Platform Security, *Startup Disk security policy control*: https://support.apple.com/guide/security/startup-disk-security-policy-control-sec7d92dc49f/web
- Apple Platform Security, *Contents of a LocalPolicy file*: https://support.apple.com/guide/security/contents-a-localpolicy-file-mac-apple-silicon-secc745a0845/web
- Apple Platform Security, *Boot modes*: https://support.apple.com/guide/security/boot-modes-sec10869885b/web
- Apple, *Identify the DFU port on Mac*: https://support.apple.com/en-us/120694
- Apple, *Revive or restore a Mac with Apple silicon*: https://support.apple.com/en-us/108900
- Apple, *Mac firmware revive and restore*: https://support.apple.com/guide/platform-support/mac-firmware-revive-and-restore-supba4c7d7cc/web

Asahi:
- Installer option list: https://raw.githubusercontent.com/AsahiLinux/asahi-installer-data/prod/data/installer_data.json (fetched 2026-11-30)
- Installer source: `upstream/asahi-installer` @ 0259acb (`src/main.py`, `src/osinstall.py`, `src/stub.py`,
  `src/step2/step2.sh`, `src/reporting.py`, `scripts/bootstrap-prod.sh`)
- Docs: `upstream/asahi-docs` @ 91f1406 (`docs/platform/security.md`, `docs/sw/partitioning-cheatsheet.md`,
  `docs/sw/m1n1-user-guide.md`, `docs/sw/tethered-boot.md`, `docs/sw/tethered-boot-macos-host.md`);
  https://asahilinux.org/docs/fw/boot/ ; https://asahilinux.org/docs/sw/u-boot/
- m1n1: `upstream/m1n1` @ 5d915bad (`src/main.c`, `src/payload.c`, `src/chainload.c`, `src/display.c`,
  `src/firmware.c`)
- DTS: `upstream/linux/arch/arm64/boot/dts/apple/t8103-j457.dts`, `t8103-jxxx.dtsi`, `t8103.dtsi`

windows-on-m1 (`~/BootCampBuild/windows-on-m1`, branch `bootcamp/j457` @ 643ef8ff):
- `documentation/INSTALL.md`, `RUN.md`, `DEBUGGING.md`
- `probe.py`, `tools/proxy_port_roles.py`, `run_uefi.py`
- `m1n1_windows/proxyclient/m1n1/{setup.py, proxyutils.py, hw/pmu.py, adt.py}`, `m1n1_windows/src/firmware.c`

Project:
- `docs/MACHINE_PROFILE.md`, `docs/FEASIBILITY_REPORT.md`, `docs/BUILD_REPORT.md`, `docs/USB_PREPARATION_REPORT.md`
- `research/BOOT_CHAIN_AND_USB.md`, `research/J457_HYPERVISOR_DELTA.md`

---

## Appendix A: `capture_j457_phase_a.py` (draft, review before use)

Put this file at the root of the windows-on-m1 copy on the MacBook Pro. It is syntax-checked (`python3 -I -m
py_compile`) but has **never been run against hardware** [I].

```python
#!/usr/bin/env python3
"""Phase A read-only capture for J457 (iMac21,2). DRAFT - review before use.

Run on the debug host (MacBook Pro) from the root of the windows-on-m1 checkout:
  M1N1DEVICE=/dev/cu.usbmodemXXXX CAPTURE_LABEL=stage1-direct \
    proxyenv/bin/python capture_j457_phase_a.py <facts.json> <private-dir>

Reads boot_args and the ADT over the m1n1 proxy. Writes nothing to the target
except what ProxyUtils() itself does (it reserves a heap address range in RAM).
Deliberately does NOT import m1n1.setup, which also clears the PMU panic counter.
facts.json contains no serial numbers, ECID, MAC addresses or UUIDs.
The raw ADT written to <private-dir> DOES contain them: never commit it.
"""
import datetime, hashlib, json, os, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "m1n1_windows" / "proxyclient"))

from m1n1.proxy import M1N1Proxy, UartInterface  # noqa: E402
from m1n1.proxyutils import ProxyUtils, bootstrap_port  # noqa: E402


def conv(v):
    if isinstance(v, bool):
        return v
    if isinstance(v, int):
        return hex(v)
    if isinstance(v, (bytes, bytearray)):
        s = bytes(v)
        if s.endswith(b"\0") and all(32 <= c < 127 for c in s[:-1]):
            return s[:-1].decode("ascii")
        return s.hex() if len(s) <= 64 else f"<{len(s)} bytes>"
    if isinstance(v, dict):
        return {str(k): conv(x) for k, x in v.items() if not str(k).startswith("_")}
    if isinstance(v, (list, tuple)):
        return [conv(x) for x in v]
    return str(v)


def guarded(fn):
    try:
        return conv(fn())
    except Exception as e:  # record, never abort the whole capture
        return f"ERROR: {type(e).__name__}: {e}"


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    facts_path = pathlib.Path(sys.argv[1])
    private_dir = pathlib.Path(sys.argv[2])
    private_dir.mkdir(parents=True, exist_ok=True)

    iface = UartInterface()
    p = M1N1Proxy(iface, debug=False)
    bootstrap_port(iface, p)
    u = ProxyUtils(p)
    ba = u.ba

    f = {"captured_utc": datetime.datetime.now(datetime.timezone.utc).isoformat(),
         "label": os.environ.get("CAPTURE_LABEL", "")}
    f["m1n1_base"] = guarded(lambda: u.base)
    f["proxyutils_heap_base"] = guarded(lambda: u.heap_base)
    f["bootargs_addr"] = guarded(lambda: u.ba_addr)
    f["bootargs_rev"] = guarded(lambda: u.ba_rev)
    f["boot_args"] = {k: guarded(lambda k=k: getattr(ba, k)) for k in (
        "revision", "version", "virt_base", "phys_base", "mem_size",
        "top_of_kernel_data", "machine_type", "devtree", "devtree_size",
        "cmdline", "boot_flags", "mem_size_actual")}
    f["video"] = {k: guarded(lambda k=k: getattr(ba.video, k)) for k in (
        "base", "display", "stride", "width", "height", "depth")}

    adt_base = (ba.devtree - ba.virt_base + ba.phys_base) & 0xffffffffffffffff
    raw = iface.readmem(adt_base, ba.devtree_size)
    f["adt_raw_size"] = hex(len(raw))
    f["adt_raw_sha256"] = hashlib.sha256(raw).hexdigest()
    raw_path = private_dir / f"adt-{f['label'] or 'capture'}.bin"
    raw_path.write_bytes(raw)
    os.chmod(raw_path, 0o600)

    built = u.adt.build()
    f["adt_built_size"] = hex(len(built))
    f["adt_built_sha256"] = hashlib.sha256(built).hexdigest()

    root = u.adt
    f["root"] = {k: guarded(lambda k=k: root.getprop(k)) for k in (
        "target-type", "target-sub-type", "compatible", "model")}
    chosen = u.adt["/chosen"]
    f["chosen"] = {k: guarded(lambda k=k: chosen.getprop(k)) for k in (
        "firmware-version", "system-firmware-version", "board-id", "chip-id",
        "dram-base", "dram-size")}
    f["memory_map"] = guarded(lambda: {k: v for k, v in
                                       u.adt["/chosen/memory-map"]._properties.items()
                                       if k != "name"})
    f["carveout_memory_map"] = guarded(lambda: {k: v for k, v in
                                                u.adt["/chosen/carveout-memory-map"]._properties.items()
                                                if k != "name"})
    f["cpus"] = guarded(lambda: len(list(u.adt["/cpus"])))

    devs = {}
    for path in ("/arm-io/usb-drd0", "/arm-io/usb-drd1", "/arm-io/atc-phy0",
                 "/arm-io/atc-phy1", "/arm-io/dart-usb0", "/arm-io/dart-usb1",
                 "/arm-io/uart0", "/arm-io/disp0", "/arm-io/dcp"):
        def one(path=path):
            n = u.adt[path]
            regs = [n.get_reg(i) for i in range(len(n.reg))] if n.getprop("reg") else []
            return {"reg": regs, "interrupts": n.getprop("interrupts")}
        devs[path] = guarded(one)
    f["devices"] = devs

    facts_path.write_text(json.dumps(f, indent=2, sort_keys=True) + "\n")
    print(json.dumps(f, indent=2, sort_keys=True))
    print(f"\nfacts -> {facts_path}\nraw ADT (PRIVATE) -> {raw_path}")


if __name__ == "__main__":
    main()
```

Review notes:
- `ProxyUtils()` calls `heapblock_alloc(0)` on the target. That only queries the heap top.
- The rest is `readmem` and local parsing.
- The `/chosen` fields chosen here exclude serial numbers. `model` is the public marketing model string.
- If engineering instead writes `tools/capture_launch_facts.py` (`J457_HYPERVISOR_DELTA.md` §4 A5), it must keep
  these same three properties: no `m1n1.setup`, a private raw ADT, and no identifiers in the facts file.
