# RECOVERY: undoing each stage, and what to do if the iMac won't boot (iMac21,2 / J457)

Written 2026-11-30 as the companion to [BOOT_TEST_PROCEDURE.md](BOOT_TEST_PROCEDURE.md). Nothing in this file has been
executed on the iMac. Every command is for the owner to run, after re-checking identifiers.

Labels:
- **[V]** verified from the cited source.
- **[I]** inference or not yet verified on this machine.
- **[C]** sources conflict.

> **Golden rules**
> 1. **Back up first.** Have a current Time Machine backup, your FileVault recovery key and your Apple Account
>    password (Activation Lock is on).
> 2. **Never touch** these: `disk0s1` (`Apple_APFS_ISC`, holds iSCPreboot and every LocalPolicy), `disk0s3`
>    (`Apple_APFS_Recovery`, System Recovery), the `Recovery`/`Preboot` volumes inside the macOS container, and
>    anything under `/System/Volumes/iSCPreboot`. Asahi: deleting `Apple_APFS_Recovery` means "macOS upgrades will
>    cease to work" and further trouble "require[s] a factory restore and complete wipe"
>    (`upstream/asahi-docs/docs/sw/partitioning-cheatsheet.md`).
> 3. **Identifiers are not stable.** `disk0sN` numbers "can all be renumbered on reboot" (same source). Re-run
>    `diskutil list` immediately before every destructive command and check **type, size and name**.
> 4. **Use `diskutil` in Terminal, not the Disk Utility app**, for anything involving the stub or the ESP (same source).
> 5. **Least destructive first.** Change the startup disk → restore one file → delete the stub → DFU revive → DFU
>    restore (erases everything).

---

## 0. Symptom → section

| Symptom | Go to |
|---|---|
| Power-on lands in U-Boot, m1n1 proxy, or a black screen instead of macOS | §1 |
| Want to undo Phase A (ESP `boot.bin` renamed) | §2 |
| Stub stuck "incomplete", or the stub's recoveryOS loops | §3 |
| Want to remove the boot infrastructure completely | §4 |
| Want to confirm, or put back, macOS Full Security | §5 |
| Startup Options won't appear, macOS won't start, or the screen stays dark | §6 |
| DFU revive or restore with the MacBook Pro | §7 |
| Data-safety notes | §8 |

---

## 1. Return to macOS as the startup disk

**From Startup Options (works even if the default OS is broken):**
1. Shut down. If the Mac is stuck, hold the power button about 10 s until it is off.
2. Wait about 10–15 s, then **press and hold** the power button until "Loading startup options" appears.
3. Select **Macintosh HD**.
   - To boot it once, click Continue.
   - To make it the default, **hold Option** so the button changes to **Always Use**, then click it.

**From macOS:** System Settings → General → Startup Disk → Macintosh HD.

**If Startup Options will not appear:**
- Use the **double-press-and-hold**: press, release, then press and hold. This starts the *fallback* (System)
  recoveryOS (Apple boot modes, https://support.apple.com/guide/security/boot-modes-sec10869885b/web; Asahi
  partitioning cheatsheet).
- From there use  → Startup Disk.
- Asahi notes that if a boot loop prevents a clean power-off, you should "count three seconds from the point where the
  Apple logo disappears during a loop cycle, then do the double tap" (cheatsheet).

| | |
|---|---|
| **What changes** | NVRAM default boot volume only. |
| **Reversible?** | Yes. |
| **What could go wrong** | Nothing persistent. If "Always Use" is not offered, you were not holding Option. |
| **User interaction** | Power-button hold; Option key; mouse or keyboard on the hub. |

---

## 2. Undo Phase A: restore the stock stage 2 on the ESP

Phase A renamed `<ESP>/m1n1/boot.bin` → `boot.bin.asahi-stock` (BOOT_TEST_PROCEDURE A1). To undo, in macOS:

```sh
diskutil list                                     # find the ONE partition of TYPE "EFI" on disk0, ~500 MB → disk0sN
diskutil info disk0sN | grep -E "Type \(Bundle\)|Partition UUID|Disk Size"   # msdos, ~500 MB, PARTUUID = the one noted at install
sudo diskutil mount disk0sN
ESP="$(diskutil info disk0sN | sed -n 's/^ *Mount Point: *//p')"
ls -l "$ESP/m1n1/"
sudo mv "$ESP/m1n1/boot.bin.asahi-stock" "$ESP/m1n1/boot.bin"
shasum -a 256 "$ESP/m1n1/boot.bin"                # must match ~/Documents/esp-boot.bin.asahi-stock.sha256
diskutil unmount disk0sN
```

