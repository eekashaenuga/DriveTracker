# Schema V6 inventory (tag `v1.2.0`)

Source of truth: `lib/core/database/database_migrations.dart` at tag `v1.2.0`
(`schemaVersion = 6`), plus the repositories under `lib/features/*/data`.
Database file: `<getDatabasesPath()>/drive_tracker.db`. `PRAGMA foreign_keys = ON`
is set in `onConfigure`. Journal mode is the sqflite default (not forced to WAL;
the backup code checkpoints only if WAL is reported).

## General conventions found in the code

| Topic | Reality in V6 | Plan assumption |
|---|---|---|
| Primary keys | `TEXT` ids from `IdGenerator.newId(prefix)` | `INTEGER PRIMARY KEY` |
| Timestamps | `TEXT` ISO-8601 UTC (`DateTime.toUtc().toIso8601String()`) | `INTEGER` epoch ms |
| Event dates | `event_datetime TEXT` ISO-8601 UTC | `<date column>` |
| Money | `INTEGER` minor units (`*_minor`) — except `vehicles.purchase_price REAL` (legacy) | integer minor units |
| Fuel volume | `volume_millilitres INTEGER` | litres at fixed precision |
| Fuel price | `unit_price_micros_per_litre INTEGER` (1.399 GBP/L = 1 399 000) | tenths of a penny |
| Enum storage | Upper-case strings (`PETROL`, `MILES`, `EXPENSE`) | lower-case strings |
| Currency | Hard-coded `MoneyAmount.defaultCurrency = GBP` | — |

## Tables

`created_at` / `updated_at` are `TEXT NOT NULL` on every table below unless noted.

### vehicles (V1)
| Column | Type | Null | Default / check |
|---|---|---|---|
| id | TEXT | PK | |
| name, make, model | TEXT | NOT NULL | |
| year | INTEGER | NULL | |
| registration | TEXT | NULL | |
| fuel_type | TEXT | NOT NULL | no CHECK; app values `PETROL DIESEL HYBRID ELECTRIC LPG OTHER` (unknown → `OTHER` on read) |
| distance_unit | TEXT | NOT NULL | no CHECK; `MILES` / `KILOMETERS` — **already per vehicle** |
| photo_path, trim, engine, transmission, vin, colour, seller, notes | TEXT | NULL | |
| purchase_date | TEXT | NULL | |
| purchase_mileage | INTEGER | NULL | `>= 0` |
| purchase_price | REAL | NULL | `>= 0` (legacy float; read via `acquisitionCostMinor`) |
| is_archived | INTEGER | NOT NULL | 0, `IN (0,1)` |
| created_at, updated_at | TEXT | NOT NULL | |

Indexes: `idx_vehicles_archived (is_archived)`.

### odometer_entries (V1) — plan name `odometer_readings`
id TEXT PK · vehicle_id TEXT NOT NULL FK→vehicles(id) ON UPDATE CASCADE ON DELETE RESTRICT ·
odometer INTEGER NOT NULL `>= 0` · event_datetime TEXT NOT NULL · source_type TEXT NOT NULL
(`MANUAL`, `REFUEL`, `SERVICE`, …) · source_record_id TEXT NULL · created_at · updated_at.
Refuels and services write a linked row here, so `MAX(odometer)` over this table is
already the latest odometer across all sources.

Indexes: `idx_odometer_vehicle_reading (vehicle_id, odometer DESC)`,
`idx_odometer_vehicle_event (vehicle_id, event_datetime DESC)`,
`idx_odometer_source_record UNIQUE (source_type, source_record_id) WHERE source_record_id IS NOT NULL`.

### app_settings (V1)
key TEXT PK · value TEXT NOT NULL · updated_at TEXT NOT NULL.

### record_categories (V2)
id TEXT PK · type TEXT NOT NULL `IN ('EXPENSE','INCOME','MAINTENANCE')` · name TEXT NOT NULL ·
icon_identifier TEXT · sort_order INTEGER NOT NULL DEFAULT 0 · system_category INTEGER NOT NULL DEFAULT 0 ·
is_archived INTEGER NOT NULL DEFAULT 0 · created_at · updated_at · `UNIQUE (type, name)`.
17 seeded system categories. Index: `idx_categories_type_archived (type, is_archived, sort_order)`.

### refuels (V2)
| Column | Type | Null | Check |
|---|---|---|---|
| id | TEXT | PK | |
| vehicle_id | TEXT | NOT NULL | FK→vehicles RESTRICT |
| event_datetime | TEXT | NOT NULL | |
| odometer | INTEGER | NOT NULL | `>= 0` |
| fuel_type | TEXT | NOT NULL | |
| total_cost_minor | INTEGER | NOT NULL | `> 0` |
| volume_millilitres | INTEGER | NOT NULL | `> 0` |
| unit_price_micros_per_litre | INTEGER | NOT NULL | `> 0` |
| is_full_tank | INTEGER | NOT NULL | `IN (0,1)` |
| missed_previous_refuel | INTEGER | NOT NULL | `IN (0,1)` |
| station, notes | TEXT | NULL | |
| created_at, updated_at | TEXT | NOT NULL | |

