# Vehnora V1.3 — Stage 1: App shell, Home and Add sheet

**Branch:** `feature/v1.3-stage1-shell`, created from `feature/v1.3-stage0-data`
**Design source:** `docs/design/screens/*.dc.html`. Each file is one phone screen (390×844) written as HTML with inline styles. Read them as the visual spec: layout, spacing, wording, colours and states. Ignore `<script>` blocks, `support.js` and `{{…}}` placeholders. The screens link to each other with `href="X.dc.html"`; those links show the navigation.

Stage 1 changes how the app is organised and what you see first. Forms, History, Insights and Care internals keep their current look and get restyled in later stages. Here they only need to be **reachable from the new shell**.

---

## 1. Theme (do this first; every later stage uses it)

- Material 3 `ColorScheme.fromSeed` with seed `#0B6E63` (teal), light and dark. Then tune the key roles to the design: primary `#0B6E63`, light surface/background `#F4F7F6`, cards `#FFFFFF`, outline `#BFCBC7`, main text `#16201D`, secondary text `#55625E`.
- Category accents as theme extensions, not hard-coded at call sites: fuel teal `#0B6E63` / container `#D7EEE9`; expense amber `#8A4B06` / `#FDEBD3`; service blue `#1F5A96` / `#E3EEF9`; earnings violet `#4B3F9E` / `#E6E3F5`; neutral `#3D4845` / `#EDF1F0`; error `#B3261E`. Give dark mode its own tuned equivalents with at least 4.5:1 text contrast.
- **Font: Plus Jakarta Sans, bundled as assets** (`assets/fonts/`, weights 400/500/600/700, with its OFL licence file registered in `LicenseRegistry`). **Don't use the `google_fonts` package to download at runtime**: the app has no INTERNET permission, and that must stay.
- Shapes: cards 20 dp radius, chips 10 dp, buttons fully rounded. Keep the existing user theme setting (system/light/dark).

## 2. App shell

- A bottom `NavigationBar` with 4 destinations: **Home · History · Care · Insights**. Icons and labels as in the designs; the active destination has a pill indicator.
- Each tab keeps its own navigation stack and scroll position (`StatefulShellRoute`, or an `IndexedStack` with nested navigators, whichever fits the existing router).
- **Back button:** on a non-Home tab's root, back goes to Home; on Home, it exits.
- **Add button:** an extended-radius FAB (60 dp, 20 dp radius, primary colour) on Home and History. It opens the Add sheet (Section 4).
- **Vehicle switcher:** a chip at the top of Home (vehicle nickname plus registration and a chevron). It opens a bottom sheet listing vehicles, with "Add vehicle" at the end. The selected vehicle applies to every tab, as the current vehicle context does today.
- **Vehicles & data:** the round icon button at the top right of Home opens the existing settings / data-safety screens, grouped under one "Vehicles & data" page as in `More.dc.html`: vehicle cards, a backup card (wire `BackupStatus` from Stage 0: "Last backup N days ago · M records changed since" or "No backup made with this version yet", with **Back up now** and **Restore…**), a Reports link (to the existing report flow), then rows for Units & currency, Notifications (show the existing sync-health state), Appearance, Fuel calculator and Send feedback (`mailto:` intent, nothing tracked), and an "All data on this device" footer.
- **Care tab:** a segmented control with three segments: **Due · Documents · Maintenance**. For now, each segment hosts the **existing** Reminders, Documents and Maintenance screens. Stage 4 restyles them.
- **Insights tab:** the existing Insights experience (Stage 3 restyles it). History: the existing History V2.
- **Notification routing:** warm and cold routes must still land on the right screen inside the right tab. All existing routing tests must pass. Add tests for routing into Care.

## 3. Home (`Main.dc.html`)

Top to bottom, for the selected vehicle:

