#!/bin/sh
# PostDICOM MeDiC migration test: redirect live host names to the test server (/etc/hosts) and mount the test SMB share.
# Usage: sudo ./test_start.sh [TEST_IP]
#   Each REDIRECTS entry is "live_name,test_name"; the live name is pointed to the IP of the test name (resolved from DNS).
#   With TEST_IP given, every live name is pointed to that IP instead.
#   To add a redirect, add a line to REDIRECTS below.
# Undo everything with: sudo ./test_end.sh

PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH

HOSTS=/etc/hosts
MARK="# PDTEST-MIGRATION"

# live_name,test_name  (one pair per line)
REDIRECTS="
home.postdicom.com,nltest.postdicom.com
"

[ "$(id -u)" = "0" ] || { echo "Run with sudo: sudo $0 [TEST_IP]"; exit 1; }

is_ip() { echo "$1" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; }

resolve_ip() {
  R="$(dscacheutil -q host -a name "$1" 2>/dev/null | awk '/^ip_address:/ {print $2; exit}')"
  [ -n "$R" ] || R="$(dig +short "$1" 2>/dev/null | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' | head -n 1)"
  echo "$R"
}

# Resolve everything first; change nothing if any name fails
ENTRIES=""
for PAIR in $REDIRECTS; do
  LIVE_NAME="${PAIR%%,*}"
  TEST_NAME="${PAIR#*,}"
  IP="$1"
  [ -n "$IP" ] || IP="$(resolve_ip "$TEST_NAME")"
  if ! is_ip "$IP"; then
    echo "Could not resolve $TEST_NAME. Pass the test server IP: sudo $0 <TEST_IP>"
    exit 1
  fi
  ENTRIES="$ENTRIES$IP $LIVE_NAME $TEST_NAME
"
done

# One-time backup of the original file
[ -f "$HOSTS.pdtest.bak" ] || cp -p "$HOSTS" "$HOSTS.pdtest.bak"

# Remove earlier redirects, then add the new ones
TMP="$(mktemp /tmp/hosts.XXXXXX)" || exit 1
grep -v "$MARK" "$HOSTS" > "$TMP"
echo "$ENTRIES" | while read -r E_IP E_LIVE E_TEST; do
  [ -n "$E_IP" ] || continue
  printf '%s %s %s\n' "$E_IP" "$E_LIVE" "$MARK" >> "$TMP"
done
cat "$TMP" > "$HOSTS"
rm -f "$TMP"

dscacheutil -flushcache
killall -HUP mDNSResponder 2>/dev/null

echo "$ENTRIES" | while read -r E_IP E_LIVE E_TEST; do
  [ -n "$E_IP" ] || continue
  echo "Redirect active: $E_LIVE -> $E_IP ($E_TEST)   check: ping -c1 $E_LIVE"
done

# ---- SMB share(s) of the test file server, mounted under /Volumes/PDTEST-<share> ----
# Set SMB_SHARE (env var) to mount only one share; otherwise every non-hidden share is mounted.
SMB_HOST=10.10.10.29
SMB_USER=win10
SMB_PASS=11221122
OWNER="${SUDO_USER:-root}"

if ! ping -c1 -t3 "$SMB_HOST" >/dev/null 2>&1; then
  echo "WARNING: $SMB_HOST is not reachable, SMB share skipped"
else
  if [ -n "$SMB_SHARE" ]; then
    SHARES="$SMB_SHARE"
  else
    SHARES="$(sudo -u "$OWNER" smbutil view "//$SMB_USER:$SMB_PASS@$SMB_HOST" 2>/dev/null | awk -F'  +' 'NR>3 && $2=="Disk" && $1 !~ /\$$/ {print $1}')"
  fi
  if [ -z "$SHARES" ]; then
    echo "WARNING: no SMB share found on $SMB_HOST (check user/password), or set SMB_SHARE=<name>"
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
fi
echo ""
echo "Restart the medic so it reconnects: sudo launchctl kickstart -k system/postdicom.medic"