Indexes: `idx_refuels_vehicle_event (vehicle_id, event_datetime DESC)`,
`idx_refuels_vehicle_odometer (vehicle_id, odometer)`.

### expenses (V2)
id TEXT PK · vehicle_id FK RESTRICT · category_id TEXT NOT NULL FK→record_categories RESTRICT ·
event_datetime TEXT NOT NULL · odometer INTEGER NULL · amount_minor INTEGER NOT NULL `> 0` ·
merchant, payment_method, notes TEXT NULL · created_at · updated_at.
Indexes: `idx_expenses_vehicle_event (vehicle_id, event_datetime DESC)`, `idx_expenses_category (category_id)`.

### income_records (V2 + V6) — plan name `income_activities`
V2: id TEXT PK · vehicle_id FK RESTRICT · category_id FK RESTRICT · event_datetime · odometer NULL ·
amount_minor INTEGER NOT NULL `> 0` · source, notes TEXT NULL · created_at · updated_at.
V6 additions: `activity_type TEXT NOT NULL DEFAULT 'simple'` (`simple rideshare delivery work reimbursement`),
`base_amount_minor`, `tips_minor`, `travel_compensation_minor`, `other_income_minor` (INTEGER NULL `>= 0`),
`activity_distance_mm`, `duration_minutes`, `delivery_count`, `reimbursement_rate_micros` (INTEGER NULL `> 0`),
`reimbursement_rate_unit TEXT NULL IN ('MILES','KILOMETERS')`,
`direct_costs_complete INTEGER NOT NULL DEFAULT 0`.
Triggers: `income_breakdown_insert/update` (breakdown all-null or sums to amount),
`income_records_activity_vehicle` (block vehicle change while linked).
Indexes: `idx_income_vehicle_event (vehicle_id, event_datetime DESC)`, `idx_income_category (category_id)`.

### income_activity_expenses (V6) — link table
income_id TEXT NOT NULL FK→income_records ON DELETE CASCADE · expense_id TEXT **PRIMARY KEY**
FK→expenses ON DELETE RESTRICT · created_at TEXT NOT NULL (no updated_at).
Indexes: `idx_income_activity_expenses_income (income_id)`; `expense_id` covered by the PK autoindex.
Triggers: `income_activity_vehicle_insert/update`, `expenses_activity_vehicle` (same-vehicle rule).

### maintenance_items (V3 + V5)
id TEXT PK · vehicle_id FK RESTRICT · name TEXT NOT NULL · category TEXT · mileage_interval INTEGER `> 0` ·
time_interval_days INTEGER `> 0` · mileage_warning INTEGER NOT NULL DEFAULT 1000 ·
date_warning_days INTEGER NOT NULL DEFAULT 30 · reminder_enabled INTEGER NOT NULL DEFAULT 1 ·
is_archived INTEGER NOT NULL DEFAULT 0 · created_at · updated_at.
V5: `record_kind TEXT NOT NULL DEFAULT 'scheduled' IN ('scheduled','expiry')`, `expiry_date TEXT`,
`notes TEXT`, `reminder_schedule TEXT` (JSON).
Indexes: `idx_maintenance_items_vehicle_active (vehicle_id, is_archived, name COLLATE NOCASE)`,
`idx_maintenance_items_active_name UNIQUE (vehicle_id, record_kind, name COLLATE NOCASE) WHERE is_archived = 0`.

### services (V3)
id TEXT PK · vehicle_id FK RESTRICT · event_datetime · odometer INTEGER NULL ·
total_cost_minor INTEGER NOT NULL DEFAULT 0 `>= 0` · garage, notes TEXT · is_baseline INTEGER NOT NULL DEFAULT 0 ·
created_at · updated_at.
Indexes: `idx_services_vehicle_event (vehicle_id, event_datetime DESC)`, `idx_services_vehicle_odometer (vehicle_id, odometer)`.

### service_items (V3)
id TEXT PK · service_id TEXT NOT NULL FK→services ON DELETE CASCADE · maintenance_item_id TEXT NULL
FK→maintenance_items ON DELETE SET NULL · item_name TEXT NOT NULL · allocated_cost_minor INTEGER NULL `>= 0` ·
notes · created_at · updated_at.
Indexes: `idx_service_items_service (service_id)`, `idx_service_items_maintenance_item (maintenance_item_id)`.

