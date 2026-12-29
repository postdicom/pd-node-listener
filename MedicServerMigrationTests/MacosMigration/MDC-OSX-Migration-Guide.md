# Medic macOS Migration Guide (x64 / arm64 – net6 / net10)

## 1. Goal

All macOS medics are currently linked to a single macOS platform. After the migration there are **4 macOS platforms**:

| Platform | Architecture | Runtime |
|---|---|---|
| `macos-x64-net6` | x64 | net6 |
| `macos-x64-net10` | x64 | net10 |
| `macos-arm64-net6` | arm64 | net6 |
| `macos-arm64-net10` | arm64 | net10 |

Transitions:
- **net6 → net10**: **automatic**, same architecture, only if the medic's macOS version is **certainly** ≥ the target's `MinimumOSVersion`.
- **x64 → arm64**: **manual**, only for medics listed in `MigrateMedicList`.
- If anything is unknown or invalid, the medic **stays where it is**. A medic must never receive a wrong or incomplete version.

---

## 2. Data Model

### `MedicPlatforms` (new fields)

| Field | Type | Set on | Purpose |
|---|---|---|---|
| `ProcessorArchitecture` | string | all 4 | `x64` or `arm64`. Used by the architecture checks |
| `MinimumOSVersion` | string | net10 platforms (`14.0`) | Minimum macOS version required to **enter** this platform (auto or list). **Required** on an upgrade target |
| `UpgradePlatformUuid` | Guid | net6 platforms | Automatic upgrade target (net10, same architecture) |
| `MigratePlatformUuid` | Guid | x64 platforms | Target for listed medics (arm64, same runtime) |
| `MigrateMedicList` | List&lt;Guid&gt; | x64 platforms | Medic UUIDs to move to `MigratePlatformUuid`. A UUID is removed after a successful move |

Existing fields used: `Version`, `VersionPathPrefix` (CDN path = `VersionPathPrefix/Version`).

### Medic side (`Medic.OtherInformation`)
`PlatformUuid`, `Version`, `OSVersion`, `ProcessorArchitecture`, `OperatingSystem`.

`OSVersion` and `ProcessorArchitecture` are sent by the medic in the `Started` message (`MedicAdapterContainer.GetStartedParameter`, macOS only) **once per medic start**. The server saves them only when non-empty and changed (log: `Medic OS information will be updated`). So after a medic update/restart the values refresh; a medic that never restarts keeps its old values.

What the medic reports (macOS):
- `OSVersion`: **`major.minor`** only (e.g. `14.5`, `15.0`, `26.0`). Sources in order: `kern.osproductversion`, `SystemVersion.plist`, `sw_vers -productVersion`. The `10.16` compatibility value is ignored and the value must be consistent with the Darwin kernel version. Empty (`""`) if it cannot be determined with certainty.
- `ProcessorArchitecture`: `ARM64` or `X64` (the server normalizes case) of the **real hardware** (`hw.optional.arm64`, `sysctl.proc_translated`, `hw.cputype`; Rosetta is detected). Empty if uncertain. It never guesses.
- Non-macOS medics send nothing.

---

## 3. Server Logic (`MedicPlatformResolver`, called from GetConfig and Ping)

**At most one platform move per request.**

1. Platform not found → response code `0` ("Medic platform not found", error logged). Deleted medic → no action.
2. If the medic UUID is in the current platform's `MigrateMedicList` → **list migration only** (no upgrade in this request).
3. Otherwise → **automatic upgrade** check.
4. If the platform changed → update is **always** sent with the new platform's file list. Otherwise, update is sent only if the medic `Version` ≠ the platform `Version`.

### List migration requires
- The target exists, matches `MigratePlatformUuid`, and is not the current platform.
- The target has a non-empty `Version` and `VersionPathPrefix`.
- The medic `OSVersion` satisfies the target's `MinimumOSVersion` (if set).
- The medic's reported `ProcessorArchitecture` equals the target's `ProcessorArchitecture`. An unknown architecture is rejected.

### Automatic upgrade requires
- `UpgradePlatformUuid` is set.
- The target has `MinimumOSVersion` and the medic `OSVersion` is ≥ it. If the OS is too low or unknown, the medic stays **silently** (no log).
- The target is valid: same checks as list migration.
- The source and target `ProcessorArchitecture` are equal.

