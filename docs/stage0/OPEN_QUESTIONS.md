# Stage 0 — open questions and conflicts

## Decisions (Eekash, 2026-12-01)

| Q | Decision | Effect |
|---|---|---|
| Q1 | Fuel type stays **required**; no "Not recorded" option | No schema change. Stage 1/2 forms always ask for a fuel type. |
| Q2 | Keep existing vehicles on **L and UK MPG** | V7 migration unchanged. Units are always explicit per vehicle. |
| Q3 | Keep the existing **ISO-8601 text** `created_at` / `updated_at` | No new columns. New tables keep epoch ms. |
| Q4 | Keep **micros per litre**; the Stage 2 form shows and accepts **0.1p** | No migration. Stage 2 displays rounded to 0.1p and stores micros. |

Q5–Q8 are implementation notes; nothing is pending on them. Q6 was decided on 2026-12-01 (see below).

---

Each item compares the plan with the real V6 code (see `SCHEMA_V6_INVENTORY.md`).
I skipped only the conflicting part and carried on with the rest. Nothing here
blocks Stage 0, but Q1–Q4 need Eekash's decision before Stage 1/2 rely on them.

## Q1 — `vehicles.fuel_type` already exists (conflict)
**Plan:** add `fuel_type TEXT NULL` (lower-case values, `NULL` = not recorded).
**Code:** `fuel_type TEXT NOT NULL` since V1, with upper-case values
(`PETROL DIESEL HYBRID ELECTRIC LPG OTHER`). Every vehicle already has one.
**Done:** kept the column as it is (we can't make it nullable without rebuilding the
table, which is not additive). Added `PLUGIN_HYBRID` to the app's enum. That's additive,
and V1.2 reads unknown values as `OTHER`. No CHECK constraint was added, because
`ALTER TABLE` can't add one to an existing column.
**Decide:** should the Stage 1 vehicle form offer "Not recorded"? If so, it needs a
sentinel value such as `UNKNOWN`, since the column can't be `NULL`.

## Q2 — no app-wide volume/economy preference to copy
**Plan:** copy `volume_unit` / `economy_unit` from "the current app preference".
**Code:** there is no such preference. V1.2 always stores litres (as mL) and always shows
**UK MPG**, whatever the vehicle's distance unit.
**Done:** V7 adds `volume_unit` and `economy_unit` as nullable columns. The migration sets
them to `L` and `mpg_uk` on existing vehicles, because that is what V1.2 actually showed:
a fact about the existing app, like GBP, not a guess. New vehicles get the same defaults
unless the caller passes other values. No screen reads these columns yet (Stage 2/3).
**Decide:** confirm, or ask for legacy rows to stay `NULL` (meaning "app default").

## Q3 — `created_at` / `updated_at` already exist, as ISO text (conflict)
**Plan:** add `created_at INTEGER NULL` and `updated_at INTEGER NULL` (epoch ms), with
legacy rows `NULL`.
**Code:** every record table already has `created_at TEXT NOT NULL` and
`updated_at TEXT NOT NULL` (ISO-8601 UTC). The domain services set them on insert, edit,
archive and renewal. Legacy rows hold real entry times, not event dates.
**Done:** no columns added. "Records changed since backup" compares `updated_at` with
`app_meta.last_backup_at`, both stored as ISO-8601 UTC text. Deletes are not counted,
because a deleted row has no `updated_at`. That's a known limitation of the "changed"
count; the backup still includes everything.
The new tables (`reminder_actions`, `app_meta`) follow the plan and use INTEGER epoch ms.

## Q4 — fuel price precision (conflict)
**Plan:** store price per litre in tenths of a penny (`139.9p` → `1399`).
**Code:** stored as `unit_price_micros_per_litre` (`139.9p` → `1 399 000`). That's finer,
and the existing calculator already depends on it.
**Done:** kept micros. Converting would be a type/semantic change and would lose nothing,
so it isn't worth a non-additive migration. The Stage 2 form can still round what it
*displays* to 0.1p.

## Q5 — reminder_actions id types
The plan uses `INTEGER` ids. All V6 ids are `TEXT`, so `reminder_actions.id`,
`vehicle_id` and `target_id` are `TEXT`. The FK to `vehicles` uses
`ON DELETE CASCADE` as the plan says (V6 tables use RESTRICT).

## Q6 — meaning of "dismissed"

**Decided (2026-12-01, Eekash):** keep the current behaviour. A dismissed reminder stays dismissed until its item is edited or renewed; then it comes back. No change to the scheduler.
The plan doesn't define how long a dismissal lasts. Implemented: a `dismissed`
action silences a target's notifications until the target is edited or renewed
(`updated_at` later than the action), or until a newer action replaces it. A
`snoozed` action silences notifications dated before `snooze_until`. Please confirm
before the Stage 4 UI.

## Q7 — `onboarding_completed_at`
V6 records nothing about onboarding: the welcome screen appears whenever no vehicle
exists. V7 sets `onboarding_completed_at` at migration time only when at least one
vehicle exists, as planned. Nothing reads it yet (Stage 5).

## Q8 — undo restore UI
The restore pipeline now keeps a `pre_restore_<timestamp>` snapshot and exposes
`undoLastRestore()`. A small "Undo restore" action was added to the existing Data &
storage screen so the Section 6 phone check is possible. This is not a redesign.
