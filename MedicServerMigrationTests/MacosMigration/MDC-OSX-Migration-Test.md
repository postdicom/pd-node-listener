# MeDiC macOS Platform Migration – Test Record

Reference: [MDC-OSX-Migration-Guide.md](MDC-OSX-Migration-Guide.md)

Screenshots for each test go into `screenshots\<TestId>\` (the folder name equals the test ID). Name files `01-before.png`, `02-db.png`, `03-log.png`, `04-after.png`, etc.

Status values: `Not run` · `Pass` · `Fail` · `Blocked` · `N/A`

## Test environment (fill in)

| Item | Value |
|---|---|
| Server build / commit | |
| Medic build (info-gathering) | |
| Medic build (net6 / net10, x64 / arm64) | |
| Test server | |
| CDN versions per platform | |
| Test Macs (model, arch, macOS) | |
| Date / tester | |

## Test server build and helper scripts

### nltest builds (no hosts file, no redirect)

The medic (`MedicServer`) and `SetupConnector` used in these tests are published with the **`nltest_*` publish profiles**. Only these profiles build with the `NLTEST` define (set by `PdServers\Directory.Build.targets` when the publish profile name contains `nltest_`); in that build `CommonFunctions.GetAllRouterAddressListFromAzureFunctions` skips `entrance.postdicom.com` and returns only `https://nltest.postdicom.com/wssRouterService/`. Everything else (main service, medic socket) comes from the nltest router's response. Normal profiles are unchanged and still use the live addresses.

| Project | Profile | Publish folder |
|---|---|---|
| MedicServer | `nltest_osx-x64` | `C:\PostdicomPublishes\MedicServer\nltest_osx-x64` |
| MedicServer | `nltest_osx-arm64` | `C:\PostdicomPublishes\MedicServer\nltest_osx-arm64` |
| MedicServer | `nltest_osx-x64-net6` | `C:\PostdicomPublishes\MedicServer\nltest_osx-x64-net6` |
| MedicServer | `nltest_osx-arm64-net6` | `C:\PostdicomPublishes\MedicServer\nltest_osx-arm64-net6` |
| SetupConnector | `nltest_osx-x64` | `C:\PostdicomPublishes\SetupConnector\nltest_osx-x64` |
| SetupConnector | `nltest_osx-arm64` | `C:\PostdicomPublishes\SetupConnector\nltest_osx-arm64` |

Build the pkg from these folders (instead of `osx-x64`, `osx-arm64`, ...) for the test Macs. Never ship an `nltest_*` build to customers. The CDN address is not changed.

**Which builds go where:** two scripts, two purposes:
- Server files (medic version): `.\nltest_dotnet_server_build.ps1` runs the 4 `nltest_MedicServerOsx*PublishPs*.ps1` scripts in `PdServers\MedicServer` (x64, x64-net6, arm64, arm64-net6). Each publishes with the `nltest_*` profile, packages the files (no .NET Reactor protection) and writes the update package to `C:\PostdicomPublishes\<yyyy-dd-MM>\MedicServer\nltest_<platform>` (no Azure upload; upload it yourself). The `MedicServer` apphost, `Configurations.xml` and the other local config files are NOT in the package, so the installed apphost keeps its execute bit.
- macOS installer: only 4 builds are used:
  - `C:\PostdicomPublishes\MedicServer\nltest_osx-x64-net6`
  - `C:\PostdicomPublishes\MedicServer\nltest_osx-arm64-net6`
  - `C:\PostdicomPublishes\SetupConnector\nltest_osx-x64`
  - `C:\PostdicomPublishes\SetupConnector\nltest_osx-arm64`

**How to produce the nltest installer:**
1. On the build machine run `.\nltest_dotnet_build_installer.ps1` (in this folder). It cleans and publishes only the 4 installer builds with the dotnet CLI (a Visual Studio publish can skip the `NLTEST` define and produce a live build) and removes `Configurations.xml` from the publish folders.
2. Copy the 4 installer builds listed above into the macOS installer's `x64`/`arm64` `MedicServer` and `SetupConnector` folders (keep the installer's own `Configurations.xml`).
3. Build the macOS pkg from those folders; the test Macs install that pkg.
4. Check on the test Mac: `grep -c IsNlTestBuild /Applications/PostDICOM/SetupConnector/SetupConnector.dll` must print `1` (`0` = live build).

### CDN folder structure and platform records (test)

Container `postdicom` (blob host `postdicomgeneralcdn.blob.core.windows.net`, public host `postdicom-cdn.azureedge.net`). Test files live under `CommonFiles/TEST/`, one folder per nltest build:

```
CommonFiles/TEST/
  nltest_osx-x64/
    Versions/<version>/
  nltest_osx-x64-net6/
    PostDICOM-MeDiC-x64.pkg        <- installer (x64-net6 platform)
    Versions/<version>/            <- medic version files
  nltest_osx-arm64/
    Versions/<version>/
  nltest_osx-arm64-net6/
    PostDICOM-MeDiC-arm64.pkg      <- installer (arm64-net6 platform)
    Versions/2.0.0/                <- example version path
```

| Platform | SetupFilePath | VersionPathPrefix |
|---|---|---|
| Existing macOS (old, 1.6.2, "MacOS 10.13 or Higher") | `https://postdicom-cdn.azureedge.net/CommonFiles/MedicServers/MacOS/PostDICOM_MeDiC_20210619.pkg` | `CommonFiles/MedicServers/MacOS/Versions` |
| nltest_osx-x64-net6 (new) | `https://postdicom-cdn.azureedge.net/CommonFiles/TEST/nltest_osx-x64-net6/PostDICOM-MeDiC-x64.pkg` | `CommonFiles/TEST/nltest_osx-x64-net6/Versions` |
| nltest_osx-arm64-net6 (new) | `https://postdicom-cdn.azureedge.net/CommonFiles/TEST/nltest_osx-arm64-net6/PostDICOM-MeDiC-arm64.pkg` | `CommonFiles/TEST/nltest_osx-arm64-net6/Versions` |