### documents (V4 + V5)
id TEXT PK · vehicle_id FK RESTRICT · category TEXT NOT NULL · title TEXT NOT NULL · issue_date TEXT ·
expiry_date TEXT · reference_number, provider, notes TEXT · reminder_id TEXT · is_archived INTEGER NOT NULL DEFAULT 0 ·
archived_at TEXT · created_at · updated_at. V5: `reminder_schedule TEXT`.
Indexes: `idx_documents_vehicle_active_expiry (vehicle_id, is_archived, expiry_date)`,
`idx_documents_vehicle_category (vehicle_id, category COLLATE NOCASE)`.

### attachments (V4)
id TEXT PK · parent_type TEXT NOT NULL `IN ('DOCUMENT','REFUEL','SERVICE','EXPENSE','INCOME','VEHICLE')` ·
parent_id TEXT NOT NULL (polymorphic, no FK) · file_name TEXT NOT NULL · stored_path TEXT NOT NULL
(managed relative path `attachments/...`) · mime_type TEXT · file_size INTEGER · created_at · updated_at.
Indexes: `idx_attachments_parent (parent_type, parent_id)`, `idx_attachments_stored_path UNIQUE (stored_path)`.

## App-wide preferences (all in `app_settings`, via `SettingsRepository`)

| Key | Meaning |
|---|---|
| `selected_vehicle_id` | current vehicle |
| `theme_mode` | `system` / `light` / `dark` |
| `local_reminder_notifications_enabled` | `'true'` or absent |

There is **no** stored app-wide unit, currency, backup or onboarding preference:
- distance unit is already per vehicle (`vehicles.distance_unit`);
- volume is always litres (stored as mL) and economy is always shown as **UK MPG**
  (`FuelEconomyCalculator`, `FuelNumbers.formatUkMpg`) — fixed in code, not a setting;
- currency is fixed to GBP in code (`MoneyAmount.defaultCurrency`);
- the welcome screen is shown whenever there are no vehicles; nothing records completion;
- no backup timestamp is stored anywhere.

## Backup format V1 (`DataSafetyService`)
Zip (`.dtbackup`) with `manifest.json` (`app`, `backupFormatVersion: 1`, `schemaVersion`,
`createdAtUtc`, `database {path, bytes}`, `tableCounts`, `attachments[]`), `database.sqlite`
and `attachments/<stored_path>`. Any other entry name is rejected ("unexpected entry").
Snapshot: WAL checkpoint (if WAL) + clean close + file copy. Restore: validate in temp copy
(schema contract, `integrity_check`, `foreign_key_check`, counts, attachment sizes), safety
backup to `drive_tracker_safety_backups/`, swap with rollback on failure.

## Section 1.2 — plan vs real code

| Plan item | Verdict | Note |
|---|---|---|
| 2.1 `fuel_type` TEXT NULL, lower-case, incl. `plugin_hybrid` | **conflicts** | Already exists as `TEXT NOT NULL`, upper-case values. Kept; see OPEN_QUESTIONS Q1. `PLUGIN_HYBRID` value added (non-conflicting part). |
| 2.1 `currency_code` NOT NULL DEFAULT 'GBP' | needed | Added in V7. |
| 2.1 `distance_unit` | **already exists** | Per vehicle since V1 (`MILES`/`KILOMETERS`). Skipped. |
| 2.1 `volume_unit` | needed | Added; no app preference to copy — see Q2. |
| 2.1 `economy_unit` | needed | Added; no app preference to copy — see Q2. |
| 2.1 currency lock | needed | Repository + service rule. |
| 2.2 `created_at`/`updated_at` on record tables | **already exists** (type conflicts) | All eight tables already have `TEXT NOT NULL` ISO-8601 UTC, set by services on insert / edit / archive. Not re-added; see Q3. |
| 2.3 `reminder_actions` | needed | Added with `TEXT` ids to match the schema. |
| 2.4 `app_meta` | needed | Added. Nothing to move from `app_settings`. |
| 2.5 `(vehicle_id, date DESC, id DESC)` per record table | needed | Existing indexes lack `id DESC`. Added for refuels, expenses, income_records, services, odometer_entries. |
| 2.5 refuels `(vehicle_id, odometer)` | already exists | `idx_refuels_vehicle_odometer`. |
| 2.5 refuels `(vehicle_id, is_full, date DESC)` | needed | Added. |
| 2.5 documents `(vehicle_id, archived, expiry)` | already exists | `idx_documents_vehicle_active_expiry`. |
| 2.5 maintenance_items `(vehicle_id, archived)` | already exists | `idx_maintenance_items_vehicle_active` (prefix). |
| 2.5 link-table FK indexes | already exists | `income_id` index + `expense_id` PK. |
| 2.6 total in minor units | already exists | |
| 2.6 litres at fixed precision | already exists | `volume_millilitres`. |
| 2.6 price in tenths of a penny | **conflicts** | Stored as micros per litre (finer). Kept; see Q4. |
| 2.6 `entry_mode` | needed | Added, legacy `NULL`. |
| 2.6 rounding rule | already exists | `FuelEntryCalculator` uses round-half-up integer division; documented and tested. |
