#!/bin/bash
# Local DICOM check for the medic (macOS 10.15+, arm64 and x64).
# 1) C-ECHO  2) C-STORE of DicomTest/Test.dcm  3) C-FIND (study list)
# Results are written to ./DicomTest (next to this script).
#
# Usage: ./dicom_test.sh [host] [port] [called_aet]
# Defaults: 127.0.0.1  1024  PD-CLOUD   (PACS settings of the node in the medic UI)
# Env: CALLING_AET (default PDMDCTEST), DICOM_FILE (default: test.dcm / test.dicom in DicomTest),
#      FIND_WAIT_SEC (how long C-FIND keeps retrying for the sent study, default 300)

HOST="${1:-127.0.0.1}"
PORT="${2:-1024}"
CALLED_AET="${3:-PD-CLOUD}"
CALLING_AET="${CALLING_AET:-PDMDCTEST}"

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
IN_DIR="$SCRIPT_DIR/DicomTest"
OUT_DIR="$IN_DIR"
VENV="$HOME/.pdmedic-dicomtest-venv"

fail() { echo "ERROR: $1" >&2; exit 1; }

if [ -z "$DICOM_FILE" ]; then
  DICOM_FILE="$(find "$IN_DIR" -maxdepth 1 -type f \( -iname 'test.dcm' -o -iname 'test.dicom' \) 2>/dev/null | head -n 1)"
fi
[ -f "$DICOM_FILE" ] || fail "DICOM file not found in $IN_DIR (expected Test.dcm / Test.dicom)"
mkdir -p "$OUT_DIR" || fail "Cannot create $OUT_DIR"

PY=""
for c in /usr/bin/python3 python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 7) else 1)' 2>/dev/null; then PY="$c"; break; fi
done
[ -n "$PY" ] || fail "python3 (3.7+) not found. Run: xcode-select --install"

if [ ! -x "$VENV/bin/python" ]; then
  echo "Creating Python environment in $VENV ..."
  "$PY" -m venv "$VENV" || fail "Could not create venv"
  "$VENV/bin/python" -m pip install --quiet --upgrade pip
fi
if ! "$VENV/bin/python" -c 'import pynetdicom, pydicom' 2>/dev/null; then
  echo "Installing pynetdicom ..."
  "$VENV/bin/python" -m pip install --quiet pynetdicom || fail "pip install pynetdicom failed (internet access needed once)"
fi

PYFILE="$(mktemp -t pddicomtest).py"
trap 'rm -f "$PYFILE"' EXIT
cat > "$PYFILE" <<'PY'
import sys, time, datetime, os
from pydicom import dcmread
from pydicom.dataset import Dataset
from pydicom.uid import ExplicitVRLittleEndian, ImplicitVRLittleEndian
from pynetdicom import AE
from pynetdicom.sop_class import Verification, StudyRootQueryRetrieveInformationModelFind

host, port, called, calling, path, out_dir = sys.argv[1], int(sys.argv[2]), sys.argv[3], sys.argv[4], sys.argv[5], sys.argv[6]
stamp = datetime.datetime.now().strftime('%Y%m%d_%H%M%S')
report = []

def log(msg):
    print(msg)
    report.append(msg)

ds = dcmread(path)
sop_class = ds.file_meta.MediaStorageSOPClassUID
ts = ds.file_meta.TransferSyntaxUID
study_uid = ds.StudyInstanceUID
log('Target      : %s:%d  called AET=%s  calling AET=%s' % (host, port, called, calling))
log('File        : %s' % path)
log('PatientName : %s  PatientID: %s' % (ds.get('PatientName', ''), ds.get('PatientID', '')))
log('StudyUID    : %s' % study_uid)
log('')

ae = AE(ae_title=calling)
ae.acse_timeout = ae.dimse_timeout = ae.network_timeout = 30
ae.add_requested_context(Verification)
ae.add_requested_context(sop_class, list(dict.fromkeys([ts, ExplicitVRLittleEndian, ImplicitVRLittleEndian])))
ae.add_requested_context(StudyRootQueryRetrieveInformationModelFind)

ok = True
assoc = ae.associate(host, port, ae_title=called)
if not assoc.is_established:
    log('FAIL: association rejected/failed (check host, port, AE title, Pacs Support / DICOM Server = Listening)')
    open('%s/result_%s.txt' % (out_dir, stamp), 'w').write('\n'.join(report) + '\n')
    sys.exit(2)

st = assoc.send_c_echo()
log('C-ECHO  : %s' % ('OK' if st and st.Status == 0x0000 else 'FAIL %s' % st))
ok = ok and bool(st and st.Status == 0x0000)

try:
    st = assoc.send_c_store(ds)
    stored = bool(st and st.Status == 0x0000)
    log('C-STORE : %s (status %s)' % ('OK' if stored else 'FAIL', '0x%04X' % st.Status if st else 'none'))
except Exception as e:
    stored = False
    log('C-STORE : FAIL (%s)' % e)
ok = ok and stored

q = Dataset()
q.QueryRetrieveLevel = 'STUDY'
for kw in ('PatientName', 'PatientID', 'StudyInstanceUID', 'StudyDate', 'StudyDescription', 'AccessionNumber', 'ModalitiesInStudy', 'NumberOfStudyRelatedInstances'):
    setattr(q, kw, '')

found = False
rows = []
max_wait = int(os.environ.get('FIND_WAIT_SEC', '300'))
interval = 10
deadline = time.time() + max_wait
attempt = 0
while True:
    attempt += 1
    rows = []
    for status, ident in assoc.send_c_find(q, StudyRootQueryRetrieveInformationModelFind):
        if status and status.Status in (0xFF00, 0xFF01) and ident is not None:
            rows.append(ident)
    found = any(str(r.get('StudyInstanceUID', '')) == str(study_uid) for r in rows)
    if found or time.time() >= deadline:
        break
    log('C-FIND  : study not listed yet (attempt %d, %d listed), waiting %ds...' % (attempt, len(rows), interval))
    time.sleep(interval)

log('C-FIND  : %d stud%s listed, sent study %s' % (len(rows), 'y' if len(rows) == 1 else 'ies', 'FOUND' if found else 'NOT FOUND'))
ok = ok and found
log('')
log('--- Studies ---')
for r in rows:
    log('%s | %s | %s | %s | %s | %s inst' % (r.get('StudyDate', ''), r.get('PatientName', ''), r.get('PatientID', ''), r.get('StudyDescription', ''), r.get('StudyInstanceUID', ''), r.get('NumberOfStudyRelatedInstances', '')))
assoc.release()

log('')
log('RESULT: %s' % ('PASS' if ok else 'FAIL'))
open('%s/result_%s.txt' % (out_dir, stamp), 'w').write('\n'.join(report) + '\n')
sys.exit(0 if ok else 1)
PY

"$VENV/bin/python" "$PYFILE" "$HOST" "$PORT" "$CALLED_AET" "$CALLING_AET" "$DICOM_FILE" "$OUT_DIR"
RC=$?
echo "Result file: $OUT_DIR"
exit $RC
