#!/bin/bash
# manuel_update.sh'in aldığı yedeği (TestMedicFiles/Temp) çalışan MedicServer'a geri yükler.
# Yedekte olmayan, güncellemeyle gelen dosyalar silinir; kullanıcı verisine dokunulmaz.
APP=/Applications/PostDICOM
RUN=$APP/MedicServer
BAK=$RUN/TestMedicFiles/Temp
LABEL=postdicom.medic
DAEMON_PLIST=/Library/LaunchDaemons/$LABEL.plist
AGENT_PLIST=/Library/LaunchAgents/$LABEL.plist
UID_NUM=$(stat -f %u /dev/console)

EXCL=(
  --exclude=/TestMedicFiles
  --exclude=/postdicom_medic --exclude=/postdicom_medic-wal --exclude=/postdicom_medic-shm
  --exclude=/Configurations.xml --exclude=/postdicom.medic.sh
  --exclude=/Log --exclude=/DICOM
)

[ -d "$BAK" ] && [ -n "$(ls -A "$BAK")" ] || { echo "Yedek yok veya boş: $BAK"; exit 1; }

if [ -f "$DAEMON_PLIST" ]; then
  PLIST=$DAEMON_PLIST; DOMAIN=system
elif [ -f "$AGENT_PLIST" ]; then
  PLIST=$AGENT_PLIST; DOMAIN=gui/$UID_NUM
else
  echo "Ne LaunchDaemon ne LaunchAgent plist'i bulundu"; exit 1
fi
sudo launchctl bootout "$DOMAIN" "$PLIST" 2>/dev/null

sudo rsync -a --delete "${EXCL[@]}" "$BAK"/ "$RUN"/ || { echo "Geri yükleme başarısız"; exit 1; }
echo "Geri yüklendi: $BAK -> $RUN"

sudo chmod -R a+rwX "$RUN"
sudo chmod +x "$RUN/MedicServer" "$RUN/postdicom.medic.sh" 2>/dev/null

sudo sh -c ': > /tmp/postdicom.mdc.stderr'
sudo launchctl bootstrap "$DOMAIN" "$PLIST"
sleep 45
sudo launchctl print "$DOMAIN/$LABEL" 2>/dev/null | grep -E 'state|pid|last exit code'
tail -3 /tmp/postdicom.mdc.stderr
