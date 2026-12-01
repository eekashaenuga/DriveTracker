# Vehnora (repo: DriveTracker) — instructions for Claude Code

Vehnora is a local-first vehicle manager: Flutter/Dart, SQLite, Android first.
Released baseline: **V1.2.0+3**, tag `v1.2.0`, schema V6, backup format V1.
Owner: Eekash. He tests every build on a Pixel 4a (Android 13) and a Moto Edge 50 Pro (Android 16).

## How we work

- Work in **bulk stages**: finish everything for a stage in one go, so Eekash can leave the PC building and test on his phones later. Don't stop after small steps to ask permission. Ask only when a decision can't be undone or the plan conflicts with the real code.
- Each stage gets its own branch from the previous stage's branch: `feature/v1.3-stage<N>-<name>`. Commit often with clear messages. Never push to `main` or touch tag `v1.2.0`.
- After every meaningful change, run `flutter analyze` and `flutter test`. A stage is done only when both are clean.
- At the end of each stage, build a debug APK (`flutter build apk --debug`), write `docs/stage<N>/STAGE<N>_REPORT.md` (what changed, test counts, anything deferred, a short phone test checklist) and tell Eekash where the APK is.
- Automate tests wherever possible: unit, widget, migration, golden and integration tests.

## The plan

1. **Stage 0 — data model and backup V2:** `docs/stage0/STAGE0_DATA_MODEL_PLAN.md`. Start here.
2. **Stage 1 — navigation shell (Home · History · Care · Insights + add button), Home, add sheet.**
3. **Stage 2 — forms:** refuel ("enter any two" of litres, price per litre and total), expense, service, odometer.
4. **Stage 3 — History and Insights** (Costs, Fuel, Earnings), with Insights → History scope.
5. **Stage 4 — Care:** Due, Documents and Maintenance tabs, MOT/document detail, snooze.
6. **Stage 5 — Earnings detail, Vehicles & data (backup nudge, reports builder), first-run setup.**
7. **Then:** the ranked improvements list (necessary → important → improvements → extras), including Play Store readiness.

Screen designs (the target for Stages 1–5): `docs/design/screens/*.dc.html` (one file per screen; read the HTML and inline styles as the visual spec). Each stage has a brief in `docs/stage<N>/`.
Match the layout, wording and behaviour. Use Material 3 and the app's existing theme system; adapt colours to the theme rather than hard-coding the mockup hex values.

## Rules that must never be broken

- Don't change the Android package `com.eekashaenuga.drivetracker`, the namespace or the signing config. Never read, copy or commit anything from the signing folder or keystore.
- Database migrations are **additive only**, and V5 and V6 databases must both migrate. V1 backups must still restore.
- Money is stored in integer minor units. No floating point for stored money.
- **Unknown ≠ zero.** Never fabricate values to make a screen look complete, and never back-fill guessed data for legacy rows.
- Don't call gross-minus-linked-costs "profit". Show net only when the user confirms the direct costs are complete.
- Fuel economy is full-to-full only. A missed-fill marker restarts the chain, and units are never mixed.
- Don't add the internet permission, broad storage, location or camera permissions.
- Keep vehicle scopes explicit and never mix vehicles' data.
- Forms must work with the keyboard open, large text, narrow screens and landscape.
- Compliance wording is human and honest: a missing date is "No due date recorded", never "overdue".
- Destructive actions are clear and recoverable where possible.

## Commands

```
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```