- `SetupFilePath` is set only on these two new platforms; when it is set, users see a download for that platform.
- Only the `-net6` folders hold installers; the `nltest_osx-x64` / `nltest_osx-arm64` folders exist for the (net10) medic builds uploaded as server files.
- The new platforms have not been added to the database yet (the old MacOS record above is the only existing one).

### SMB share

`smb_mount.sh` mounts the share(s) of `10.10.10.29` under `/Volumes/PDTEST-<share>` (all non-hidden shares, or one with `sudo SMB_SHARE=<name> ./smb_mount.sh`). The credentials are in the script.

```
sudo ./smb_mount.sh
```

**First-time setup (after downloading / copying the scripts to the Mac):**

```
cd /path/to/MacosMigration
chmod +x *.sh
xattr -d com.apple.quarantine *.sh 2>/dev/null
```

- `smb_mount.sh` needs `sudo`; `service_type.sh`, `uninstall.sh` and `replace_after_update.sh` call `sudo` internally.
- `chmod` is not needed if you run `sudo bash smb_mount.sh` instead.
- If the repo was committed from Windows, the executable bit may be lost; make it permanent with `git update-index --chmod=+x *.sh`.
- If you get a Gatekeeper / "Operation not permitted" warning, the `xattr -d` line above fixes it.
- If you get `bad interpreter: ^M`, the line endings became CRLF; fix with `sed -i '' 's/\r$//' *.sh`.

### Helper scripts (same folder)

| Script | When | What it does |
|---|---|---|
| `smb_mount.sh` | Start of the test session, on every test Mac | Mounts the test SMB share(s) (see above) |
| `service_type.sh` | Before/after a scenario (especially group H) | Prints whether the medic runs as a LaunchDaemon, a LaunchAgent, or both (`/Library/LaunchDaemons|LaunchAgents/postdicom.medic.plist`) |
| `uninstall.sh` | Resetting a Mac to a clean state between scenarios | Boots out and removes the LaunchDaemon and/or LaunchAgent plist, then deletes `/Applications/PostDICOM` |
| `replace_after_update.sh` | After an update/migration, to swap the previous version back (rollback) | Stops the service, swaps `MedicServer` with the version folder in `Medic.old`, keeps user data (database, `Configurations.xml`, `Log`, `DICOM`, launcher), fixes permissions, restarts the service and prints its state, stderr tail and any new crash report |
| `dicom_test.sh [host] [port] [called_aet]` | Common DICOM check (before/after every scenario) | Needs `DicomTest/Test.dcm` next to it. Uses pynetdicom in its own venv (python3 3.7+, internet once). Defaults `127.0.0.1 1024 PD-CLOUD`. C-ECHO, C-STORE of the file, C-FIND study list; writes `DicomTest/result_<time>.txt`, exit code 0 = PASS. For C-FIND to list studies, C Find must be enabled on the auto-added `PDMDCTEST` node (see "Common checks", item 3) |

Requirement: `nltest.postdicom.com` must serve a valid certificate (`*.postdicom.com` wildcard, verified) and its `/wssRouterService/` must be running.

| Item | Value |
|---|---|
| Test server IP | |
| Certificate (wildcard / test CA) | |
| Router reachable (medic log) | |

---
## Summary

**Progress: 13/49 passed** (0 failed, 6 awaiting server log, 1 skipped, 29 not run)

![progress](progress.svg)

> **Server log note (2026-12-31, resolved):** Server logging works again (pod logs in `screenshots\*.log`, LogTime is UTC = local -3h, covering 10:35-11:42 UTC / 13:35-14:42 local). F05 is now verified by the log. F01, F03, F04 and B01 happened before the log window and stay Passed by user declaration (log lines not verified). The main pod log (`screenshots/test-main.log`, last entry 07:54 log time) does not cover the test window (log time 09:10-10:45, assuming UTC; local 12:10-13:45). Server logs may have been lost. The yellow tests (F01, F03, F04, F05, B01) were run and the Medic/platform records and DICOM/portal evidence are saved, but the server log evidence is missing. Once the server logs correctly, continue from here: re-check these five against the log (or re-run if the log is still missing), then continue with F06 and the rest of Branch 1.

🟩 passed with server log evidence (10; incl. F05, F06, B01) · 🟢 light green: passed without server log evidence, by user declaration (3: F01, F03, F04) · 🟥 failed (0) · 🟨 awaiting evidence/server log (6: C02, E02, E03, G01, G02, G05; used for tests run from now on whose server log is pending) · ⏭ skipped / not testable (1: F02, not counted) · ⬜ not run (29). After every test result, update the numbers above and `progress.svg` (1 test = 10 px; pass = green, pass without server log = light green `#a5d6a7`, awaiting server log = yellow, failed = red, rest = grey).

