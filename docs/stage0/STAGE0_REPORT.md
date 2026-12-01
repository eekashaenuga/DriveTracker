# Stage 0 report — data model and backup V2

Branch `feature/v1.3-stage0-data` (from tag `v1.2.0`, which is untouched).
Version **1.3.0+4**, schema **V7**, backup format **V2** (V1 still restores).
No UI redesign. Package, namespace and signing config are unchanged.

| Commit | Section |
|---|---|
| `24cbb7b` | CLAUDE.md and the Stage 0 plan |
| `06a25df` | §1 Schema V6 inventory and open questions |
| `31bf521` | §2 Schema V7 additive migration |
| `bae7613` | §3 Targeted Home queries and 10-year benchmark |
| `999cbfa` | §4 Backup format V2 and restore pipeline |
| `5b38622` | §5 Migration, parity and property tests |

## Tests and analysis

- `flutter analyze`: **no issues**.
- `flutter test`: **545 passed, 0 failed**. That is the 489 existing tests plus 56 new ones:

| New test file | Tests | Covers |
|---|---|---|
| `stage0_schema_v7_test.dart` | 17 | V7 shape and CHECKs, onboarding marker, currency lock, `entry_mode`, rounding rule, reminder snooze/dismiss in the scheduler, `app_meta` backup status |
| `stage0_performance_test.dart` | 4 | 10-year dataset, Home parity snapshot against frozen V1.2 code, category/batched parity, benchmark |
| `stage0_query_plan_test.dart` | 4 | `EXPLAIN QUERY PLAN`: History pages, Home, Insights all-time and year. Includes a negative control proving the checker catches a scan |
| `stage0_backup_v2_test.dart` | 18 | V2 write and hashes, last-backup bookkeeping, V1.2 downgrade rejection, round trip, V1-from-V1.2-writer restore, 11 corruption cases, undo and its expiry |
| `stage0_migration_test.dart` | 11 | V5→V7 and V6→V7 field preservation, idempotent reopen, interrupted migration, calculation parity, V1 backup from V1.2 |
| `stage0_fuzz_test.dart` | 2 | 300 random refuel sequences and 5,000 "enter any two" cases |

Existing tests changed because their expectations changed on purpose, not to hide failures:
- Schema version assertions 6 → 7. Compatibility table lists now include the two new tables.
- Backup-format assertions: round trips now expect format 2. Tests that edit V1 archive internals now build genuine V1 files with the frozen V1.2 writer, so the V1 suite still runs in full.
- `android_release_identity_test`: now checks 1.3.0+4, a version code above 3, and that `ProductIdentity.appVersion` matches pubspec.
- `m7_performance_evidence_test`: now asserts the new behaviour: a bounded refuel read and one batched completion query, instead of the old full read and 20 queries.
- Two "safety backup fails" tests used a deleted live attachment to make the safety backup fail. The new pre-restore snapshot copies whatever data is there, so a missing file no longer blocks it. Both tests now block the snapshot folder instead. The behaviour they check is the same: current data is kept.

## What changed

**Schema V7 (additive only, one transaction).** Full mapping in `SCHEMA_V6_INVENTORY.md`.
- `vehicles`: `currency_code TEXT NOT NULL DEFAULT 'GBP'`, `volume_unit`, `economy_unit`. Existing vehicles get `L` / `mpg_uk`, which is what V1.2 always showed (see Q2). The migration does not touch `updated_at`.
- `refuels.entry_mode` (legacy `NULL`).
- New tables `reminder_actions` (TEXT ids, CASCADE on vehicle) and `app_meta`.
- Indexes: `(vehicle_id, event_datetime DESC, id DESC)` on refuels, expenses, income, services and odometer entries; refuels `(vehicle_id, is_full_tank, event_datetime DESC)`; `reminder_actions` target and vehicle indexes.
- `onboarding_completed_at` is set only if a vehicle exists.
- Plug-in hybrid fuel type added. The fuel-type dropdowns now expand, so the longer label can't overflow on narrow screens or with large text.

**Repositories.**
- Currency lock in `VehicleRepository` (update and `setCurrency`) and `VehicleService.updateVehicleCurrency`. Message: "Currency can't change after records exist". Editing a vehicle keeps its V7 settings.
- `ReminderActionRepository`; the notification scheduler skips snoozed reminders until `snooze_until` and dismissed ones until the target is edited or renewed.
- `AppMetaRepository` / `BackupStatus`: "No backup made with this version yet" when unknown, otherwise a count of records changed since the last backup.
- `created_at`/`updated_at` already existed and were already maintained (Q3).

**Home performance (§3).**
- The latest full-to-full interval comes from a bounded refuel window (`FuelEconomyCalculator.latestValidIntervalPaged`). The window grows only when needed, and is proven identical to the full calculation.
- The six-month spend trend takes 3 bucketed queries instead of 21. Month spend is the last bucket.
- Maintenance completions are batched into one `IN (…)` query, on Home and in the reminder scheduler.
- New `spendByCategoryBetween`, ready for the Stage 1 Home.

