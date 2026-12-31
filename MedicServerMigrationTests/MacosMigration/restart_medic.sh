#!/bin/bash
# Hard-restarts the Medic service. Use after a VM restore / reboot / resume.
# Usage: sudo bash restart_medic.sh
LABEL=postdicom.medic
PLIST=/Library/LaunchDaemons/$LABEL.plist
PORT=2500

if [ "$(id -u)" -ne 0 ]; then exec sudo bash "$0" "$@"; fi

echo "[1/5] Syncing clock (VM restore leaves the clock stale)"
sntp -sS time.apple.com 2>/dev/null || sntp -sS time.google.com 2>/dev/null || echo "  clock sync failed (no network?)"
date

echo "[2/5] Stopping service"
launchctl bootout system/$LABEL 2>/dev/null || launchctl unload "$PLIST" 2>/dev/null
sleep 2
pkill -f "/MedicServer/MedicServer" 2>/dev/null
sleep 2
pkill -9 -f "/MedicServer/MedicServer" 2>/dev/null

echo "[3/5] Freeing port $PORT"
for i in $(seq 1 20); do
  PIDS=$(lsof -nP -iTCP:$PORT -sTCP:LISTEN -t 2>/dev/null)
  [ -z "$PIDS" ] && break
  echo "  port $PORT held by PID(s): $PIDS - killing"
  kill -9 $PIDS 2>/dev/null
  sleep 1
done
lsof -nP -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1 && { echo "  ERROR: port $PORT still in use"; lsof -nP -iTCP:$PORT; exit 1; }

echo "[4/5] Starting service"
launchctl bootstrap system "$PLIST" 2>/dev/null || launchctl load -w "$PLIST" 2>/dev/null
launchctl kickstart -k system/$LABEL

echo "[5/5] Waiting for port $PORT to listen (max 90 s)"
for i in $(seq 1 90); do
  if lsof -nP -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1; then
    echo "OK: Medic listening on $PORT after ${i}s"
    launchctl print system/$LABEL 2>/dev/null | grep -E "state|pid" | head -3
    echo "Next: wait for Status = Online in DB / portal, then verify."
    exit 0
  fi
  sleep 1
done
echo "WARNING: port $PORT not listening after 90 s. Check: launchctl print system/$LABEL"
exit 1
