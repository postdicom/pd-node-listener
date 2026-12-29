#!/bin/bash
LABEL=postdicom.medic

if [ -f /Library/LaunchDaemons/$LABEL.plist ]; then
  echo "LaunchDaemon."
fi

if [ -f /Library/LaunchAgents/$LABEL.plist ]; then
  echo "LaunchAgen."
fi