| Id | Scenario | Status |
|---|---|---|
| A01 | Medic reports OS / architecture | Passed |
| A02 | Rosetta: x64 process on Apple Silicon reports ARM64 | Passed |
| A03 | OS information refresh after restart | Passed |
| B01 | Auto net upgrade, Intel, macOS ≥ 14 (x64-net6 → x64-net10) | Passed |
| B02 | Auto net upgrade, Apple Silicon (arm64-net6 → arm64-net10) | Not run |
| B03 | Auto net upgrade blocked: macOS < 14 | Not run |
| B04 | Auto net upgrade blocked: OS unknown / unparsable | Not run |
| C01 | Arch migration via list, net6 (x64-net6 → arm64-net6) | Not run |
| C02 | Arch migration via list, net10 (x64-net10 → arm64-net10) | Run by user (awaiting evidence) |
| C03 | List migration rejected: Intel medic added by mistake | Not run |
| C04 | List migration rejected: architecture unknown | Not run |
| C05 | List removal after success | Not run |
| D01 | Arch + net together: list move, then auto upgrade on next request | Not run |
| D02 | Arch + net together: macOS < 14 stays on arm64-net6 | Not run |
| E01 | Settings change during a pending update | Passed |
| E02 | Settings change during a pending platform migration | Run by user (awaiting evidence) |
| E03 | Deferred settings applied after update | Run by user (awaiting evidence) |
| E04 | Settings change when no update is pending | Passed |
| F01 | Target CDN folder missing / empty | Passed (user declaration, no server log) |
| F02 | CDN timeout (60 s) | Skipped (not testable) |
| F03 | Missing `MinimumOSVersion` on upgrade target | Passed (user declaration, no server log) |
| F04 | Missing `ProcessorArchitecture` on a platform | Passed (user declaration, no server log) |
| F05 | GUID format mismatch in DB | Passed |
| F06 | Platform not found (response code 0) | Passed |
| G01 | Medic data kept after cross-arch update (DICOM, config, logs) | Run by user (awaiting evidence) |
| G02 | Service restarts after cross-arch replacement (permissions, signing, quarantine) | Run by user (awaiting evidence) |
| G03 | Update interrupted (medic stopped / network lost mid-download) | Not run |
| G04 | Medic offline during migration, comes back later | Not run |
| G05 | Version bump on a platform after migration | Run by user (awaiting evidence) |
| G06 | Admin panel shows correct platform / OS after a move | Not run |
| G07 | Admin panel save does not reset the new platform fields | Not run |
| G08 | Multiple medics in the list at once | Not run |
| G09 | Medic in list AND eligible for auto upgrade (list wins, one move per request) | Not run |
| G10 | New installation lands on the correct platform | Passed |
| G11 | No way back: net10 medic is never downgraded | Not run |
| G12 | Non-macOS medics (Windows / Ubuntu) unaffected | Passed |
| G13 | Pre-change medic (old build, no OS info) is unaffected | Not run |
| G14 | Concurrent GetConfig / Ping does not double-move | Not run |
| H01 | Migrator: Migrator happy path: LaunchAgent install → system LaunchDaemon | Not run |
| H02 | Migrator: Migrator on an already migrated Mac | Not run |
| H03 | Migrator: Migrator when MeDiC is not installed | Not run |
| H04 | Migrator: Cancel paths ("Later", admin password cancel) | Not run |
| H05 | Migrator: Rollback on failure | Not run |
| H06 | Migrator: Data untouched | Not run |
| H07 | Migrator: Multi-user / logout / reboot | Not run |
| H08 | Migrator: Concurrent runs (lock) | Not run |
| H09 | Migrator: Pkg re-install over an agent install | Not run |
| H10 | Migrator: Migrator app on a clean Mac (Gatekeeper) | Not run |
| H11 | Migrator: Migrator then medic update / platform migration | Not run |

---

## Common checks for every scenario (DICOM)

Run these in every scenario below **that changes or restarts the medic** (error / rejection / blocked / no-install / settings-only / UI scenarios have no DICOM line), both **before** the change (baseline) and **after** the medic finishes updating / moving. Record the result in each scenario's `DICOM` line and put the screenshots in that scenario's folder (`dicom-*.png`).

1. **Receive (C-STORE into the medic):** send a study from a modality or test tool (e.g. `storescu`) to the medic PACS port. Expected: study stored, visible in the medic and uploaded/forwarded as before.
2. **Send (C-STORE from the medic):** send a study from the medic to a remote PACS / the cloud. Expected: transfer completes, remote side has all images.
3. **Query / retrieve (optional but recommended):** C-ECHO, C-FIND and C-MOVE/C-GET against the medic. `dicom_test.sh` (in this folder) does C-ECHO + C-STORE + C-FIND of `DicomTest/Test.dcm` against `127.0.0.1:1024`, called AET `PD-CLOUD`.
   - **Prerequisite (C-FIND):** the first time a calling AE Title connects (e.g. `PDMDCTEST` from `dicom_test.sh`), the medic adds it automatically as a node in the PACS settings (Nodes list, e.g. `PDMDCTEST`, `127.0.0.1`). The new node does **not** have C-FIND enabled by default, so C-FIND returns 0 studies even though C-STORE works. Open the node (Edit Node → Advanced Settings → Supported DICOM Roles) and **enable C Find** (check `C Find SCP` / `C Find SCU`; in the test setup all roles were checked), save, then run the script again. Node settings are per medic, so repeat this on each new test machine.
4. Check the medic log for DICOM errors and the PACS port listening state (`PacsPortIsListening`).
5. For scenarios with a pending or interrupted update: also send/receive **during** the update and confirm no data is lost (queued items are delivered afterwards).
6. For cross-architecture moves (x64 → arm64): confirm DICOM libraries/plugins load on the new binary (no missing-library errors).

Status line format: `DICOM: Send OK / Receive OK` · `Fail (reason)` · `Not tested`.

---
## Preventing sleep during tests (UTM VMs + physical Macs)

A sleeping host pauses the UTM VM, and a sleeping Mac stops Medic's connection to the server. This invalidates timing-based tests (about 60 s GetConfig/Ping cycle).

**Host Mac (runs UTM):**
1. Run `bash <path>/disable_sleep.sh` with sudo: `sudo bash <path>/disable_sleep.sh` (no copy or `chmod` needed; the script keeps its own backup in `/tmp`). If Terminal cannot read the folder (e.g. `~/Downloads`), put the file somewhere readable such as `~/Desktop` first.
2. Keep the lid open and the charger plugged in. Alternatively run `caffeinate -dimsu` in a Terminal tab and leave it open.
3. Do not close the UTM window with the red button and do not use **Pause** on the VM (the toolbar pause icon).
4. When all tests are done: `sudo ./disable_sleep.sh restore`.

**Guest (macOS VM in UTM):**
1. Inside the VM run `sudo bash <path>/disable_sleep.sh` (same as the host, no copy needed).
2. System Settings → Lock Screen: "Start Screen Saver when inactive" = Never, "Turn display off" = Never, "Require password after screen saver" = Never.
3. System Settings → Battery / Energy (if shown): prevent automatic sleeping = on.
4. Some `pmset` options are not supported in a VM; the script ignores the errors.
5. When all tests are done: `sudo ./disable_sleep.sh restore`.

**Physical Intel Mac:** same as the host steps (1, 2, 4).

**Check:** `pmset -g | grep sleep` should show `sleep 0`. The Medic log must not show a gap longer than 60 s.

### After a VM restore / reboot / resume: hard-restart the Medic

