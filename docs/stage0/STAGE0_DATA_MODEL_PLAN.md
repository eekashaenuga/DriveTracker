# Vehnora V1.3 — Stage 0: Data Model & Safety Foundation

**For:** Codex, working in the `DriveTracker` repo on Eekash's PC
**Baseline:** tag `v1.2.0` (immutable), schema V6, backup format V1
**Target:** schema V7, backup format V2 (still restores V1), version `1.3.0+4` (dev)
**Branch:** `feature/v1.3-stage0-data`

Stage 0 has no visible redesign. It makes the database and backup changes that the redesigned screens (Stages 1–5) depend on, so users only go through **one** migration for V1.3.

---

## 0. Rules that must not be broken

1. Never modify tag `v1.2.0`. All work goes on the new branch.
2. Do not change the Android package (`com.eekashaenuga.drivetracker`), the signing config or the namespace.
3. Migrations are **additive only**: add tables, nullable columns or columns with safe defaults, and add indexes. No drops, renames or type changes.
4. Money stays in integer minor units. Never use floating point for stored money.
5. **Unknown ≠ zero.** Legacy rows get `NULL` for anything they never recorded. Never back-fill a guessed value.
6. Every existing calculation (full-to-full economy, volume-weighted price, net-only-when-complete) must give **identical results** before and after migration. Prove it with tests.
7. A V1.1 (schema V5) database and a V1.2 (schema V6) database must both open and migrate to V7. Backup V1 files from both must restore.
8. Run the full existing suite (489 tests) plus static analysis. Everything must pass before Stage 0 is done.

---

## 1. Step one: inspect, don't assume

This plan was written from the V1.2 handover report, **without seeing the code**. Before changing anything:

1. Read the migration code and repositories, then write `docs/stage0/SCHEMA_V6_INVENTORY.md`. It must list every table with its columns (type, nullability, default), primary key, foreign keys and indexes, plus the current app-wide preferences (units, currency, theme, etc.) and where they're stored.
2. Compare the inventory with Sections 2–5 below. For each planned change, write one line: **needed / already exists / conflicts**.
3. **If anything conflicts** (for example, a per-vehicle unit column already exists under another name), stop. Write the conflict in `docs/stage0/OPEN_QUESTIONS.md` and continue only with the parts that don't conflict. Don't invent a workaround.

---

## 2. Schema V7 changes

Table names below are placeholders (`vehicles`, `refuels`, `expenses`, `services`, `income_activities`, `odometer_readings`, `documents`, `maintenance_items`). Map them to the real names from the inventory.

### 2.1 Vehicle: fuel type, currency and units (per vehicle)

| Column | Type | Legacy value | Notes |
|---|---|---|---|
| `fuel_type` | TEXT NULL | `NULL` = not recorded | Allowed: `petrol`, `diesel`, `hybrid`, `plugin_hybrid`, `electric`, `lpg`, `other`. Enforce in the repository and with a CHECK constraint if the migration style allows it. |
| `currency_code` | TEXT NOT NULL DEFAULT `'GBP'` | `'GBP'` | ISO 4217. GBP is a fact for existing data, not a guess: V1.2 only supported GBP. |
| `distance_unit` | TEXT NULL | copied from the current app preference | `mi` / `km` |
| `volume_unit` | TEXT NULL | copied from the current app preference | `L` / `gal_uk` / `gal_us` |
| `economy_unit` | TEXT NULL | copied from the current app preference | `mpg_uk` / `mpg_us` / `l_per_100km` / `km_per_l` |

- If units are already per-vehicle in V6, skip that part and record it in the inventory.
- **Currency rule:** once a vehicle has any money record, block changing its currency in the UI and the repository. Show "Currency can't change after records exist". No silent conversion.
- Aggregates that combine vehicles (if there are any) must group by currency and never add GBP to EUR.

### 2.2 Created and updated times on record tables

Add `created_at INTEGER NULL` and `updated_at INTEGER NULL` (UTC epoch milliseconds) to: refuels, expenses, services, service items, income activities, odometer readings, documents and maintenance items.

- Legacy rows stay `NULL`. Don't back-fill from the record's own date, because that's when the event happened, not when it was entered.
- Repositories set both on insert and set `updated_at` on every edit, archive or renewal.
- Purpose: the "records changed since your last backup" count (Section 2.4) and future sync/conflict work.

### 2.3 Reminder actions (schema now, UI in Stage 4)

New table `reminder_actions`:

```
id            INTEGER PRIMARY KEY
vehicle_id    INTEGER NOT NULL REFERENCES vehicles(id) ON DELETE CASCADE
target_type   TEXT NOT NULL      -- 'document' | 'maintenance_item'
target_id     INTEGER NOT NULL
action        TEXT NOT NULL      -- 'snoozed' | 'dismissed'
snooze_until  INTEGER NULL       -- local date as epoch day; required when action='snoozed'
created_at    INTEGER NOT NULL
```

