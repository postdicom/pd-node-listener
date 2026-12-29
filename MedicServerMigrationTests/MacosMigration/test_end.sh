#!/bin/sh
# PostDICOM MeDiC migration test: remove ALL host redirects (every line tagged PDTEST-MIGRATION) added by test_start.sh. SMB mounts are left as they are.
# Usage: sudo ./test_end.sh

PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH

HOSTS=/etc/hosts
MARK="# PDTEST-MIGRATION"

[ "$(id -u)" = "0" ] || { echo "Run with sudo: sudo $0"; exit 1; }

if grep -q "$MARK" "$HOSTS"; then
  TMP="$(mktemp /tmp/hosts.XXXXXX)" || exit 1
  grep -v "$MARK" "$HOSTS" > "$TMP"
  cat "$TMP" > "$HOSTS"
  rm -f "$TMP"
  echo "Redirect removed from $HOSTS"
else
  echo "No test redirect found in $HOSTS, nothing to do"
fi

dscacheutil -flushcache
killall -HUP mDNSResponder 2>/dev/null

echo "Check: ping -c1 <live name> (must show the live address)"