After a snapshot restore or reboot the Medic can stay "Restarting" for minutes (stale clock, port 2500 still held). Run in the guest, every time:

```
sudo bash /tmp/restart_medic.sh
```

(`restart_medic.sh` is in this folder; copy it to `/tmp` or `~/Desktop`, not `~/Downloads`.) It syncs the clock, stops the service and any leftover MedicServer process, frees port 2500, starts the service and waits until 2500 is listening (max 90 s). Then wait for `Status = Online` in the DB / portal verify before starting the test. If the script reports port 2500 still in use, note the time and send the output.

---
## Fast test order (recommended)

Take a **snapshot of the Rosetta VM** (clean, on x64-net6, baseline recorded) and return to it for each branch.

**Setup (once):** server deployed; 4 CDN folders with `{Version}` content; 4 platforms in the DB (`MinimumOSVersion 14.0` on net10, `UpgradePlatformUuid`, `MigratePlatformUuid`); GUIDs in the **same format** as the existing `PlatformUuid`.

**Before recording starts (hold migrations):** set `MinimumOSVersion = 99.0` on **both net10 platforms** (x64-net10 and arm64-net10) so no Medic upgrades or migrates on its own. Take the baseline records (DB, DICOM) first. Then, for each test, set `MinimumOSVersion` back to `14.0` on **only the target platform that test needs**, so it is clear which test triggered the move. Do **not** edit the Medic's `OSVersion` / `ProcessorArchitecture` in the DB (a restart overwrites them). For F03 clear `MinimumOSVersion` instead of using 99.0. List migration (C01/C02) also checks the target's `MinimumOSVersion`, so set it to `14.0` on that target as well; without a `MigrateMedicList` entry nothing migrates.

**Hold baseline (done, Rosetta VM):** both net10 platforms at `MinimumOSVersion = 99.0`; the Medic (`OSVersion 27.2`, reported `ProcessorArchitecture ARM64`) stayed on `nltest_osx-x64-net6(Edited Live)` (`PlatformUuid Z9L4NW+4…`, `Version 2.0.1`) and DICOM verify succeeded (`screenshots\hold_baseline\minos_version_99.png`, Medic record: `screenshots\hold_baseline\medic_rosetta_hold.txt`, platforms: `screenshots\hold_baseline\platforms_hold.txt`). Not a B-series result, only proof that the hold works. Note: auto upgrade checks the architecture of the **platform** (x64 → x64), not the Medic's reported value, so the Rosetta Medic (reports ARM64) is still eligible for B01. List migration checks the **Medic's** reported architecture, so it matches `arm64-net6` (C01).

**Evidence for every step:**
1. Medic DB record (`PlatformUuid`, `OperatingSystem`, `Version`, `Status`).
2. The platform record(s) involved, including `MigrateMedicList`.
3. Server log line (`Medic platform migrated` / `upgraded` / `skipped` + `Reason`).
4. DICOM before and after: `dicom_test.sh` output + Medic log screenshot (`dicom-*.png` / `.txt`).

**Branch 1 – Rosetta VM (x64 process, ARM hardware, macOS 27.2)**
1. Broken targets first (medic eligible, target broken). Expect a `skipped` log and the medic stays: **F01** empty CDN folder, **F03** missing `MinimumOSVersion`, **F04** missing `ProcessorArchitecture`, **F05** GUID format mismatch, **F06** platform not found (code 0).
2. Fix the target, then **B01**: x64-net6 → x64-net10.
3. While the update is pending: change a setting (**E02**, **E03**).
4. After the update: **G01** data kept, **G02** service restarts, **G05** version bump.
5. Add the medic to the `MigrateMedicList` of x64-net10: **C02** x64-net10 → arm64-net10.