- Index: `(target_type, target_id, created_at DESC)`.
- The reminder scheduler must skip a target's notifications until `snooze_until`, then resume the normal schedule. Add unit tests now, even though nothing writes to this table until Stage 4.
- "Sent" reminders (struck through on the MOT screen) are **derived** from the schedule (offset date < today), not stored.

### 2.4 App metadata and data-safety state

New key-value table `app_meta` (`key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at INTEGER NOT NULL`), with these keys:

| Key | Set when | Migration value |
|---|---|---|
| `last_backup_at` | a backup is successfully written | absent (unknown) |
| `last_backup_record_count` | same | absent |
| `backup_reminder_interval` | user setting | absent → treated as "monthly" |
| `onboarding_completed_at` | first-run flow finishes | set to the migration time **only if** at least one vehicle exists, otherwise absent |

- "Records changed since backup" = count of rows with `updated_at > last_backup_at`. If there's no `last_backup_at`, show "No backup made with this version yet" instead of a number.
- If V6 already stores some of this in preferences, move it here and keep reading the old key as a fallback for one version.

### 2.5 Indexes for 10 years of history

Add these if they don't already exist (check the inventory):

- Each record table: `(vehicle_id, <date column> DESC, id DESC)`. This matches the History keyset paging order exactly.
- `refuels`: `(vehicle_id, odometer)` and `(vehicle_id, is_full, <date> DESC)`, for full-to-full chains and "last full fill".
- `documents`: `(vehicle_id, archived, expiry_date)`.
- `maintenance_items`: `(vehicle_id, archived)`.
- Link tables (income activity ↔ expense): an index on **each** foreign-key column.

Add a test that runs `EXPLAIN QUERY PLAN` on the History page query, the Home queries and the Insights range queries, and fails if any of them shows `SCAN` on a record table.

### 2.6 Refuel "enter any two" support

The redesigned form lets the user type any two of litres, price per litre and total, and calculates the third. Check how V6 stores these (from the inventory), then:

- Keep **total (minor units)** as the canonical amount, as today.
- Store litres at a fixed precision (for example, millilitres as an integer) if it isn't already.
- Store price per litre in tenths of a penny (`139.9p` → `1399`) if it isn't already.
- Add `entry_mode TEXT NULL` (`litres_price` / `litres_total` / `price_total`). It records which value was calculated, so editing a record recalculates the same field. Legacy rows: `NULL`.
- Rounding rule (test it): calculated total = round-half-up(litres × price), calculated price = round-half-up(total ÷ litres), calculated litres = round-half-up(total ÷ price). Document it in code.

---

## 3. Home performance fix

The report notes that Home does a large refuel read plus several completion queries.

1. Write a benchmark first. Generate a synthetic dataset: **3 vehicles × 10 years** ≈ 1,500 refuels, 600 expenses, 120 services with 400 items, 2,000 income activities, 300 documents with 150 attachments' metadata, and 400 odometer readings. Record the Home, History first page and Insights "All time" load times on the current code.
2. Replace full-table reads with targeted queries:
   - last odometer value (max over refuels, odometer readings and services),
   - the last two full fills plus the partials between them, for the "last full-to-full" card,
   - this month's spend: SUM grouped by category,
   - "Coming up": one query per source returning only the next N due items, merged in Dart.
3. Batch the maintenance-completion lookups into one query using `IN (…)` or a join, instead of one query per item.
4. Acceptance: Home queries on the 10-year dataset are **≥5× faster than the baseline**, or **under 100 ms total** on the test host, whichever is less strict. Results must be identical to the old code (snapshot test on the synthetic dataset).

---

## 4. Backup format V2

V2 is still a `.dtbackup` zip, now with a manifest.

```
manifest.json
db/vehnora.sqlite
attachments/<managed-relative-path>...
```

`manifest.json`:

```json
{
  "format": "vehnora-backup",
  "format_version": 2,
  "app_version": "1.3.0+4",
  "schema_version": 7,
  "created_at": "2026-12-01T10:15:00Z",
  "vehicle_count": 2,
  "record_counts": { "refuels": 120, "expenses": 44 },
  "files": [
    { "path": "db/vehnora.sqlite", "bytes": 1048576, "sha256": "…" }
  ]
}
```

**Writing a backup:**
1. Checkpoint the WAL (if WAL mode is used).
2. Copy the database with SQLite's backup API or `VACUUM INTO`, never a raw copy of a live file.
3. Hash every file.
4. Write the zip to a temp file, re-open it and verify every hash.
5. Only then hand it to the share/save flow.
6. Update `last_backup_at` and `last_backup_record_count` **only after the user saves or shares** it. A cancelled share doesn't count.

