# Sourcing the official Windows 11 ARM64 image (as of 2026-11-30)

Research only. Nothing was downloaded except the public HTML of the download page, which was
fetched to read its hash table. No ISO link was requested.

Labels: **[V]** verified from the cited page on 2026-11-30. **[I]** inference or second-hand.

## 1. Official method

- **[V] Page:** https://www.microsoft.com/software-download/windows11arm64 (en-us:
  https://www.microsoft.com/en-us/software-download/windows11arm64)
  - Title: "Download Windows 11 Arm64". Heading: "Download Windows 11 for Arm-based PCs".
  - Section: "Download Windows 11 Disk Image (ISO) for Arm-based PCs".
  - Single edition option: **"Windows 11 (multi-edition ISO for Arm64)"**, form value `3816`.
    The product key decides the edition.
  - Flow:
    1. Select the edition and click Download.
    2. Choose a language and click Confirm.
    3. Click the per-language 64-bit download button.
  - **"Current release: Windows 11 2026 Update l Version 26H2"** (sic, "l" for "|").
- **[V] Microsoft Learn** confirms that this is the canonical source and the supported uses:
  - "You can download the latest Windows 11 Arm64 ISO at [Download Windows 11]
    (https://www.microsoft.com/software-download/windows11arm64)."
  - Uses: VMs, mounting the ISO and running setup, or bootable media.
  - It recommends **Rufus** for USB creation.
  - **"the Windows Media Creation Tool does not currently support creating Arm64 bootable media."**
  - Devices from older Snapdragon generations need OEM drivers injected
    (`DISM /Add-Driver` offline).

  Source: https://learn.microsoft.com/en-us/windows/arm/iso (updated 2026-03-10).
- **[V] Media Creation Tool / Installation Assistant:** neither is offered for Arm64 on the
  download page, and Microsoft Learn says MCT cannot make Arm64 media (above).
- **[V] Windows Insider ISOs:** https://www.microsoft.com/en-us/software-download/windowsinsiderpreviewiso
  needs sign-in as a registered Windows Insider. The navigation has a separate "Windows 11 on ARM
  Insider Preview" entry. The gated page showed no builds. Insider Beta builds for 26H2 are in
  the 26320.x series (third-party reports). **Not recommended**: use the retail ISO for
  reproducibility.
- **[V] Other official routes the page mentions:** Enterprise editions through the Microsoft 365
  admin center, and Visual Studio Subscriptions downloads.

## 2. Current release / build

From https://learn.microsoft.com/en-us/windows/release-health/windows11-release-information
(page dated 2026-11-19):

| Version | Availability | Initial build | Latest build |
|---|---|---|---|
| **26H2** (OS build 26300) | 2026-09-29 | 26300.9457 | **26300.10075** (KB5132057, 2026-11 D, 2026-11-19). Previous: 26300.9974 (KB5132061, 2026-11-10 B). |
| 26H1 (OS build 28000) | 2026-02-10 | n/a | 28000.3620. **Only for new devices that started shipping in early 2026. Not offered to existing devices and not on this ISO page.** |
| 25H2 | 2025-09-30 | n/a | 26200.10075 |
| 24H2 | 2024-10-01 | n/a | 26100.9974 |

- **[I] ISO build.** Third-party sources (deskmodder.de, windowsreport, pureinfotech, all from
  search results) say the official MSDL 26H2 ISO was **26300.9457** at release. The file name
  pattern was `Windows11_Client_arm64_<lang>_26300_9457.iso` (de-de example). Microsoft may
  refresh the ISO, so read the actual build after download with
  `wimlib-imagex info sources/install.wim` or `dism /Get-WimInfo`. Plan to service it to the
  current cumulative update (26300.10075 or later) after installation.

## 3. ISO size

- **[V]** The page states only "at least 8GB" for the USB stick. No ISO size is published.
- **[I]** deskmodder.de lists the de-de Microsoft 26300.9457 Arm64 ISO at about **8.0 GB**. VL/MSDN
  "updated Nov 2026" Arm64 ISOs are 8.1 to 8.2 GB.
  Source: https://www.deskmodder.de/blog/2026/08/28/windows-11-26h2-26300-iso-esd-deutsch-english/
- **Consequence:** `sources/install.wim` is certainly over 4 GB. FAT32 media needs a split
  `.swm` set or a separate exFAT/NTFS data partition. See BOOT_CHAIN_AND_USB.md Q2.
- A 64 GB stick has plenty of room for the split copy plus an unsplit `install.wim`.

## 4. Hash verification

- **[V]** Microsoft publishes a **per-language SHA-256 table** on the same page, headed "Hash
  values for the ISO files for Each Language". It has **38 rows**, counted from the page HTML.
  - Verification instructions: run PowerShell `Get-FileHash <path-to-iso>` and compare the result
    with the table.
  - Rows copied byte-exact from the HTML fetched 2026-11-30:

| Language | SHA-256 |
|---|---|
| English 64-bit | `8992F2D2CFD2FA647E579E9EB31FC21F34DA8333C29B6170FDE17D2ED6623E9C` |
| English International 64-bit | `500BCB6F272B7C455156470EA06816F558F13B885723F84EE9EAB7534C7DEE61` |
| German 64-bit | `10CB224A54AEE8022ED250DA75B00CC8E614B0336D975100A0F80DBBC38ECDC2` |
| French 64-bit | `D086FB0BC1574188E8533A7422B55A3FE3BC39D0E48DA0E895DEC3F370E472DF` |
| Japanese 64-bit | `8618E995C48FB6BB4D32C8CDF0E4B280473640736071C53943789F93A03BDD51` |

- **On macOS:** `shasum -a 256 <file>.iso`. The output is lowercase, so compare
  case-insensitively.
- **[I]** The hash table is tied to the ISO currently served. If Microsoft refreshes the ISO, the
  table changes too, so re-read the page on the day you download rather than trusting this
  snapshot.

## 5. Can the link be obtained without Windows?

- **[V] Yes, from any desktop browser, macOS Safari included.** The Arm64 page serves the ISO form
  directly; it does not redirect to the Media Creation Tool.
  - The form's JavaScript calls `https://www.microsoft.com/software-download-connector/api/`.
    The page HTML references the `GetSkuInformationByProductEdition` and
    `GetProductDownloadLinksBySku` operations.
  - The result is a **time-limited link**: "Links valid for 24 hours from time of creation."
  - [I] The links are served from Microsoft's `software.download.prss.microsoft.com` CDN, based
    on prior experience and not observed today.
- **[I] Scripting caution.** Community scripts such as Fido (used by Rufus) and UUP dump drive the
  same API or Windows Update files. Microsoft rate-limits and sometimes blocks automated
  requests. The recommended procedure here is that a person clicks through the form in a
  browser. Then they download the file, for example with `curl -L -o ... '<link>'` inside the
  24 h window, and verify the SHA-256 against the table. UUP dump builds an ISO from Microsoft's
  update files. The parts are official, but the ISO is not Microsoft-published and has no hash in
  Microsoft's table. Use it only if the MSDL page is unavailable.

## 6. Notes relevant to this project

- **[I]** Store the ISO under `staging/01-WINDOWS-ARM64/`. `*.iso` is already git-ignored. Record
  the language, file name, size, SHA-256 and the page's hash row in a sidecar `.sha256`/`.md`.
- **[V]** The windows-on-m1 project installed by DISM-applying `install.wim` from WinPE. It
  bypassed GUI Setup's hardware checks and used `start ms-cxh:localonly` at OOBE for a local
  account. `OOBE\BYPASSNRO` "may be removed or disabled in newer media"
  (`upstream/windows-on-m1/documentation/INSTALL.md` §9–§12).
- **[I]** The Apple-Silicon Mu firmware has no TPM, so GUI Setup's TPM and Secure Boot checks
  would fail without LabConfig bypasses. The DISM path avoids that.