1. **Header:** vehicle switcher chip on the left, Vehicles & data button on the right.
2. **Odometer:** the latest known reading (max over refuels, odometer entries and services, as Stage 0's Home queries already do), its unit, and its source and age ("From refuel · 2 days ago"), plus an **Update** button that opens the odometer entry form. No readings yet: "No odometer reading yet" with the same button.
3. **Coming up card** (title plus "See all", which goes to Care → Due): the next **3** items across documents, maintenance and vehicle tax, sorted by urgency. Each row has an icon tile (MOT/TAX/INS text tiles or a wrench), a title, a detail line and a right-side value:
   - Date-based: "N days" (amber pill if ≤30 days, error colour if overdue: "Expired N days ago").
   - Mileage-based: "N mi" left (blue). Dual schedules show "Due at X mi or <date>" in the detail line.
   - **Undated tax:** "No due date recorded" with an **Add date** action. Never show it as overdue.
   - No items: "Nothing due — add your MOT, insurance or tax dates" with an Add action.
4. **Two stat cards** in a row:
   - **Spent · <month>:** the total recorded spend this calendar month, a two-segment bar (fuel vs everything else) and a "Fuel £x · Other £y" line. Use `spendByCategoryBetween`. Zero records this month → "£0.00" is correct (known zero). Tapping opens Insights → Costs.
   - **Last full-to-full:** the economy of the latest valid interval in the vehicle's economy unit, then "From N fills, X mi". The delta line ("▲ 0.8 vs your average") shows **only if** the vehicle has ≥2 valid intervals; otherwise leave it out. No valid interval yet → "Needs two full fills" helper text and **no number**. Tapping opens Insights → Fuel.
5. **Recent:** the last 2 records of any type (icon, title, detail, amount; earnings in green with "+"), with a "History" link to the History tab.

**Empty states:**
- No vehicles at all: the existing add-vehicle flow (Stage 5 replaces it with first-run).
- A vehicle with no records: replace the stat cards and Recent with one card, "Add your first refuel to start tracking costs and economy", with a Refuel button.

**Performance:** use Stage 0's targeted queries. Home must not run a full-table read. Keep the Stage 0 performance and query-plan tests passing, and add Home to the query-plan check if any new query appears.

## 4. Add sheet (`QuickAdd.dc.html`)

- A modal bottom sheet with a drag handle, the title "Add a record" and the subtitle "to <vehicle> · <reg>", plus a close button.
- A 3×2 grid of tiles with category colours: **Refuel · Expense · Service · Earnings · Document · Odometer**. Each opens the existing form for the selected vehicle.
- **Repeat a recent one** (up to 2 rows, only when there's data):
  - the last refuel's station: opens the refuel form **pre-filled** with the station, fuel grade, full-tank toggle and last price per litre. **Never pre-fill odometer, litres, total or date.**
  - the most recently used income activity template: opens the income form with that template selected.
  - Nothing is saved without the user pressing Save.
- A **Fuel calculator** outlined button at the bottom, opening the existing calculator.

## 5. Accessibility and layout

- Every tappable target ≥48 dp. Icon-only buttons have semantic labels. The Coming up and Recent rows read as one sentence in TalkBack (for example "MOT expires 14 December 2026, 18 days left").
- Must work at text scale 2.0 and in landscape without clipping. Cards wrap rather than truncate money values.
- Respect "remove animations" (the reduced-motion accessibility setting).

## 6. Tests

- Shell: tab switching keeps state; back-button rules; FAB present on Home/History only; the vehicle switch updates all tabs.
- Home widget tests for each state: full data, no records, no odometer, no valid economy interval, exactly one interval (no delta line), undated tax, overdue item, mileage-only item, a month with zero spend.
- Coming up ordering: mixed date and mileage items, overdue first, max 3.
- Add sheet: each tile routes to the right form with the vehicle preselected; repeat-recent pre-fills only the allowed fields; no record is created without Save.
- Golden tests: Home and Add sheet, light and dark, at text scale 1.0 and 2.0, on a 390×844 surface.
- All existing tests (545) plus the new ones pass; `flutter analyze` is clean.

## 7. Out of scope (later stages)

Restyling the forms (Stage 2), History and Insights (Stage 3), Care internals and the MOT detail (Stage 4), Earnings detail, the reports builder and first-run (Stage 5).

## 8. Done means

- [ ] Theme, bundled font and category accents in place (light and dark)
- [ ] Shell with 4 tabs, per-tab stacks, back rules, FAB, vehicle switcher, Vehicles & data page
- [ ] Home matches `Main.dc.html` with every state above
- [ ] Add sheet matches `QuickAdd.dc.html`, including safe pre-fill
- [ ] Notification routing still passes; Care routing added
- [ ] Tests and goldens added; the full suite passes; analyzer clean
- [ ] `docs/stage1/STAGE1_REPORT.md` with before/after screenshots (from the goldens) and a phone checklist
- [ ] Debug APK built; the report reminds Eekash to build a release APK for upgrade testing