**Branch 2 – Rosetta VM, back to the snapshot**
1. Set `MinimumOSVersion = 99.0` on both net10 platforms (simulates "OS too low" without touching the medic's data).
2. Add the medic to the `MigrateMedicList` of x64-net6: **C01** moves to arm64-net6 and does **not** go to net10 (**D02**).
3. Set `MinimumOSVersion` back to `14.0`: **D01** / **G09** the next request moves to arm64-net10 (one move per request, list wins). Check that the UUID is gone from the list (**C05**).

**Branch 3 – arm64 native VM:** **B02** arm64-net6 → arm64-net10.

**Branch 4 – physical Intel Mac (macOS 11.7, no update expected)**
- **B03** OS < 14 stays on net6.
- **B04** set the medic's `OSVersion` to empty, then `Darwin 23.1.0`: stays, silently.
- **C03** add to the list: `skipped` (architecture mismatch), and no auto upgrade while listed.
- **C04** set `ProcessorArchitecture` to empty and add to the list: `skipped`.

**Last:** G03 (interrupted update), G04 (offline during migration), G08 (several medics in the list), G11 (no way back), G13 (old build), G14 (concurrent GetConfig / Ping), then the Migrator (H01–H11).

**Important:**
- A medic restarts itself after every update, and on start it reports its **real** `OSVersion` and `ProcessorArchitecture` to the server, which overwrites any value edited in the DB.
- So edit those DB values only on a medic that will **not** update afterwards (Branch 4). For "OS too low" on a medic that updates, use `MinimumOSVersion = 99.0` on the platform instead (Branch 2).
- Medics read the platform from the DB on every connection (about every 60 s). No restart is needed after a DB change.

---
## A. Information reporting

### A01 – Medic reports OS / architecture
- **Goal:** After start, `OtherInformation.OSVersion` is `major.minor` and `ProcessorArchitecture` is `ARM64` / `X64` for the real hardware.
- **Steps:** Started the medic on three machines (arm64 native VM, arm64 VM running the x64 pkg via Rosetta, physical x64 Mac 11.7.11) and read the DB record of each.
- **Expected:** Log `Medic OS information will be updated`; DB values correct (`ARM64` / `X64`).
- **Result:** arm64 native: `ARM64`, `27.2` OK. Rosetta: `ARM64`, `27.2` OK. x64 native (Big Sur): first run `ProcessorArchitecture` empty (Intel `hw.cputype` = 7 was not recognized), after the fix `X64`, `11.7` OK (`db_x64_updated.txt`).
- **DICOM (send / receive, before → after):** Send OK (study arrived on the tester's server, per tester) · Receive OK on arm64, Rosetta, x64 (`dicom_test.sh`: C-ECHO, C-STORE, C-FIND PASS; Medic log + result: `dicom-arm64.png` / `dicom-arm64.txt`, `dicom-rosetta.png` / `dicom-rosetta.txt`, `dicom-x64.png` / `dicom-x64.txt`)
- **Status:** Passed (3 platforms; x64 after fix)
- **Screenshots:** `screenshots\A01\` (`db_arm64.txt`, `db_rosetta.txt`, `db_x64.txt` = before fix, `db_x64_updated.txt` = after fix) · DICOM: `dicom-arm64.png` / `dicom-arm64.txt`, `dicom-rosetta.png` / `dicom-rosetta.txt`, `dicom-x64.png` / `dicom-x64.txt`
- **Notes:** Fix in `MedicAdapterContainer.GetMacProcessorArchitecture`: Intel reports `hw.cputype` 7 without the 64-bit flag, and the fallback excluded Darwin 20 (Big Sur).
### A02 – Rosetta: x64 process on Apple Silicon reports ARM64
- **Goal:** An x64 medic running on Apple Silicon reports the hardware architecture (`ARM64`).
- **Steps:** Installed the x64 (x64-net6) pkg on an Apple Silicon Mac with Rosetta; added the new platforms to the DB (no migration configuration); started the medic.
- **Expected:** Medic runs under Rosetta; DB `ProcessorArchitecture = ARM64` (hardware), not `X64`.
- **Result:** Medic runs. DB record shows `ProcessorArchitecture: ARM64`, `OSVersion: 27.2`. 
- **DICOM (send / receive, before → after):** Send OK (study arrived on the tester's server, per tester) · Receive OK on Rosetta (`dicom_test.sh`: C-ECHO, C-STORE, C-FIND PASS; Medic log + result: `dicom-rosetta.png` / `dicom-rosetta.txt`). C Find was enabled on the auto-added `PDMDCTEST` node first; before that C-FIND returned 0 (see "Common checks" item 3)
- **Status:** Passed (info reporting); DICOM receive/query OK
- **Screenshots:** `screenshots\A02\` (`db.txt` = DB record, `dicom-rosetta.png` / `dicom-rosetta.txt` = Medic log + `dicom_test.sh` result)
- **Notes:** `dicom_test.sh` ran against `127.0.0.1:1024`, called AET `PD-CLOUD`, file `DicomTest/test.dcm`. First C-FIND found 0 (C Find not yet enabled on the node), the retry found 1.

### A03 – OS information refresh after restart
- **Goal:** After an OS update or medic restart, new values replace old ones; unchanged values are not rewritten.
- **Steps:** Physical Intel Mac (11.7): medic restarted after the `GetMacProcessorArchitecture` fix; DB record read before and after.
- **Expected:** Changed values replace old ones (`ProcessorArchitecture` empty → `X64`); unchanged values (`OSVersion 11.7`) are not rewritten.
- **Result:** After the restart `ProcessorArchitecture` became `X64`, `OSVersion` stayed `11.7` (see A01 `db_x64.txt` → `db_x64_updated.txt`).
- **DICOM (send / receive, before → after):** Send OK (study arrived on the tester's server, per tester) · Receive OK on x64 (`dicom_test.sh`: C-ECHO, C-STORE, C-FIND PASS; Medic log + result: `dicom-x64.png` / `dicom-x64.txt`)
- **Status:** Passed (verified via the A01 physical Mac restart)
- **Screenshots:** `screenshots\A03\` (`dicom-x64.png` / `dicom-x64.txt` = Medic log + `dicom_test.sh` result); DB evidence: `screenshots\A01\db_x64*.txt`
- **Notes:** An OS version change after a real OS update was not tested; only the restart refresh.## B. Automatic net upgrade (net6 → net10, same architecture)

### B01 – Intel, macOS ≥ 14 (x64-net6 → x64-net10)
- **Steps:**
- **Expected:** Log `Medic platform upgraded`; `Status = Updating`, update delivered, new version reported.
- **Result:** Observed (unplanned, during F05 setup): Rosetta VM Medic upgraded x64-net6 → x64-net10. Medic log: net10 files downloaded and moved at 12:38:55, `Updated` sent, Medic restarted 12:39:30 and sent `Started`. DB: `PlatformUuid` = `Je4anB2K…`, `Version 2.0.1`, `Status 2`. Server log line `Medic platform upgraded` not verified.
- **DICOM (send / receive, before → after):** before not tested → after PASS (12:56: C-ECHO, C-STORE, C-FIND OK; portal verify succeeded)
- **Status:** Passed (server log verified on the clean re-run 15:07 local: `Medic platform upgraded` + `Updated`; Medic records of that run still to be added)
- **Screenshots:** `screenshots\B01\server_log_upgraded_run2.txt`, `screenshots\B01\medic_rosetta_after.txt`, `medic_update_log.rtf`, `verify_succeeded_after.png`, `dicom_after_result.txt`, `dicom_after_assoc_log.png`
- **Notes:** No DICOM "before" and no E02/E03 or G01/G02/G05 checks, so a clean B01 re-run is still needed if the server log or those checks are required. See F05.

### B02 – Apple Silicon (arm64-net6 → arm64-net10)
- **Steps:**
- **Expected:**
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\B02\`
- **Notes:**

### B03 – Blocked: macOS < 14
- **Steps:**
- **Expected:** Medic stays on net6, no log entry.
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\B03\`
- **Notes:**

### B04 – Blocked: OS unknown / unparsable
- **Steps:** Empty `OSVersion`, and a value like `Darwin 23.1.0`.
- **Expected:** Medic stays, silently.
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\B04\`
- **Notes:**

## C. Architecture migration via `MigrateMedicList`

### C01 – net6 (x64-net6 → arm64-net6)
- **Steps:**
- **Expected:** Log `Medic platform migrated`; update delivered; UUID removed from list.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\C01\`
- **Notes:**

### C02 – net10 (x64-net10 → arm64-net10)
- **Steps:**
- **Expected:**
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Run by user 2026-12-31 (update run 15:07 local), awaiting Medic record / server log evidence; not counted in passed
- **Screenshots:** `screenshots\C02\`
- **Notes:**

### C03 – Rejected: Intel medic added by mistake
- **Steps:**
- **Expected:** Log `Medic platform migration skipped` (architecture mismatch); medic stays; no auto upgrade while listed.
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\C03\`
- **Notes:**

### C04 – Rejected: architecture unknown
- **Steps:**
- **Expected:**
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\C04\`
- **Notes:**

### C05 – List removal after success
- **Steps:**
- **Expected:** UUID removed only after the medic save succeeded; no `could not be removed` log.
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\C05\`
- **Notes:**

## D. Architecture and net change together

### D01 – List move, then auto upgrade on the next request
- **Steps:** Apple Silicon medic on x64-net6, macOS ≥ 14, in the list.
- **Expected:** First request → arm64-net6; next request → arm64-net10. Never both in one request.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\D01\`
- **Notes:**

### D02 – macOS < 14 stays on arm64-net6
- **Steps:**
- **Expected:**
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\D02\`
- **Notes:**

## E. Settings during update / migration

### E01 – Settings change during a pending update
- **Steps:** Version mismatch or `Status = Updating`; change a setting in the admin panel (arm64 native, Rosetta and x64 physical Medic).
- **Expected:** Log `UpdateSettings is not forwarded because medic update is pending`.
- **Result:** Passed on all 3 machines (per tester). DB records after the change: arm64 native `Medic-arm64-native` (Status 1), Rosetta `Medic-rosetta` (Status 2), x64 physical `x64-fiziksel` (Status 2); all `Version 2.0.1`, correct `ProcessorArchitecture` / `OSVersion`.
- **DICOM (send / receive, before → after):** Send OK (study arrived on the tester's server, per tester) · Receive OK on arm64, Rosetta, x64 (`dicom_test.sh`: C-ECHO, C-STORE, C-FIND PASS; Medic log + result: `dicom-arm64.png` / `dicom-arm64.txt`, `dicom-rosetta.png` / `dicom-rosetta.txt`, `dicom-x64.png` / `dicom-x64.txt`)
- **Status:** Passed
- **Screenshots:** `screenshots\E01\` (`arm64.txt`, `rosetta.txt`, `x64.txt` = Medic DB records) · DICOM: `dicom-arm64.png` / `dicom-arm64.txt`, `dicom-rosetta.png` / `dicom-rosetta.txt`, `dicom-x64.png` / `dicom-x64.txt`
- **Notes:** The files are DB records only; the server log line `UpdateSettings is not forwarded...` is not attached.

### E02 – Settings change during a pending platform migration
- **Steps:** Medic is in the list (migration possible, not yet executed); change a setting.
- **Expected:**
- **Result:**
- **Status:** Run by user 2026-12-31 (update run 15:07 local), awaiting Medic record / server log evidence; not counted in passed
- **Screenshots:** `screenshots\E02\`
- **Notes:**

### E03 – Deferred settings applied after update
- **Steps:**
- **Expected:** After the update, the medic has the settings made during the update.
- **Result:**
- **Status:** Run by user 2026-12-31 (update run 15:07 local), awaiting Medic record / server log evidence; not counted in passed
- **Screenshots:** `screenshots\E03\`
- **Notes:**

### E04 – Settings change when nothing is pending
- **Steps:** Rosetta medic, no update pending; changed a setting (Description) in the admin panel.
- **Expected:** Forwarded immediately, as before.
- **Result:** Description changed from `Medic-rosetta` (E01 record) to `Medic-rosetta-test` in the DB; other fields unchanged (`Version 2.0.1`, `ARM64`, `27.2`, same `PlatformUuid`). No "not forwarded" deferral was observed by the tester.
- **DICOM (send / receive, before → after):** Send OK (study arrived on the tester's server, per tester) · Receive OK on Rosetta (`dicom_test.sh`: C-ECHO, C-STORE, C-FIND PASS; Medic log + result: `dicom-rosetta.png` / `dicom-rosetta.txt`)
- **Status:** Passed (DB change confirmed; forwarding to the medic not verified from a log)
- **Screenshots:** `screenshots\E04\` (`rosetta.txt` = DB record after the change) · DICOM: `dicom-rosetta.png` / `dicom-rosetta.txt`
- **Notes:** To fully confirm forwarding, check the medic/server log for the settings update arriving at the medic (and the absence of `UpdateSettings is not forwarded`).

## F. Failure / configuration cases

### F01 – Target CDN folder missing / empty
- **Expected:** Log `target file list is empty`; medic stays; retry on next connect.
- **Result:** Medic stayed on x64-net6 (see Notes).
- **Status:** Passed by user declaration (server log lines were lost and not verified).
- **Screenshots:** `screenshots\F01\medic_rosetta_after.txt`
- **Notes:** Setup: x64-net10 `Version=9.9.9` (not on CDN), `MinimumOSVersion=14.0`. Medic restarted 12:29; after it the Medic is still on x64-net6, `Version 2.0.1`, `Status 2`. Server log line (`target file list is empty`) not verified.

### F02 – CDN timeout (60 s)
- **Expected:** Listing times out after 60 s; no update, or empty list handled like F01.
- **Result:** Not tested. A CDN timeout cannot be forced from the Medic/DB side (needs the server pod's CDN access blocked or delayed > 60 s).
- **Status:** Skipped (not testable on this environment; not counted)
- **Screenshots:** none
- **Notes:** Code review (`MedicPlatformResolver.GetFileList`, `t.Wait(60000)`): on timeout the method returns whatever is in `fileList` without checking whether the task completed. Empty list behaves like F01 (`target file list is empty`). A **partially filled list is not detected** and could start an update with missing files (potential bug, report to dev).

### F03 – Missing `MinimumOSVersion` on upgrade target
- **Expected:** Auto upgrade disabled, error logged.
- **Result:** Medic stayed on x64-net6 (see Notes).
- **Status:** Passed by user declaration (server log lines were lost and not verified).
- **Screenshots:** `screenshots\F03\platform_x64net10_before.txt`, `screenshots\F03\medic_rosetta_after.txt`
- **Notes:** Setup 12:33: x64-net10 `MinimumOSVersion=""`, `Version 2.0.1`. After the restart (~12:35) the Medic is still on x64-net6, `Status 2`. Server log line (`Upgrade target platform must define MinimumOSVersion.`) not verified.

### F04 – Missing `ProcessorArchitecture` on a platform
- **Expected:** Moves to/from it rejected, error logged.
- **Result:** Medic stayed on x64-net6 (see Notes).
- **Status:** Passed by user declaration (server log lines were lost and not verified).
- **Screenshots:** `screenshots\F04\platform_x64net10_before.txt`, `screenshots\F04\medic_rosetta_after.txt`
- **Notes:** Setup 12:36: x64-net10 `ProcessorArchitecture=""`, `MinimumOSVersion=14.0`. After the restart the Medic is still on x64-net6, `Status 2`. Server log line (architecture-mismatch `skipped`) not verified.

### F05 – GUID format mismatch in DB
- **Expected:** Platform not found or list never matches.
- **Result:** Attempt 1 (12:39): `UpgradePlatformUuid` as BinData subtype 4 (same bytes) was still resolved and the Medic upgraded to x64-net10 (this became the observed B01). Attempt 2 (~13:28, after snapshot restore): `UpgradePlatformUuid = BinData(3,"nBruJYodRxiMel/ZAdvTag==")` (subtype 3, bytes swapped), x64-net10 `MinimumOSVersion 14.0`. Medic restarted, did NOT move: still x64-net6, `Version 2.0.1`, `Running`; portal verify succeeded. Server log: `platform upgrade skipped ... Reason: Target platform not found.` x65 (10:36-11:42 UTC).
- **Status:** Passed (Passed by user declaration (server log lines were lost and not verified).)
- **Screenshots:** `screenshots\F05\server_log_target_not_found.txt`, `screenshots\F05\attempt2_records.txt`, `attempt2_verify_succeeded.png`, `attempt2_portal_medic_list_running.png`; attempt 1: `attempt1_subtype4_platform_x64net6.txt`, `attempt1_subtype4_medic_after_UPGRADED.txt`
- **Notes:** Finding: subtype 4 with the same bytes is accepted as the same GUID (not a failure case); a byte-swapped subtype 3 GUID is not found and blocks the upgrade.

### F06 – Platform not found (response code 0)
- **Expected:** `Medic platform not found` error logged; no update.
- **Result:** 14:53 (setup + Medic restart): x64-net6 `UpgradePlatformUuid` = random GUID not in any platform (`3q2+796tvu/erb7v3q2+7w==`), x64-net10 `MinimumOSVersion 14.0`. Rosetta Medic restarted; it stayed on x64-net6 (`Version 2.0.1`, `Running`, updated 14:53:46). Portal verify succeeded before and after.
- **Status:** Passed (server log verified: `Target platform not found`, To `efbeadde-adde-efbe-dead-beefdeadbeef`, 11:53 UTC)
- **Screenshots:** `screenshots\F06\server_log_target_not_found.txt`, `screenshots\F06\before_verify_succeeded.png`, `after_verify_succeeded.png`, `after_portal_medic_list_running.png`
- **Notes:** No VM restore needed (Medic already on x64-net6). The downloaded pod logs end at 11:42 UTC (14:42 local), so the 14:53 local (11:53 UTC) restart is not in them yet; check again with a newer log for LogTime ~11:53 (UTC) / 14:53 local, Medic UUID `67e02356-78e5-4a05-86f1-0b033423498d`.

## G. Additional scenarios

### G01 – Medic data kept after cross-arch update
- **Check:** `DICOM` data, `Configurations.xml`, `Log`, database/settings remain.
- **Result:**
- **DICOM (send / receive, before → after):** Update run, after: PASS (C-ECHO/C-STORE/C-FIND OK, `screenshots\G01\dicom_result_151725.txt`)
- **Status:** Run by user 2026-12-31 (update run 15:07 local), awaiting Medic record / server log evidence; not counted in passed
- **Screenshots:** `screenshots\G01\dicom_result_151725.txt`
- **Notes:**

### G02 – Service restarts after cross-arch replacement
- **Check:** Permissions, signing, Gatekeeper/quarantine, launchd service up, PACS port listening.
- **Result:**
- **DICOM (send / receive, before → after):** Update run, after: PASS (C-ECHO/C-STORE/C-FIND OK, `screenshots\G01\dicom_result_151725.txt`)
- **Status:** Run by user 2026-12-31 (update run 15:07 local), awaiting Medic record / server log evidence; not counted in passed
- **Screenshots:** `screenshots\G02\`
- **Notes:**

### G03 – Update interrupted
- **Steps:** Stop the medic or cut the network mid-download.
- **Expected:** Medic recovers and retries on next connect; no corrupted install.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\G03\`
- **Notes:**

### G04 – Medic offline during migration
- **Steps:** Add to list while the medic is off; start it later.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\G04\`
- **Notes:**

### G05 – Version bump after migration
- **Steps:** Raise `Version` on the new platform.
- **Expected:** Normal update on the same platform.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Run by user 2026-12-31 (update run 15:07 local), awaiting Medic record / server log evidence; not counted in passed
- **Screenshots:** `screenshots\G05\`
- **Notes:**

### G06 – Admin panel shows correct platform / OS
- **Check:** `OperatingSystem` equals the target platform `Name` after a move.
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\G06\`
- **Notes:**

### G07 – Admin panel save keeps the new platform fields
- **Steps:** Edit and save a platform in the admin panel; re-check `Upgrade/MigratePlatformUuid`, `MigrateMedicList`, `MinimumOSVersion`, `ProcessorArchitecture`.
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\G07\`
- **Notes:**

### G08 – Multiple medics in the list
- **Expected:** All move; each removed after its own success; no lost list edits.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\G08\`
- **Notes:**

### G09 – Listed medic also eligible for auto upgrade
- **Expected:** List migration only in that request; auto upgrade next request.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\G09\`
- **Notes:**

### G10 – New installation
- **Steps:** Fresh install from the x64 and arm64 installers on three Macs: arm64 native (27.2), arm64 running the x64 pkg via Rosetta (27.2), physical Intel (11.7).
- **Expected:** Registers on the matching net6 platform; upgrades to net10 when eligible.
- **Result:** arm64 native → `nltest_osx-arm64-net6`. Rosetta (x64 pkg) → `nltest_osx-x64-net6`. Intel 11.7 → `nltest_osx-x64-net6` (stays net6, correct: macOS < 14). All `Version 2.0.1`, correct `ProcessorArchitecture` / `OSVersion`.
- **DICOM (send / receive, before → after):** Send OK (study arrived on the tester's server, per tester) · Receive OK on arm64, Rosetta, x64 (`dicom_test.sh`: C-ECHO, C-STORE, C-FIND PASS; Medic log + result: `dicom-arm64.png` / `dicom-arm64.txt`, `dicom-rosetta.png` / `dicom-rosetta.txt`, `dicom-x64.png` / `dicom-x64.txt`)
- **Status:** Passed (registration on the matching platform); net10 upgrade not observed
- **Screenshots:** `screenshots\G10\` (`arm64.txt`, `rosetta.txt`, `x64.txt` = DB records) · DICOM: `dicom-arm64.png` / `dicom-arm64.txt`, `dicom-rosetta.png` / `dicom-rosetta.txt`, `dicom-x64.png` / `dicom-x64.txt`
- **Notes:** arm64 native (27.2, eligible) and Rosetta (27.2) are still on net6 in these records, so the "upgrades to net10 when eligible" part is not shown here; covered by B01/B02. Rosetta and the Intel Mac share the same `PlatformUuid`, which is expected since both use the x64-net6 platform.

### G11 – No way back
- **Expected:** net10 medic is never moved back to net6 / x64 automatically.
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\G11\`
- **Notes:**

### G12 – Non-macOS medics unaffected
- **Check:** Windows and Ubuntu medics keep their platform and updates.
- **Result:** No effect observed on Windows / Ubuntu medics during the test period (per tester): platform and updates unchanged.
- **Status:** Passed
- **Screenshots:** `screenshots\G12\`
- **Notes:** Based on tester observation; no screenshots attached.

### G13 – Pre-change medic (old build, no OS info)
- **Expected:** Behaviour unchanged; no move until it reports OS info.
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\G13\`
- **Notes:**

### G14 – Concurrent GetConfig / Ping
- **Expected:** Only one platform move; no duplicate update or inconsistent state.
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\G14\`
- **Notes:**

## H. Service migrator (LaunchAgent → LaunchDaemon, `PostDICOM Service Upgrade.app`)

### H01 – Migrator happy path: LaunchAgent install → system LaunchDaemon
- **Steps:** Install with an old (LaunchAgent) pkg, run `PostDICOM Service Upgrade.app`, press Update, enter admin password.
- **Expected:** Success dialog; `/Library/LaunchAgents/postdicom.medic.plist` gone; `/Library/LaunchDaemons/postdicom.medic.plist` present (root:wheel 644); one MedicServer process; log `SUCCESS` in `/var/log/postdicom-migration.log`; backup folder `migration-backup-<timestamp>` created.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\H01\`
- **Notes:**

### H02 – Migrator on an already migrated Mac
- **Steps:** Run the app again.
- **Expected:** Dialog "already runs as a system service"; nothing changed.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\H02\`
- **Notes:**

### H03 – Migrator when MeDiC is not installed
- **Steps:** Run on a Mac without `/Applications/PostDICOM/MedicServer/MedicServer`.
- **Expected:** Dialog "not installed"; nothing changed.
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\H03\`
- **Notes:**

### H04 – Cancel paths ("Later", admin password cancel)
- **Steps:** Press Later; separately cancel the password prompt.
- **Expected:** Nothing changed; service keeps running as before.
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\H04\`
- **Notes:**

### H05 – Rollback on failure
- **Steps:** Force a failure (e.g. break the embedded plist / make the new service crash within 10 s).
- **Expected:** Log `ROLLBACK`; old agent and wrapper restored; service running again; failure dialog shows the log path. Exit code 1 (3 only if the old service cannot restart).
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\H05\`
- **Notes:**

### H06 – Data untouched
- **Steps:** Compare `Configurations.xml`, databases, `DICOM`, `Log` before and after.
- **Expected:** No changes under `/Applications/PostDICOM` data.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\H06\`
- **Notes:**

### H07 – Multi-user / logout / reboot
- **Steps:** Log out, switch user, reboot.
- **Expected:** Service runs without any user logged in and for all users; starts at boot.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\H07\`
- **Notes:**

### H08 – Concurrent runs (lock)
- **Steps:** Start the migrator twice at the same time.
- **Expected:** Second run reports "Another migration is already running".
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\H08\`
- **Notes:**

### H09 – Pkg re-install over an agent install
- **Steps:** Run the new pkg on top of an old LaunchAgent install.
- **Expected:** Postinstall migrates automatically (agent removed from all user sessions, daemon installed). Note: normal installs are blocked when already installed; record the exact behaviour here.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\H09\`
- **Notes:**

### H10 – Migrator app on a clean Mac (Gatekeeper)
- **Steps:** Download the zip, unzip, double-click on a Mac without developer tools; also on macOS 10.15 if available.
- **Expected:** Opens without a warning (signed + notarized + stapled).
- **Result:**
- **Status:** Not run
- **Screenshots:** `screenshots\H10\`
- **Notes:**

### H11 – Migrator then medic update / platform migration
- **Steps:** After H01, trigger a medic update and an arch/net migration.
- **Expected:** Update replaces files and the daemon restarts normally; DICOM send/receive works.
- **Result:**
- **DICOM (send / receive, before → after):** Not tested
- **Status:** Not run
- **Screenshots:** `screenshots\H11\`
- **Notes:**