**If the renamed file is lost:**
- Copy back the private backup `~/Documents/esp-boot.bin.asahi-stock.backup` as `boot.bin`, and check the hash.
- If that backup is gone too, re-run the Asahi installer and use **`m` Upgrade m1n1** or **`p` Repair** [I: these
  rebuild stage 1. They do not necessarily rewrite stage 2]. Otherwise remove and re-create the stub (§4, then
  BOOT_TEST_PROCEDURE Stage 1).

A missing `boot.bin` is **not dangerous**. Stage 1 then just waits in proxy mode (`upstream/m1n1/src/main.c`
`run_actions`), and macOS boots normally.

**Future stages (not now):** if this project's `boot.bin` is ever installed with windows-on-m1's
`scripts/install-esp.sh`, use `sudo scripts/install-esp.sh restore --disk disk0sN`. That script keeps the original at
`/var/backups/m1n1-windows/<disk>.boot.bin.original` (windows-on-m1 `documentation/INSTALL.md` §3, "Recovery").

---

## 3. Stub incomplete, or the 1TR step failed

The installer's own guidance (`upstream/asahi-installer/src/main.py` `step2_indirect`):
- "If you end up in a bootloop or get a message telling you that macOS needs to be reinstalled", you did not follow
  the 1TR steps.
- "Fully shut down your system without doing anything, and try again".
- Or boot macOS (§1), run `curl https://alx.sh | sh` again, and choose **`p` Repair an incomplete installation**.

If the stub does not appear in Startup Disk on macOS 27:
- Run the installer and choose **`7` Fix macOS 27 boot picker compatibility**. This sets the APFS "bootable" flag on
  the stub's system volume (`main.py:468-490`).
- Then reboot, because System Settings caches the state.

**Remove m1n1 stage 1 but keep the stub.** This is rarely useful; prefer §4.
- Boot the **stub's** 1TR: hold power → select `Windows` → Options/Utilities → Terminal.
- There, `csrutil enable`, or a Full Security change *for the stub*, removes m1n1. Asahi: choosing Full Security
  "will uninstall m1n1" (`asahi-docs/docs/sw/m1n1-user-guide.md`).
- This changes only the stub's policy.

---

## 4. Remove the stub container and ESP completely, and give the space back to macOS

Use this when abandoning the project or starting over.
- It removes the stub macOS 13.5 container (including its paired recoveryOS and m1n1 stage 1) and the ESP.
- It does **not** touch macOS, its data or its security policy.
- No firmware is changed.

### 4.1 Before you start

1. Boot **macOS** and make it the default (§1). Asahi: "If you are deleting Asahi Linux, you will have to set macOS
   as the default boot OS again" (cheatsheet).
2. Have a Time Machine backup. The final resize touches the macOS container.
3. Save `diskutil list` and `diskutil apfs list` output privately.

### 4.2 Identify exactly what to delete

Run `diskutil list` and `diskutil apfs list`. You must find **exactly** these:

| Object | How to recognise it | Example identifier (yours will differ) |
|---|---|---|
| **Stub APFS container** | `Apple_APFS` partition of ~2.5 GB on `disk0`, shown as "Container diskM". Its synthesized disk holds `Windows`, `Windows - Data`, `Preboot`, `Recovery` (about 1–2 GB). The OS name is what you typed at install. | `disk0s4` ↔ `disk4` |
| **Stub ESP** | Partition of TYPE `EFI` on `disk0`, ~500 MB, name like `EFI - Windo…`. Its Partition UUID equals the "EFI PARTUUID" the installer printed. There is **only one** EFI-type partition on this internal disk; stock Apple Silicon disks have none (`docs/MACHINE_PROFILE.md` §4: s1 ISC, s2 APFS, s3 Recovery). | `disk0s5` |

**Never select** any of these:
- `disk0s1` (`Apple_APFS_ISC`, 524 MB);
- `disk0s3` (`Apple_APFS_Recovery`, 5.4 GB);
- the macOS container (`Apple_APFS`, ~200+ GB, holds `Macintosh HD` + `Data`; currently `disk0s2` ↔ `disk3`);
- any external disk (e.g. the Samsung `WININSTALL`/`BCSTAGING` stick). Eject it first.

