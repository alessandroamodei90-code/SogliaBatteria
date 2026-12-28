#!/bin/bash
# Replaces SogliaBatteria.kext in an OpenCore folder that already has it. config.plist is not touched.
#   bash aggiorna-kext.sh chiavetta            USB stick mounted as /Volumes/TAHOE
#   sudo bash aggiorna-kext.sh interna         internal EFI (disk0s1)
#   bash aggiorna-kext.sh prova "" /path/OC    any OpenCore folder
#   ... --annulla                              puts back build/SogliaBatteria-1.0.0.kext
set -euo pipefail
H="$(cd "$(dirname "$0")" && pwd)"; K="$H/build/SogliaBatteria.kext"
[ "${2:-}" = --annulla ] && K="$H/build/SogliaBatteria-1.0.0.kext"
case "${1:-}" in
  chiavetta) U=/Volumes/TAHOE/EFI/OC ;;
  interna)
    [ "$(id -u)" = 0 ] || { echo "sudo needed"; exit 1; }
    D=disk0s1
    diskutil info $D | grep -q 'Device Location: *Internal' || { echo "$D is not internal: stopping"; exit 1; }
    mp() { diskutil info $D | sed -n 's/^ *Mount Point: *//p'; }
    [ -n "$(mp)" ] || diskutil mount $D >/dev/null
    U="$(mp)/EFI/OC" ;;
  prova) U="${3:?OC folder}" ;;
  *) sed -n 2,6p "$0"; exit 1 ;;
esac
T="$U/Kexts/SogliaBatteria.kext"; N="$U/Kexts/SogliaBatteria.nuovo"
[ -d "$K" ] || { echo "$K is missing"; exit 1; }
[ -d "$T" ] || { echo "SogliaBatteria.kext is not in $U: use installa-efi.sh"; exit 1; }
[ "$(plutil -extract CFBundleIdentifier raw "$K/Contents/Info.plist")" = local.SogliaBatteria ]
rm -rf "$N"; COPYFILE_DISABLE=1 cp -RX "$K" "$N"
diff -r "$K" "$N" >/dev/null || { rm -rf "$N"; echo "copy differs: nothing changed"; exit 1; }
rm -rf "$T"; mv "$N" "$T"; sync
diff -r "$K" "$T" >/dev/null && echo "Installed $(plutil -extract CFBundleVersion raw "$T/Contents/Info.plist") in $U. Reboot."
