#!/bin/bash
# Disables sleep for the duration of the tests (physical Macs and VMs).
# Usage:
#   sudo ./disable_sleep.sh          -> disable sleep
#   sudo ./disable_sleep.sh restore  -> restore the values saved by the first run

BACKUP=/tmp/pmset_backup.txt

if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo: sudo $0 $*"
    exit 1
fi

if [ "$1" = "restore" ]; then
    if [ ! -f "$BACKUP" ]; then
        echo "No backup found at $BACKUP"
        exit 1
    fi
    . "$BACKUP"
    pmset -a sleep "$SLEEP" displaysleep "$DISPLAYSLEEP" disksleep "$DISKSLEEP"
    pmset -a powernap "$POWERNAP" 2>/dev/null
    pmset -a disablesleep 0 2>/dev/null
    echo "Restored: sleep=$SLEEP displaysleep=$DISPLAYSLEEP disksleep=$DISKSLEEP powernap=$POWERNAP"
    exit 0
fi

get() { pmset -g custom | awk -v k="$1" '$1==k {print $2; exit}'; }

if [ ! -f "$BACKUP" ]; then
    {
        echo "SLEEP=$(get sleep)"
        echo "DISPLAYSLEEP=$(get displaysleep)"
        echo "DISKSLEEP=$(get disksleep)"
        echo "POWERNAP=$(get powernap)"
    } > "$BACKUP"
    echo "Saved current values to $BACKUP"
fi

pmset -a sleep 0 displaysleep 0 disksleep 0
pmset -a powernap 0 2>/dev/null
pmset -a disablesleep 1 2>/dev/null
pmset -a autopoweroff 0 standby 0 2>/dev/null

echo
pmset -g | grep -E "sleep|powernap|standby"
echo
echo "Sleep disabled. Run 'sudo $0 restore' after the tests."