**STOP** if:
- you see more than one ~2.5 GB container or more than one EFI partition and cannot tell which is which;
- or the container you selected holds a volume called `Macintosh HD` or `Data`.

### 4.3 Delete (exact verbs; substitute your verified identifiers)

The placeholders below are deliberate: pasted unedited, the commands fail instead of touching a disk. Never reuse
identifiers from this document or from an earlier session. They change between boots and plug-ins (on 2026-11-30
`disk4` was the external USB stick).

```sh
# 1) Stub APFS container: by synthesized disk OR by physical partition (equivalent forms)
diskutil apfs deleteContainer <STUB_CONTAINER>   # e.g. the 2.5 GB stub's disk0sN or its synthesized diskM, verified in 4.2

diskutil list                                # re-check: numbers may have shifted!

# 2) The ESP: "format it as free space" is diskutil's partition-delete verb for non-APFS partitions
diskutil eraseVolume free free <STUB_ESP>        # the single ~500 MB EFI-type partition on disk0, verified in 4.2

diskutil list                                # expect: disk0s1 ISC, disk0s2 macOS, (free space), disk0s3 Recovery
```

Both verbs are quoted from `upstream/asahi-docs/docs/sw/partitioning-cheatsheet.md` ("Deleting APFS containers",
"Deleting other partitions") [V].

- `deleteContainer` may ask for confirmation or for `sudo`, depending on the macOS version [I].
- If it refuses because the container is in use or is the boot target, re-check §4.1 step 1.
- Later stages may add Windows partitions (MSR, Windows ESP, NTFS). If they exist, delete each the same way with
  `diskutil eraseVolume free free <id>` **after** identifying them by type and size. Never use DiskPart `clean`
  (windows-on-m1 `INSTALL.md`, "Safety model").

### 4.4 Give the space back to macOS

```sh
diskutil apfs resizeContainer disk0s2 0      # or the synthesized form: diskutil apfs resizeContainer disk3 0
diskutil list                                # expect no free space left between disk0s2 and disk0s3
```

- `0` means "grow to fill the free space after the partition" (cheatsheet).
- This only works if the free space is **directly after** `disk0s2`. That is the case when the stub and ESP were the
  only things after macOS [I].
- Terminal may appear frozen for a few minutes. Do not power off.
- **"Storage system verify or repair failed"**: boot recoveryOS (hold power → Options). Unlock the FileVault data
  volume (`diskutil apfs unlockVolume <dataVolume>`; find it with `diskutil apfs list`, "FileVault: Yes (locked)").
  Then run `diskutil repairVolume disk0s2` and retry the resize (cheatsheet).

### 4.5 What happens to the stub's LocalPolicy

