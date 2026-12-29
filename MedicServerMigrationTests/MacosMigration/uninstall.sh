#!/bin/bash
LABEL=postdicom.medic
UID_NUM=$(stat -f %u /dev/console)

if [ -f /Library/LaunchDaemons/$LABEL.plist ]; then
  sudo launchctl bootout system /Library/LaunchDaemons/$LABEL.plist 2>/dev/null
  sudo rm -f /Library/LaunchDaemons/$LABEL.plist
  echo "LaunchDaemon kaldırıldı"
fi

if [ -f /Library/LaunchAgents/$LABEL.plist ]; then
  sudo launchctl bootout gui/$UID_NUM /Library/LaunchAgents/$LABEL.plist 2>/dev/null
  sudo rm -f /Library/LaunchAgents/$LABEL.plist
  echo "LaunchAgent kaldırıldı"
fi

sudo rm -rf /Applications/PostDICOM