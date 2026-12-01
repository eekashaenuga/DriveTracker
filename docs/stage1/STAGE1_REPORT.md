# Stage 1 report: app shell, Home and Add sheet

Branch `feature/v1.3-stage1-shell` (pushed as `feature/v1.3-stage1-shell-73j0f7`), created from `feature/v1.3-stage0-data`.
Version stays **1.3.0+4**, schema **V7**, backup format **V2**. No schema or backup changes in this stage.
The package, namespace and signing config are unchanged. No new permissions: the font is bundled, so the app still has no INTERNET permission.

| Commit | Section |
|---|---|
| `404ea35` | Stage 1 brief, design screens and CLAUDE.md update |
| `e874232` | §1 V1.3 theme, category accents and bundled Plus Jakarta Sans |
| `6f14e8d` | §2 App shell, Care tab, Vehicles & data and Care routing |
| `2ffe745` | §3 Home matches `Main.dc.html` |
| `50aad26` | §4 Add sheet matches `QuickAdd.dc.html` |
| `0e6a176` | Goldens, Home row layout fixes, Q6 decided |
| `3ca52a2` | Goldens: icon font found on case-sensitive file systems, 3% cross-platform tolerance |

## Tests and analysis

- `flutter analyze`: **no issues**.
- `flutter test`: **599 passed, 0 failed**. That is the 545 tests from Stage 0 plus 54 new ones. Last run on Linux (Flutter 3.47.9); earlier runs were on the Windows PC.

| New test file | Tests | Covers |
|---|---|---|
| `stage1_theme_test.dart` | 8 | Design key colours, category accents, 4.5:1 text contrast in light and dark, bundled font and V1.3 shapes, the licence is registered and no runtime font download happens |
| `stage1_shell_test.dart` | 7 | 4 tabs; add button on Home and History only; each tab keeps its own stack; back rules (inside the tab, then Home, then exit); a vehicle switch applies to every tab; "See all" opens Care → Due; Care routing scoped to a vehicle; reduced motion |
| `stage1_home_test.dart` | 12 | Full data, no records, no odometer, no valid interval, exactly one interval (no delta line), L/100 km unit, undated tax, overdue item, mileage-only item, a month with zero spend (a known £0.00), TalkBack sentences, text scale 2.0 and landscape |
| `stage1_coming_up_test.dart` | 9 | Ordering (overdue first, mixed date and mileage, max 3), undated tax never overdue, skipped items, wording for expired, overdue and dual schedules |
| `stage1_add_sheet_test.dart` | 10 | Header, tiles and calculator; each tile opens the right form for the selected vehicle; repeat refuel pre-fills only station, fuel grade, full tank and price per litre; repeat earnings selects the template; nothing is saved without Save; text scale 2.0 and landscape |
| `stage1_golden_test.dart` | 8 | Home and Add sheet, light and dark, text scale 1.0 and 2.0, 390×844 |

Existing tests that changed, and why (the expectations changed on purpose):
- **More → Vehicles & data.** `MoreScreen` was replaced by `VehiclesDataScreen`. Tests that opened More now use the Home "Vehicles & data" button (`app_flow_test`, `data_safety_test`, `fuel_calculator_widget_test`, `reminders_experience_test`).
- **Home wording.** `polish_widget_test` now expects the new Coming up row ("Vehicle tax due", the date, "4 days") instead of the old "Tax: Tax record · Due …" line. It still checks that tax is never worded as "expires".
- **Add sheet grid.** The old "narrow two-column grid" test now checks the design's three-column grid on a 360 dp phone.

**Goldens across platforms.** The goldens were generated on Windows. On Linux they differed by about 2% of pixels, from text anti-aliasing alone; the layout was identical. Two fixes:
- The icon font was being looked up as `materialicons-regular.otf`. That works on Windows, which ignores letter case, but not on Linux.
- A shared `test/flutter_test_config.dart` now allows up to 3% pixel difference. A moved card or a missing row changes far more than that.

To regenerate after an intended visual change: `flutter test --update-goldens test/stage1_golden_test.dart`.

## What changed

**§1 Theme.**
- `ColorScheme.fromSeed(#0B6E63)` for light and dark, with the design's key roles (surface `#F4F7F6`, cards white, outline `#BFCBC7`, text `#16201D` / `#55625E`).
- Category accents (fuel, expense, service, earnings, neutral, error) are a `ThemeExtension` (`DTCategoryColors`). Dark mode has its own tuned values with at least 4.5:1 contrast, checked by tests.
- Plus Jakarta Sans 400/500/600/700 is bundled in `assets/fonts/`, and its OFL licence is registered in `LicenseRegistry`.
- Shapes: cards 20 dp, chips 10 dp, buttons fully rounded. The system/light/dark setting is kept. Android launch colours were updated to match.

**§2 Shell.**
- `NavigationBar` with Home · History · Care · Insights and a pill indicator. Each tab has its own nested navigator inside an `IndexedStack`, so stacks and scroll positions are kept.
- Back works inside the tab first, then returns to Home, then exits.
- The 60 dp add button (20 dp radius) shows on Home and History only.
- The vehicle switcher chip opens the vehicle sheet, with "Add vehicle" at the end. The selected vehicle applies to every tab.
- **Vehicles & data** (`More.dc.html`):
  - vehicle cards
  - a backup card wired to `BackupStatus`, with **Back up now** and **Restore…**
  - a Reports link
  - rows for Units & currency, Notifications (shows the sync-health state), Appearance, Fuel calculator and Send feedback (a `mailto:` intent, nothing tracked)
  - the "All data on this device" footer
