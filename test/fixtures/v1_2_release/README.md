# Released V1.2 compatibility fixtures

Frozen from tag `v1.2.0` (commit `2c06e2e`). Only class names and import
paths differ. Do not update them from production code: their independence is
the regression boundary.

- `released_schema.dart`: `database_migrations.dart` (schema V6) as
  `ReleasedV12Schema`. Builds genuine V6 databases.
- `fixture.dart`: deterministic synthetic rows across all thirteen V6 tables:
  archived vehicles, records and maintenance items, legacy and V1.2 income
  activities with a linked direct cost, a renewed document (archived old and
  active new), reminder schedules, baseline and paid services, and an
  attachment. `createReleasedV12Backup` writes a format-1 backup using V1.2's
  literal manifest keys.
- `legacy_data_safety_service.dart` and `legacy_backup_manifest.dart`: the
  V1.2 backup writer and reader. Tests use them to produce genuine V1 files and
  to prove V1.2 rejects V2 backups with its normal error, without crashing.
  Note: they run against the current `AppDatabase` and `DatabaseMigrations`, so
  V1 files they write carry the current schema version.

Databases and archives are created in temp folders during tests and removed
afterwards. No personal data or binary fixtures are checked in.