**Backup V2 (§4).**
- Writing: `manifest.json`, `db/vehnora.sqlite` (WAL checkpoint, then `VACUUM INTO`), and attachments, each listed with its SHA-256. The zip is written to `.partial`, re-opened, hash-verified and only then handed over.
- `last_backup_at` and the record count are set only after the user saves. A cancelled save does not count.
- Restore pipeline (one path for V1 and V2): identify → validate → reject newer → stage inside the app data folder, then run `integrity_check` and `foreign_key_check` → migrate the copy → `pre_restore_<timestamp>` snapshot (latest only) → swap with rollback → reload, rebuild reminders, restart at Home.
- Undo restore is available for 7 days or until the next restore. It appears in Data & Storage with a confirmation dialog (Q8).
- Messages: "This isn't a Vehnora backup." and "Made with a newer version of Vehnora — update the app first."
- V1.2 rejects V2 files with its normal `DataSafetyException` ("unexpected entry"). This is tested against the frozen V1.2 reader.

## Benchmark (10-year synthetic dataset, Windows test host)

The dataset: 3 vehicles; 1,500 refuels; 600 expenses; 120 services with about 400 items; 2,000 income records; 300 documents; 150 attachment rows; 400 manual odometer readings. Medians of 5 runs; the spread across three runs is shown.

| Query | Before (V1.2 code) | After |
|---|---|---|
| Home dashboard | 46–88 ms | **20–34 ms** (~2.5× faster) |
| History first page | 11–17 ms | unchanged, now index-only (no scans) |
| Insights all time | 63–84 ms | unchanged (not in scope) |

Acceptance: "≥5× faster **or** under 100 ms, whichever is less strict". Home is under 100 ms, so it passes. The baseline was already under 100 ms on this host. Phones are slower, so the 2.5× gain is the useful part. CI ceilings: Home and History under 2 s, Insights under 10 s.

## Deferred or worth knowing

1. **Decided (OPEN_QUESTIONS.md):** Q1 fuel type stays required; Q2 legacy units stay L / UK MPG; Q3 timestamps stay ISO text; Q4 price stays in micros, shown to 0.1p. Still open: Q6, the meaning of "dismissed" (needed before Stage 4).
2. "Coming up" is not one LIMIT query per source. Maintenance due dates come from the reminder engine, not SQL, so maintenance is batched instead. Documents were already one query.
3. "Records changed since backup" can't see deletions (no tombstones). The backup itself is always complete.
4. The old V1.2 `drive_tracker_safety_backups/` folder is left alone; nothing is deleted.
5. Insights all-time was not optimised (not in the Stage 0 scope).
6. Nothing writes `reminder_actions` yet (Stage 4). Nothing reads `spendByCategoryBetween`, the unit columns or `backupStatus` yet (Stages 1–5).
7. Flutter regenerates the desktop plugin registrant files with line-ending-only changes. They were not committed.

## Section 7 checklist

- [x] `SCHEMA_V6_INVENTORY.md` and `OPEN_QUESTIONS.md` written; every conflict recorded and only the conflicting part skipped
- [x] Schema V7 migration done, additive only (one transaction; interrupted-migration test passes)
- [x] Repositories set `created_at` / `updated_at` (already true in V6, kept); currency-lock rule enforced
- [x] `reminder_actions` respected by the scheduler (tests only, no UI)
- [x] Home queries rewritten; benchmark target met (under 100 ms); snapshot parity passes on all 3 vehicles
- [x] Backup V2 write and restore pipeline, V1 restore kept, undo restore
- [x] All new tests plus the existing 489 pass (545 total); analyzer clean
- [x] `docs/stage0/STAGE0_REPORT.md` written
- [x] Version `1.3.0+4`; release-configuration tests updated; same package and signer config

## Debug APK

`build/app/outputs/flutter-apk/app-debug.apk`

**Important for the phone check:** the debug APK is signed with the Flutter debug key, not your release key. Android will refuse to install it over the release-signed V1.2.0+3 on your phones, and uninstalling first would delete the data you want to test with. So:
- for a quick look at Stage 0 on a spare install, use the debug APK;
- for the real upgrade test (Section 6), build a release APK yourself, which uses your own `key.properties`:
  `flutter build apk --release` → `build/app/outputs/flutter-apk/app-release.apk`.

## Phone test checklist (Pixel 4a · Moto Edge 50 Pro)

1. On V1.2.0+3 with real data: Data & Storage → Save backup. Copy the file off the phone.
2. Install the **release-signed** Stage 0 build over the top.
3. The app opens; Home shows the same odometer, month spend, last economy figure and attention cards as before.
4. History scrolls smoothly to the oldest record; Insights figures match V1.2.
5. Reminders: notifications are still scheduled (Reminders screen and system notification settings).
6. Attachments open from documents and records.
7. Edit a vehicle: the fuel-type list shows "Plug-in hybrid" and fits on screen with large text.
8. Data & Storage → Save backup (V2) → Restore it. Nothing changes; you land on Home.
9. Data & Storage → "Undo restore" appears; use it and confirm the data is as before.
10. Restore the V1 backup from step 1 and check the data is back.
11. Try restoring a random non-backup file: you should see "This isn't a Vehnora backup." and your data is untouched.