- **Care** has a Due · Documents · Maintenance segmented control that hosts the existing screens.
- Notification routing lands inside the right tab, warm and cold. Care routing is new and tested.

**§3 Home.**
- **Odometer:** the latest reading with its source and age, or "No odometer reading yet". **Update** opens the odometer form.
- **Coming up:** up to 3 items, sorted by urgency (`coming_up.dart`).
  - Date-based: an amber pill at 30 days or less; "Expired N days ago" in the error colour.
  - Mileage-based: "N mi" left. Dual schedules show "Due at X mi or <date>".
  - Undated tax: "No due date recorded" with **Add date**, never shown as overdue.
  - Nothing due: an empty state with an Add action.
- **Spent · <month>:** the total with a fuel/other bar. A month with no spend shows a known £0.00, not a blank.
- **Last full-to-full:** economy in the vehicle's unit, the change against your average (only when there are 2 or more intervals), and "From N fills, X mi". With no valid interval it shows helper text and no number.
- **Recent:** the last records, with titles as in the design (for example "Refuel · Full").
- With no records at all, a first-refuel card replaces the stats and Recent.
- At large text sizes, a row's value moves under its text and money values wrap rather than truncate.

**§4 Add sheet.**
- Drag handle, "Add a record", "to <vehicle> · <reg>" and a close button.
- A 3×2 grid of category tiles. Each opens the existing form for the selected vehicle.
- **Repeat a recent one:** the last refuel opens the refuel form pre-filled with station, fuel grade, full tank and the last price per litre. Odometer, litres, total and date are never pre-filled. The most recently used earnings template opens the income form with that template selected. Nothing is saved until the user presses Save.
- A **Fuel calculator** outlined button at the bottom.

**§5 Accessibility.** Tap targets are at least 48 dp, and icon-only buttons have labels. Coming up and Recent rows read as one sentence (for example "MOT expires 14 December 2026, 18 days left"). Tests cover text scale 2.0 and landscape. When "Remove animations" is on, routes and sheets appear without animation.

**Open question Q6 (decided):** a dismissed reminder stays dismissed until its item is edited or renewed. Recorded in `docs/stage0/OPEN_QUESTIONS.md`.

## Screenshots (from the goldens)

| | Light | Dark |
|---|---|---|
| Home, text 1.0 | ![](../../test/goldens/home_light_1x.png) | ![](../../test/goldens/home_dark_1x.png) |
| Home, text 2.0 | ![](../../test/goldens/home_light_2x.png) | ![](../../test/goldens/home_dark_2x.png) |
| Add sheet, text 1.0 | ![](../../test/goldens/add_sheet_light_1x.png) | ![](../../test/goldens/add_sheet_dark_1x.png) |
| Add sheet, text 2.0 | ![](../../test/goldens/add_sheet_light_2x.png) | ![](../../test/goldens/add_sheet_dark_2x.png) |

There are no "before" goldens: V1.2 had no golden tests, and this stage did not add any for the old screens. Compare against the V1.2 app on the phone.

## Deferred or worth knowing

- **Debug APK not built in the cloud session.** The cloud container's network blocks `dl.google.com`, so the Android SDK can't be installed there. Build it on the PC (see below).
- Forms, History, Insights and Care internals keep their V1.2 look and only sit inside the new shell. They get restyled in Stages 2–4, as the brief says.
- The golden tolerance (3%) is shared by all golden tests. Lower it if goldens are only ever checked on one OS.

## Building the APKs (on the PC)

```
git fetch origin feature/v1.3-stage1-shell-73j0f7
git checkout feature/v1.3-stage1-shell-73j0f7
flutter pub get
flutter build apk --debug
```

The APK is at `build\app\outputs\flutter-apk\app-debug.apk`.

**Also build a release APK** (`flutter build apk --release`, with your own signing set-up) and install it **over V1.2.0** to test the upgrade path. A debug APK can't upgrade the signed release build.

## Phone checklist (Pixel 4a and Moto Edge 50 Pro)

1. Upgrade over V1.2.0 (release APK): your data is all there, and the app opens on Home.
2. Home shows the odometer with its source and age; **Update** opens the odometer form.
3. Coming up: MOT, insurance and tax show the right days and colours; undated tax says "No due date recorded" with **Add date**; **See all** opens Care → Due.
4. Spent and Last full-to-full match what Insights shows for the same vehicle and month.
5. Switch tabs, scroll, open something, then switch back: each tab is where you left it.
6. Back on History, Care or Insights goes to Home; back on Home exits.
7. The add button shows on Home and History only. Each tile opens the right form for the current vehicle.
8. Repeat refuel pre-fills station, fuel grade, full tank and price only. Close without saving: no record is created.
9. Switch vehicle from the Home chip: History, Care and Insights follow.
10. Vehicles & data: the backup card shows the right status; Back up now, Restore…, Reports, Fuel calculator and Send feedback all work.
11. Tap a reminder notification with the app closed and with it in the background: it opens the right Care screen.
12. Dark mode, font size at maximum, landscape, and "Remove animations": nothing clips or overlaps.
