#!/bin/bash
APP=/Applications/PostDICOM
LABEL=postdicom.medic
DAEMON_PLIST=/Library/LaunchDaemons/$LABEL.plist
AGENT_PLIST=/Library/LaunchAgents/$LABEL.plist
UID_NUM=$(stat -f %u /dev/console)

# Takasta yerinde kalacak kullanıcı verisi, klasörler ve başlatıcı
KEEP=(
  "postdicom_medic" "postdicom_medic-wal" "postdicom_medic-shm"
  "Configurations.xml" "postdicom.medic.sh"
  "Log" "DICOM"
  'DICOM\Error' 'DICOM\Temp' 'DICOM\ToBeProcessed' 'DICOM\ToBeUploaded'
)

# 1) Servis türünü bul ve durdur
if [ -f "$DAEMON_PLIST" ]; then
  MODE=daemon; PLIST=$DAEMON_PLIST; DOMAIN=system
elif [ -f "$AGENT_PLIST" ]; then
  MODE=agent; PLIST=$AGENT_PLIST; DOMAIN=gui/$UID_NUM
else
  echo "Ne LaunchDaemon ne LaunchAgent plist'i bulundu"; exit 1
fi
echo "Servis türü: $MODE"
sudo launchctl bootout "$DOMAIN" "$PLIST" 2>/dev/null

# 2) Medic.old içindeki sürüm klasörünü bul (birden fazlaysa adı en büyük olan)
cd "$APP" || exit 1
VER=$(ls -d Medic.old/*/ 2>/dev/null | xargs -n1 basename | sort | tail -1)
[ -n "$VER" ] || { echo "Medic.old içinde sürüm klasörü yok"; exit 1; }
echo "Takas edilen sürüm klasörü: $VER"

# 3) Takas: yedek klasör MedicServer olur, kullanıcı verisi yeni MedicServer'a taşınır
sudo mv MedicServer MedicServer.swap || exit 1
sudo mv "Medic.old/$VER" MedicServer || { sudo mv MedicServer.swap MedicServer; exit 1; }
for f in "${KEEP[@]}"; do
  if [ -e "MedicServer.swap/$f" ]; then
    sudo rm -rf "MedicServer/$f"
    sudo mv "MedicServer.swap/$f" "MedicServer/$f"
  fi
done

# Medic.old içine sadece dll/dosyalar atıldıysa (apphost "MedicServer" yoksa) mevcut apphost kopyalanır
if [ ! -e MedicServer/MedicServer ] && [ -e MedicServer.swap/MedicServer ]; then
  echo "Apphost yok, mevcut MedicServer apphost kopyalanıyor"
  sudo cp -p MedicServer.swap/MedicServer MedicServer/MedicServer
fi

# 4) Önceki MedicServer, aynı sürüm adıyla Medic.old'a gider
sudo mv MedicServer.swap "Medic.old/$VER"

# 5) İzinler
sudo chmod -R a+rwX MedicServer "Medic.old/$VER"
sudo chmod +x MedicServer/MedicServer MedicServer/postdicom.medic.sh "Medic.old/$VER/MedicServer" 2>/dev/null

# 6) Servisi başlat ve doğrula
sudo sh -c ': > /tmp/postdicom.mdc.stderr'
sudo launchctl bootstrap "$DOMAIN" "$PLIST"
sleep 45
sudo launchctl print "$DOMAIN/$LABEL" 2>/dev/null | grep -E 'state|pid|last exit code'
tail -3 /tmp/postdicom.mdc.stderr
ls -t /Library/Logs/DiagnosticReports ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -i medic | head -2   # yeni rapor olmamalı