### Common to both
- The target CDN file list (`VersionPathPrefix/Version`) must be **non-empty**. The CDN call has a **60 s timeout**. An empty list or timeout logs `… target file list is empty` and the medic stays.
- The medic save must succeed. Only then, for list migration, is the UUID removed from the list.
- On a move the server sets `OtherInformation.PlatformUuid = target.PlatformUuid` and `OtherInformation.OperatingSystem = target.Name` (the platform `Name` is shown as the medic's OS in the admin panel).
- On failure the medic stays and the reason is logged. The next connect retries.
- Log strings to search: `Medic platform migrated` / `Medic platform upgraded` (success), `Medic platform migration skipped` / `Medic platform upgrade skipped` (+ `Reason`), `… could not be saved`, `Medic could not be removed from MigrateMedicList`.

### After the move (update delivery)
- On `GetConfig`/`Ping`, if the platform changed or `medic.Version ≠ platform.Version`, the server sets the medic `Status = Updating` and returns response code `2` with `{Version, FileList}`. When the medic finishes, it sends `Updated`, the server stores the new `Version` and sets `Status = NotAvailable` until the medic reconnects.
- **Settings are deferred while an update is pending** (`IsUpdatePending`): `UpdateSettings` messages forwarded to the medic are dropped (log: `UpdateSettings is not forwarded because medic update is pending … Reason`) and applied after the update. Pending means: status `Updating`, platform not found, version mismatch, or a migration/upgrade that is currently possible.
- A medic that moved platform but is still on its old binary keeps asking for the update on every connect until it succeeds.

### Accepted values
- `MinimumOSVersion` and `OSVersion` must match `^\d+(\.\d+){0,3}$` (1–4 numeric segments; a single number gets `.0`, so `14` = `14.0`). Comparison is numeric (`14.10` > `14.9`).
- A target with a blank `MinimumOSVersion` accepts any OS for **list migration**, but an **upgrade** target must define it.
- Unknown/empty `OSVersion` is rejected only when the target has a `MinimumOSVersion`: upgrade stays silent, list migration logs `migration skipped`.
- `OSVersion` must be a **plain numeric** version (`14`, `14.2`, `14.2.1`). Values like `Darwin 23.1.0`, `macOS 14.2` or `14.2 (23C64)` are rejected, so the medic stays.
- Architecture values: `arm64`/`aarch64` → arm64; `x64`/`x86_64`/`amd64` → x64. Anything else is unknown.

---

## 4. CDN Structure

```plaintext
medic/
├── macos-x64-net6/{Version}/...
├── macos-x64-net10/{Version}/...
├── macos-arm64-net6/{Version}/...
└── macos-arm64-net10/{Version}/...
```

- Upload the `{Version}` folder **before** changing a platform's `Version`. An empty list blocks platform moves. For medics already on the platform, it results in an empty update.

---

## 5. Database Configuration (final state)

| Platform | `VersionPathPrefix` | `ProcessorArchitecture` | `MinimumOSVersion` | `UpgradePlatformUuid` | `MigratePlatformUuid` | `MigrateMedicList` |
|---|---|---|---|---|---|---|
| macos-x64-net6 | `medic/macos-x64-net6` | `x64` | – | x64-net10 | arm64-net6 | medic UUIDs |
| macos-x64-net10 | `medic/macos-x64-net10` | `x64` | `14.0` | – | arm64-net10 | medic UUIDs |
| macos-arm64-net6 | `medic/macos-arm64-net6` | `arm64` | – | arm64-net10 | – | – |
| macos-arm64-net10 | `medic/macos-arm64-net10` | `arm64` | `14.0` | – | – | – |

Rules:
- Reuse the existing macOS platform record (same GUID) as `macos-x64-net6`. Existing medics then need no DB update. Create the other 3 with new GUIDs.
- net10 platforms have no `UpgradePlatformUuid`, and arm64 platforms have no `MigratePlatformUuid`. There is no automatic way back.
- Write GUIDs (`UpgradePlatformUuid`, `MigratePlatformUuid`, list entries) in **the same format** as the existing `PlatformUuid` field (BinData subtype / string). If the format differs, the platform is not found or the list never matches.

---

## 6. Rollout Plan

### Phase 1 – Server deploy + info-gathering medic release
- [ ] Deploy the server **without any DB change**. Missing fields use their defaults (empty), so behavior is unchanged for all platforms (macOS and others).
- [ ] Release the info-gathering medic version, which reports:
  - `OSVersion` as plain numeric (e.g. `sw_vers -productVersion` → `14.2.1`).
  - `ProcessorArchitecture` of the **hardware**, not the process. Under Rosetta, the process reports x64. Use e.g. `sysctl -n hw.optional.arm64`.
- [ ] Wait 2–3 days, then verify the reported `OSVersion` and `ProcessorArchitecture` values in the admin panel.

### Phase 2 – Switch day (in this exact order)
Platforms are read from the DB on every medic connection, so each step takes effect immediately.

1. [ ] **CDN:** upload all 4 folders with their `{Version}` content.
2. [ ] **Create 3 new platforms** (`x64-net10`, `arm64-net6`, `arm64-net10`):
   - Set `VersionPathPrefix`, `Version` and `ProcessorArchitecture`.
   - Set `MinimumOSVersion = 14.0` on net10.
   - No medic is linked yet, so there is no effect.
3. [ ] **Update the existing macOS platform** (it becomes `x64-net6`). Set `VersionPathPrefix`, `Version` and `ProcessorArchitecture = x64` in a **single save**.
4. [ ] **Enable automatic upgrade:** set `UpgradePlatformUuid` on `x64-net6` (→ x64-net10) and `arm64-net6` (→ arm64-net10).
5. [ ] **Prepare list migration:** set `MigratePlatformUuid` on `x64-net6` (→ arm64-net6) and `x64-net10` (→ arm64-net10). Leave `MigrateMedicList` empty.
6. [ ] Installers (x64 / arm64) install **net6** and register with the matching net6 platform. If the OS is ≥ 14, the medic is upgraded to net10 on its next config request.

### Phase 3 – Staged arm64 migration
- [ ] Choose medics whose reported `ProcessorArchitecture` is arm64.
- [ ] Add 1–2 test medic UUIDs to the `MigrateMedicList` of the platform **they are currently on**.
- [ ] Verify the test medics:
  - The medic updates, restarts and reports the new version.
  - The UUID is removed from the list.
  - On the next request, an `arm64-net6` medic with OS ≥ 14 moves to `arm64-net10`.
- [ ] Continue in small batches, during low traffic (list updates are read-modify-write).
- [ ] Watch for medics that stay in a list. While listed, they are **not** auto-upgraded, and the reason is logged on every connect. Remove them from the list if they cannot move.

### Monitoring (logs)
- Success: `Medic platform migrated`, `Medic platform upgraded`.
- Errors:
  - `Medic platform migration skipped`
  - `Medic platform upgrade skipped`
  - `skipped, target file list is empty`
  - `could not be saved`
  - `could not be removed from MigrateMedicList`
- Configuration error: `Medic platform not found` (response code 0).

---

## 7. Flow Example

```mermaid
flowchart LR
	A["x64-net6"] -- "auto: OS ≥ 14" --> B["x64-net10"]
	A -- "list + arch arm64" --> C["arm64-net6"]
	B -- "list + arch arm64" --> D["arm64-net10"]
	C -- "auto: OS ≥ 14 (next request)" --> D
```

**Stage 1 (Phase 2 complete, lists empty).** All medics are on x64-net6:
- OS ≥ 14 → x64-net10. Apple Silicon machines run it under Rosetta.
- Otherwise → stay on x64-net6.

**Stage 2 (Phase 3).** Listed arm64 medics move to arm64 and keep their runtime:
- x64-net6 → arm64-net6. On the next request, if the OS is ≥ 14 → arm64-net10.
- x64-net10 → arm64-net10.

---

## 8. Scenario Matrix

| Medic | Current platform | In list | Result |
|---|---|---|---|
| Intel, OS unknown | x64-net6 | no | stays x64-net6 |
| Intel, macOS 13.6 | x64-net6 | no | stays x64-net6 |
| Intel, macOS 14.5 | x64-net6 | no | x64-net10 |
| Any, `OSVersion = "Darwin 23.1.0"` | x64-net6 | no | stays x64-net6 |
| Apple Silicon, macOS 14.5 | x64-net6 | no | x64-net10 (Rosetta) |
| Apple Silicon, macOS 14.5 | x64-net6 | yes | arm64-net6, then arm64-net10 on next request |
| Apple Silicon, macOS 13.4 | x64-net6 | yes | arm64-net6 (stays net6) |
| Apple Silicon | x64-net10 | yes | arm64-net10 |
| Apple Silicon, architecture unknown | x64-net6 | yes | stays, error logged, no auto upgrade while listed |
| Intel added to list by mistake (reports x64) | x64-net6 | yes | stays (architecture mismatch), error logged |
| New install, macOS 15 | x64-net6 / arm64-net6 | – | matching net10 on next request |
| Target CDN folder missing | any | any | stays, error logged |

---

## 9. Risks & Precautions

| Risk | Impact | Precaution |
|---|---|---|
| Medic reports process architecture under Rosetta | Apple Silicon appears as x64, so list migration is rejected (safe) | Medic must report the hardware architecture |
| Medic reports wrong architecture as arm64 | x64 machine receives arm64 binaries | Verify reported values in Phase 1; start with test medics |
| `OSVersion` not plain numeric | Medic never upgrades (safe but stuck) | Verify the format in Phase 1 |
| `MinimumOSVersion` missing on a net10 target | Auto upgrade disabled, error logged | Set it before `UpgradePlatformUuid` (Phase 2 order) |
| `ProcessorArchitecture` missing on a platform | Moves to/from it are rejected, error logged | Set it on all 4 platforms |
| GUID stored in a different format | Platform not found / list never matches | Use the same format as `PlatformUuid` |
| Admin panel saves the full platform record | New fields may be reset | Edit the new fields directly in the DB; re-check after admin edits |
| Concurrent list edit | A change may be lost | Edit during low traffic; re-check |
| Cross-architecture binary replacement on the Mac | Medic fails to restart | Test x64 → arm64 update on a real Mac (permissions, signing, quarantine) |

---

## 10. Rollback

- **Stop automatic upgrades:** clear `UpgradePlatformUuid` on the net6 platforms.
- **Stop list migration:** clear `MigratePlatformUuid` or `MigrateMedicList`.
- **Move a medic back:** change the medic's `OtherInformation.PlatformUuid` directly in the DB.
  - The update is sent only if its `Version` differs from the target platform's.
  - If moving back to net6, first clear that net6 platform's `UpgradePlatformUuid`. Otherwise the medic is upgraded again on the next request.
- Do not delete platform records until all medics are verified.
