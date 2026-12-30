#!/bin/bash
# /Applications/PostDICOM/MedicServer/TestMedicFiles içindeki dosyaları çalışan MedicServer'ın üstüne kopyalar.
# Önceki sürüm TestMedicFiles/Temp altına yedeklenir (Temp her çalıştırmada yenilenir, kopyalanmaz).
# Geri almak için: revet_manuel_update.sh
APP=/Applications/PostDICOM
RUN=$APP/MedicServer
SRC=$RUN/TestMedicFiles
BAK=$SRC/Temp
LABEL=postdicom.medic
DAEMON_PLIST=/Library/LaunchDaemons/$LABEL.plist
AGENT_PLIST=/Library/LaunchAgents/$LABEL.plist
UID_NUM=$(stat -f %u /dev/console)

# Yedeklenmeyen / ezilmeyen kullanıcı verisi ve başlatıcı
EXCL=(
  --exclude=/TestMedicFiles
  --exclude=/postdicom_medic --exclude=/postdicom_medic-wal --exclude=/postdicom_medic-shm
  --exclude=/Configurations.xml --exclude=/postdicom.medic.sh
  --exclude=/Log --exclude=/DICOM
)

[ -d "$SRC" ] || { echo "Yok: $SRC"; exit 1; }
[ -n "$(ls -A "$SRC" | grep -v '^Temp$')" ] || { echo "$SRC boş (Temp hariç)"; exit 1; }

# 1) Servisi bul ve durdur
if [ -f "$DAEMON_PLIST" ]; then
  PLIST=$DAEMON_PLIST; DOMAIN=system
elif [ -f "$AGENT_PLIST" ]; then
  PLIST=$AGENT_PLIST; DOMAIN=gui/$UID_NUM
else
  echo "Ne LaunchDaemon ne LaunchAgent plist'i bulundu"; exit 1
fi
sudo launchctl bootout "$DOMAIN" "$PLIST" 2>/dev/null

# 2) Yedek: Temp temizlenir, çalışan dosyalar Temp'e alınır
sudo rm -rf "$BAK"
sudo mkdir -p "$BAK" || exit 1
sudo rsync -a "${EXCL[@]}" "$RUN"/ "$BAK"/ || { echo "Yedekleme başarısız"; sudo launchctl bootstrap "$DOMAIN" "$PLIST"; exit 1; }
echo "Yedek alındı: $BAK"

# 3) TestMedicFiles içeriği (Temp hariç) çalışan klasöre kopyalanır
sudo rsync -a --exclude=/Temp "$SRC"/ "$RUN"/ || { echo "Kopyalama başarısız, revet_manuel_update.sh çalıştırın"; exit 1; }

# 4) İzinler
sudo chmod -R a+rwX "$RUN"
sudo chmod +x "$RUN/MedicServer" "$RUN/postdicom.medic.sh" 2>/dev/null

# 5) Servisi başlat ve doğrula
sudo sh -c ': > /tmp/postdicom.mdc.stderr'
sudo launchctl bootstrap "$DOMAIN" "$PLIST"
sleep 45
sudo launchctl print "$DOMAIN/$LABEL" 2>/dev/null | grep -E 'state|pid|last exit code'
tail -3 /tmp/postdicom.mdc.stderr
