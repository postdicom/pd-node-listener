#!/bin/sh
# PostDICOM MeDiC migration test: mount the test SMB share(s) under /Volumes/PDTEST-<share>.
# Usage: sudo ./smb_mount.sh
# Set SMB_SHARE (env var) to mount only one share; otherwise every non-hidden share is mounted:
#   sudo SMB_SHARE=Share ./smb_mount.sh

PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH

SMB_HOST=10.10.10.29
SMB_USER=win10
SMB_PASS=11221122
OWNER="${SUDO_USER:-root}"

[ "$(id -u)" = "0" ] || { echo "Run with sudo: sudo $0"; exit 1; }

if ! ping -c1 -t3 "$SMB_HOST" >/dev/null 2>&1; then
  echo "WARNING: $SMB_HOST is not reachable, SMB share skipped"
  exit 1
fi

if [ -n "$SMB_SHARE" ]; then
  SHARES="$SMB_SHARE"
else
  SHARES="$(sudo -u "$OWNER" smbutil view "//$SMB_USER:$SMB_PASS@$SMB_HOST" 2>/dev/null | awk -F'  +' 'NR>3 && $2=="Disk" && $1 !~ /\$$/ {print $1}')"
fi
if [ -z "$SHARES" ]; then
  echo "WARNING: no SMB share found on $SMB_HOST (check user/password), or set SMB_SHARE=<name>"
  exit 1
fi

echo "$SHARES" | while IFS= read -r SH; do
  [ -n "$SH" ] || continue
  MP="/Volumes/PDTEST-$(echo "$SH" | tr ' /' '__')"
  if mount | grep -q " on $MP "; then
    echo "SMB share already mounted: $MP"
    continue
  fi
  mkdir -p "$MP" && chown "$OWNER" "$MP"
  if sudo -u "$OWNER" mount_smbfs "//$SMB_USER:$SMB_PASS@$SMB_HOST/$(echo "$SH" | sed 's/ /%20/g')" "$MP" 2>/dev/null; then
    echo "SMB share mounted: $SH -> $MP"
  else
    echo "WARNING: could not mount share '$SH'"
    rmdir "$MP" 2>/dev/null
  fi
done