- The stub's LocalPolicy lives in iSCPreboot, keyed by the stub's volume-group UUID
  (https://asahilinux.org/docs/fw/boot/).
- Once the container is deleted, nothing can boot with that policy. The macOS policy is a separate entry and is
  unchanged.
- **Do not try to clean iSCPreboot by hand** [I: whether macOS garbage-collects the orphaned entry is not verified; it
  is harmless either way].

| | |
|---|---|
| **What changes** | GPT: two partitions removed; macOS container grown. |
| **Reversible?** | Re-install via BOOT_TEST_PROCEDURE Stage 1. Anything stored only on the ESP is lost: ESP contents are not covered by Time Machine. |
| **What could go wrong** | Wrong identifier: catastrophic if it is macOS, ISC or Recovery. Guard with §4.2. The resize fails on APFS corruption (repair as above). |
| **User interaction** | Typing commands; `sudo` password if requested. |

---

## 5. Restore or verify the macOS boot policy

- **This project never changes the macOS policy** (BOOT_TEST_PROCEDURE §1). Verification is read-only: in macOS,
  `sudo bputil -d`, then compare with the baseline saved at prerequisite P13.
- **If macOS security was ever lowered** (not part of any project step):
  1. Hold power → **Options** (macOS's paired recoveryOS = 1TR) → log in.
  2. Utilities → **Startup Security Utility** → select Macintosh HD → **Full Security** → authenticate.
  3. Re-enable SIP if it was disabled: Terminal `csrutil enable`, then reboot.
  4. Apple: lowering to Permissive requires command-line tools in recoveryOS; raising back is done from Startup
     Security Utility (https://support.apple.com/guide/security/startup-disk-security-policy-control-sec7d92dc49f/web).
- **Do not** select the stub (`Windows`) in Startup Security Utility and set Full Security unless you mean to
  uninstall m1n1 (§3).

---

## 6. The iMac won't boot: escalation ladder

Work top to bottom. Stop at the first step that works.

| # | Situation | Action | Data |
|---|---|---|---|
| 1 | Hung in U-Boot, m1n1, a black screen or a loop | Hold power about 10 s (off). Then hold power → Startup Options → Macintosh HD (§1). | Safe |
| 2 | Startup Options won't appear | **Double-press-and-hold** → fallback recoveryOS → Startup Disk → Macintosh HD (§1). | Safe |
| 3 | macOS itself fails to start | Hold power → **Options** → recoveryOS: Disk Utility **First Aid** on Macintosh HD (unlock with your password); then **Reinstall macOS**. This reinstalls the OS and keeps user data, but needs internet. | Keeps data [Apple standard behaviour, I] |
| 4 | No recoveryOS reachable, or "failed to find SFR recovery", or Apple logo loops even with the double-press | **DFU Revive** from the MacBook Pro (§7). Revive "doesn't erase your Mac" (https://support.apple.com/en-us/108900). | Keeps data |
| 5 | Revive fails | **DFU Restore** (§7). It erases the internal SSD (macOS, stub, ESP, all data). Then activate with the Apple Account (Activation Lock), and restore from Time Machine with Migration Assistant. | **Erases everything** |

Asahi: "Apple Silicon machines cannot be bricked, but they can be rendered unbootable if you break your System
Recovery", and DFU from another Mac fixes it (cheatsheet). Third-party alternative without a Mac: `idevicerestore`
(same source). Not needed here because the MacBook Pro is available.

---

## 7. DFU revive or restore with the MacBook Pro (J293) as host

### 7.1 Requirements

All [V] from https://support.apple.com/en-us/108900 and
https://support.apple.com/guide/platform-support/mac-firmware-revive-and-restore-supba4c7d7cc/web.

- **Host:** a Mac running **macOS 14 or later** (MacBook Pro M1 qualifies if updated; record its version at P9 [I]).
  It needs internet and about 60 GB of free storage. A proxy or firewall must allow 17.0.0.0/8; turn off VPN or
  security software if needed. If prompted, update the host's macOS.
- **Tool:** Finder (Apple's current revive/restore page) or **Apple Configurator** (Mac App Store), with menu items
  **Actions → Advanced → Revive Device** and **Actions → Restore**.
- **Cable:** USB-C to USB-C "that supports data and charging". **Not a Thunderbolt 3 cable.** Apple's example is the
  Apple USB-C Charge Cable. The project's verified USB 2 data cable *probably* qualifies [I]. Have an Apple charge
  cable as backup.
- **Both Macs on power.** On the iMac, **disconnect everything else from its USB-C ports** (hub, stick).

### 7.2 Port on the iMac

- Apple: **"The rightmost USB-C port when you're facing the back of the Mac"**, for all 24-inch iMac models
  (https://support.apple.com/en-us/120694) [V].
- Per BOOT_TEST_PROCEDURE §3.1 this is *probably* the `usb-drd0` socket, Asahi's "USB-C Back-right" [I until the
  owner confirms].
- Connect the other end to any USB-C port on the MacBook Pro.

### 7.3 Key sequence for the iMac (desktop Mac)

Steps [V] from Apple's platform-support guide and 108900:
1. Connect the cable: MacBook Pro ↔ iMac's DFU port. Nothing else on the iMac's USB.
2. **Unplug the iMac's power cord.**
3. **Press and hold the iMac's power button.**
4. **While still holding it, plug the power cord back in.**
5. **Keep holding for up to 10 seconds**, until the host shows the Mac in DFU mode. Finder shows a DFU window;
   Apple Configurator shows a DFU icon.
6. If the host asks to allow the accessory to connect, release the button and click **Allow**.
7. If DFU does not appear: disconnect the cable, unplug power, and try again. Try a different cable connected directly
   between the two Macs.
8. In Finder, make sure Finder Settings → Sidebar → "CDs, DVDs, and iOS Devices" is enabled.

**[C] Hold time.** `research/BOOT_CHAIN_AND_USB.md` (from an older Apple Configurator page) says "keep holding about 3 s".
Apple's current pages say "for up to 10 seconds, until the host Mac shows a DFU window". Follow the current text:
release once DFU is shown.

### 7.4 Revive first, restore only if needed

| Action | Finder | Apple Configurator | Effect |
|---|---|---|---|
| **Revive** | DFU window → **Revive Mac** → Continue | Select the Mac → **Actions → Advanced → Revive Device** → confirm | Reinstalls firmware and recoveryOS. **Doesn't erase the Mac.** Afterwards the Mac restarts. If it is off, press power. You may be asked to select Macintosh HD and sign in, and to pick the startup disk in Startup Options. |
| **Restore** | DFU window → **Restore Mac** → **Restore and Update** | Select the Mac → **Actions → Restore** → confirm | **Erases all internal data** and returns the Mac to factory settings: macOS, stub, ESP, everything. Then Setup Assistant asks for Wi-Fi and the **previous Apple Account** (Activation Lock). Restore your data from Time Machine. |

Keep the host awake until the progress bar completes. Source for the whole table: https://support.apple.com/en-us/108900
and the platform-support guide [V].

**After a revive:**
- Expect the stub (`Windows`) to still exist [I].
- Set macOS as default again (§1), then decide whether to remove the stub (§4).

**After a restore:**
- The disk layout is factory again: no stub, no ESP.
- The m1n1 install would have to be redone from Stage 1.

---

## 8. Data-safety notes

- **Backups:** Time Machine does not back up the stub, the ESP, or partitions macOS cannot mount. Keep build artifacts
  and captures in the project tree or on `BCSTAGING`, and their SHA-256 sums alongside.
- **FileVault:**
  - It protects only the macOS data volume.
  - The stub's volumes and the ESP are **not** FileVault-protected. The ESP is plain FAT32, readable by anyone with
    physical access or by any OS that boots.
  - Never put passwords, keys or personal files on the ESP or the USB stick.
  - Keep the FileVault recovery key outside the Mac.
- **Activation Lock:** without the Apple Account password, a restored iMac cannot be set up again.
- **Public repository:**
  - The project repo is public (`docs/PROJECT_LOG.md`).
  - Never commit raw ADT dumps, `bputil -d` output, `nvram -p` output, installer logs or `diskutil` UUIDs. They carry
    serial numbers, ECID, MAC addresses or volume UUIDs.
  - Run `scripts/privacy-scan.sh` before every commit.
- **Command hygiene:**
  - Never paste destructive commands with example identifiers (`disk0s4`, `disk4`…) from any document, including
    this one.
  - Type the identifier you just verified.
  - Read the whole `diskutil` confirmation before pressing Enter.
- **Windows (later stages):** WinPE shows Apple partitions as "Unknown". That is not permission to change them. Never
  run DiskPart `clean` on the internal SSD (windows-on-m1 `INSTALL.md`, "Safety model").
- **Power:** do not cut power during `diskutil apfs resizeContainer`, during the 1TR Finish Installation, or during a
  DFU revive or restore.

## Sources

- Apple: Boot modes https://support.apple.com/guide/security/boot-modes-sec10869885b/web
- Apple: Startup Disk security policy control https://support.apple.com/guide/security/startup-disk-security-policy-control-sec7d92dc49f/web
- Apple: DFU port https://support.apple.com/en-us/120694
- Apple: Revive or restore a Mac with Apple silicon https://support.apple.com/en-us/108900
- Apple: Mac firmware revive and restore https://support.apple.com/guide/platform-support/mac-firmware-revive-and-restore-supba4c7d7cc/web
- Asahi: `upstream/asahi-docs/docs/sw/partitioning-cheatsheet.md`, `docs/sw/m1n1-user-guide.md`,
  `docs/platform/security.md`; https://asahilinux.org/docs/fw/boot/
- Asahi installer: `upstream/asahi-installer/src/main.py`, `src/step2/step2.sh`
- m1n1: `upstream/m1n1/src/main.c`
- windows-on-m1: `~/BootCampBuild/windows-on-m1/documentation/INSTALL.md`
- Project: `docs/MACHINE_PROFILE.md`, `research/BOOT_CHAIN_AND_USB.md`, [BOOT_TEST_PROCEDURE.md](BOOT_TEST_PROCEDURE.md)
