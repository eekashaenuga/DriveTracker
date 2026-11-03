# Released V1.1 compatibility fixture

`released_schema.dart` freezes `lib/core/database/database_migrations.dart`
from tag `v1.1.0`, commit `8dca2051ca63ac10269e0f45ee764631c86919b9`.
Only its class name and provenance comments differ. Do not update it from
current production migrations: its independence is the regression boundary.

`fixture.dart` seeds deterministic synthetic rows across all twelve released
tables, including archived data, service completion links, legacy income,
reminder configuration and a managed PDF attachment. Seed timestamps are fixed.
It constructs the released Backup V1 manifest directly from the released
manifest contract, without calling the current manifest serializer.

Databases and archives are created in temporary directories during tests and
removed afterwards. No personal data or binary fixtures are checked in.

`release_compatibility_test.dart` opens these files through the current
application migration/restore paths and exercises existing repository consumers.
It tests schedule reconstruction, not physical Android notification delivery.
Existing `documents_test.dart` covers parent-delete attachment metadata/file
cleanup; `data_safety_test.dart` and `notification_scheduler_test.dart` cover
controller restore reconciliation and failure recovery.
