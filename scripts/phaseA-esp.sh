#!/bin/bash
# Phase A helper (docs/BOOT_TEST_PROCEDURE.md steps A1 / A9): toggle the stub ESP's m1n1 stage 2.
#
#   bash scripts/phaseA-esp.sh proxy   <disk0sN> <EFI-PARTUUID>   # A1: rename boot.bin -> boot.bin.asahi-stock
#   bash scripts/phaseA-esp.sh restore <disk0sN> <EFI-PARTUUID>   # A9: rename back, only if SHA-256 matches
#
# With m1n1/boot.bin absent, m1n1 stage 1 cannot chainload and waits in proxy mode ("Running proxy...")
# for the debug host. Touches ONLY that one file on the stub's EFI partition. It refuses unless the partition
# is internal, FAT (msdos), ~500 MB, of type EFI, and its Partition UUID equals the one given (the
# "EFI PARTUUID" the Asahi installer printed). Identifiers are arguments so they never enter the public repo.
set -euo pipefail

usage() { echo "usage: $0 proxy|restore <disk0sN> <EFI-PARTUUID>" >&2; exit 2; }
[ "$#" -eq 3 ] || usage
MODE=$1; PART=$2; WANT=$(echo "$3" | tr 'a-f' 'A-F')
case "$MODE" in proxy|restore) ;; *) usage ;; esac
case "$PART" in disk0s[0-9]|disk0s[0-9][0-9]) ;; *) echo "refusing: $PART is not a disk0 partition" >&2; exit 1 ;; esac

BACKUP="$HOME/Documents/esp-boot.bin.asahi-stock.backup"
SUMFILE="$HOME/Documents/esp-boot.bin.asahi-stock.sha256"

field() { diskutil info "$PART" | sed -n "s/^ *$1: *//p" | head -1; }
uuid=$(field "Disk \/ Partition UUID"); fs=$(field "Type (Bundle)"); loc=$(field "Device Location")
bytes=$(diskutil info "$PART" | sed -n 's/^ *Disk Size:.*(\([0-9]*\) Bytes).*/\1/p')
ptype=$(diskutil list internal physical | awk -v p="$PART" '$NF==p {print $2}')
echo "partition $PART: uuid=$uuid fs=$fs location=$loc bytes=$bytes type=$ptype"
[ "$uuid" = "$WANT" ] || { echo "REFUSING: Partition UUID does not match the expected EFI PARTUUID" >&2; exit 1; }
[ "$fs" = "msdos" ] && [ "$loc" = "Internal" ] && [ "$ptype" = "EFI" ] || { echo "REFUSING: not an internal FAT EFI partition" >&2; exit 1; }
[ "$bytes" -gt 400000000 ] && [ "$bytes" -lt 600000000 ] || { echo "REFUSING: size is not ~500 MB" >&2; exit 1; }

sudo diskutil mount "$PART" >/dev/null
ESP=$(field "Mount Point"); [ -n "$ESP" ] && [ -d "$ESP/m1n1" ] || { echo "REFUSING: mount point or m1n1/ missing" >&2; exit 1; }
trap 'diskutil unmount "$PART" >/dev/null 2>&1 || true' EXIT
echo "mounted at: $ESP"; ls -l "$ESP/m1n1/"

if [ "$MODE" = proxy ]; then
    [ -f "$ESP/m1n1/boot.bin" ] || { echo "REFUSING: m1n1/boot.bin not present (already in proxy mode?)" >&2; exit 1; }
    [ ! -e "$ESP/m1n1/boot.bin.asahi-stock" ] || { echo "REFUSING: boot.bin.asahi-stock already exists" >&2; exit 1; }
    shasum -a 256 "$ESP/m1n1/boot.bin" | awk '{print $1}' > "$SUMFILE"
    cp -p "$ESP/m1n1/boot.bin" "$BACKUP"
    [ "$(shasum -a 256 "$BACKUP" | awk '{print $1}')" = "$(cat "$SUMFILE")" ] || { echo "REFUSING: backup copy checksum mismatch" >&2; exit 1; }
    sudo mv "$ESP/m1n1/boot.bin" "$ESP/m1n1/boot.bin.asahi-stock"
    echo "OK: proxy mode armed. Backup: $BACKUP  sha256: $(cat "$SUMFILE")"
else
    [ -f "$ESP/m1n1/boot.bin.asahi-stock" ] || { echo "REFUSING: boot.bin.asahi-stock not found" >&2; exit 1; }
    [ ! -e "$ESP/m1n1/boot.bin" ] || { echo "REFUSING: boot.bin already exists" >&2; exit 1; }
    [ "$(shasum -a 256 "$ESP/m1n1/boot.bin.asahi-stock" | awk '{print $1}')" = "$(cat "$SUMFILE")" ] || { echo "REFUSING: checksum differs from the recorded original" >&2; exit 1; }
    sudo mv "$ESP/m1n1/boot.bin.asahi-stock" "$ESP/m1n1/boot.bin"
    echo "OK: stock stage 2 restored (sha256 verified)"
fi
ls -l "$ESP/m1n1/"