**Restore pipeline** (same for V1 and V2):
1. **Identify:** a zip with a V2 manifest, or a V1 layout. Anything else → "This isn't a Vehnora backup".
2. **Validate:** V2 checks hashes and that each file exists. V1 does its existing integrity checks.
3. **Reject newer files:** if `schema_version` is above what the app supports → "Made with a newer version of Vehnora — update the app first". Nothing is changed.
4. **Stage:** extract to a temp folder and run `PRAGMA integrity_check` and `PRAGMA foreign_key_check` on the extracted DB.
5. **Migrate the copy:** open the extracted DB and run migrations up to V7 on the copy only.
6. **Safety snapshot:** before swapping, save the current DB and attachments as `pre_restore_<timestamp>`. Keep the most recent one only.
7. **Swap:** replace atomically, rebuild the reminder schedule, clear caches and restart navigation at Home.
8. **Undo:** offer "Undo restore" (from the snapshot) until the next restore or 7 days, whichever comes first.

Downgrade note: V1.2 can't read V2 backups. That's acceptable, but the V2 manifest must make V1.2 fail with its existing "invalid backup" message, not crash. Test this against the V1.2 restore code path.

---

## 5. Tests to add

### Migration
- V6 fixture: build a synthetic V6 database from tag `v1.2.0`, using the same method as the existing V5 fixture. Cover every table, archived records, legacy and V1.2 income activities, linked costs, documents with renewals, reminders and attachment metadata.
- V5 → V7 and V6 → V7: every original field, ID and relationship preserved. New columns are `NULL` or their documented default. `integrity_check` and `foreign_key_check` both clean.
- Reopening V7 twice is a no-op (idempotent).
- **Interrupted migration:** throw inside the migration halfway. The DB stays at V6 and is fully usable; the next launch retries and succeeds.
- **Calculation parity:** economy, fuel spend, weighted price, earnings gross/net and History counts are identical before and after migration on both fixtures.

### Backup and restore
- V1 backup from V1.1 → restores into V1.3 (attachments byte-identical, reminders rebuilt).
- V1 backup from V1.2 → same.
- V2 round trip: back up → wipe → restore → every table equal and every attachment hash equal.
- Corruption cases, each of which must fail cleanly **and leave current data untouched**:
  zero-byte file · truncated zip · not a zip · zip without a DB · hash mismatch in the DB · hash mismatch in one attachment · missing attachment listed in the manifest · DB that fails `integrity_check` · `schema_version` newer than supported · manifest with a path-traversal entry (`../`) · very large file (simulate low storage by making the temp write throw).
- Undo restore brings back the exact previous state.

### Performance
- The 10-year benchmark from Section 3, kept as a test with a generous time ceiling so CI catches large regressions.
- `EXPLAIN QUERY PLAN` assertions from Section 2.5.

### Fuzz / property tests
- Random refuel sequences (full, partial, missed-fill markers, unit switches): economy never comes from a chain that crosses a missed-fill marker or mixes units, and the total litres used in intervals never exceed litres bought.
- "Enter any two" round trips: any two inputs → the third → re-enter → the same stored values.

---

## 6. Physical device check (Eekash, after Codex finishes)

On the Pixel 4a (Android 13) and Moto Edge 50 Pro (Android 16):
1. With V1.2.0+3 installed and real data, make a V1 backup and keep it off the phone.
2. Install the Stage 0 build over the top (same signer).
3. Check: the app opens, Home loads with the same figures, History scrolls, Insights figures are unchanged, reminders are still scheduled (Care / notifications), and attachments open.
4. Make a V2 backup, restore it, and check nothing changed. Then try "Undo restore".
5. Restore the V1 backup from step 1 and check the data is back.

---

## 7. Done means

- [ ] `SCHEMA_V6_INVENTORY.md` and `OPEN_QUESTIONS.md` written; no open conflicts left unhandled
- [ ] Schema V7 migration done, additive only
- [ ] Repositories set `created_at` / `updated_at`; currency-lock rule enforced
- [ ] `reminder_actions` respected by the scheduler (tests only, no UI)
- [ ] Home queries rewritten; benchmark target met; snapshot parity passes
- [ ] Backup V2 write and restore pipeline, V1 restore kept, undo restore
- [ ] All new tests plus the existing 489 pass; analyzer clean
- [ ] `docs/stage0/STAGE0_REPORT.md`: what changed, test counts, benchmark before/after, anything deferred
- [ ] Version `1.3.0+4`; release-configuration tests updated; same package and signer

---

## 8. Prompt to paste into Codex

> You're working on Vehnora (repo DriveTracker, Flutter/Dart, SQLite). Read `docs/stage0/STAGE0_DATA_MODEL_PLAN.md` fully before doing anything. Create branch `feature/v1.3-stage0-data` from tag `v1.2.0`. Start with Section 1: inspect the real schema and write `SCHEMA_V6_INVENTORY.md`. Where the plan's assumptions don't match the code, record them in `OPEN_QUESTIONS.md` and skip only those parts. Then carry out Sections 2–5 in order, running the full test suite after each section. Follow Section 0's rules strictly: additive migrations only, no package or signing changes, no guessed values for legacy rows, identical calculation results. Finish with `STAGE0_REPORT.md` and the Section 7 checklist. Don't start any UI redesign work.
