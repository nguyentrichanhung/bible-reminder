# Bible Reminder 1.0, Plan 1: New UI, Rewards and Reminder

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Rebuild Start, Today, Journal, Album and Settings in English using the approved "paper and ink on DESIGN.md" system, with 12 paintings, local milestones, a user-chosen reading app, one combined reading history, and a daily reminder on Android.

**Architecture:** Move state and refresh logic out of `main.dart` into an `AppController` (a `ChangeNotifier`) over `LocalStore`, which reaches SQLite schema v4. Screens are stateless views of the controller. Android-only features (the app list, reminders) use two Kotlin method channels with no new Flutter plugins. The only new dependency is `flutter_svg`, for painting assets.

**Tech Stack:** Flutter 3.50.1 / Dart, `material_ui`, `sqflite` (`sqflite_common_ffi` in tests), `flutter_svg`, Kotlin (`UsageStatsManager`, `AlarmManager`, notifications).

**Spec:** `docs/superpowers/specs/2026-12-01-bible-reminder-v1-design.md`. Approved mockups are in `.superpowers/brainstorm/1246172-1796093745/content/` (`design-md-align.html` is the visual system, `start-journal.html`, `album-rewards.html`, `account-settings.html`). This is plan 1 of 3. Plan 2 covers Community and Supabase; plan 3 covers the Android release (signing, icon, app name, legal pages, backup flag, Play Console).

## Global Constraints

- **Toolchain.** Run every command from the repo root with `export PATH=/home/goback-server/sdk/flutter/bin:/home/goback-server/sdk/android/platform-tools:$PATH`. Never run two Flutter builds in the same checkout at once (`docs/testing/mvp.md` records a race).
- **Language.** All UI copy is English and lives only in `app/lib/ui/strings.dart`. Short strings (labels, titles, buttons) never end with a period. Never use exclamation marks.
- **Colours.**
  - Canvas `#f7f7f5`; tiles `#ffffff`; hairline `#e6e6e6`; soft rule `#f1f1f1`.
  - Ink `#000000`; muted text `#555555`.
  - The one accent is ribbon red `#9E2B25`. It marks progress, today and the Start step marks, and nothing else.
  - Today's figure sits in a cream block `#f4ecd6`. Locked painting pieces are `#E9E4DA`.
- **Shape.**
  - Radius 8 for tiles and inputs, 24 for the colour block and bottom sheets, a pill for buttons and chips. 40px round icon buttons.
  - No shadows. At most one colour block per screen. Spacing only from 4, 8, 12, 16, 24, 32, 48.
- **Selection** means a black fill with white text: bottom tabs, the Week/Month/Year switch, goal chips. The primary button is black; the secondary button is white with a hairline border.
- **Type.**
  - Newsreader 400 for screen titles, big figures and Bible verses.
  - Inter Tight 400/500 for everything else in the UI.
  - JetBrains Mono at 11px for dates and metadata, in sentence case.
  - All three are bundled in the app (OFL) and never fetched at runtime. Figures use tabular numbers.
- **Durations** read `14 min` below an hour, `2 h` on the hour, and `3 h 40 min` otherwise.
- **Measurement rules.**
  - Never show missing permission, missing data or an unavailable source as `0 min`.
  - Missed days never remove progress or unlocked pieces.
  - Usage data never leaves the device. (This plan adds no network code.)
- **Persistence.**
  - Keep painting ids `seed`, `sea`, `valley`, so stored `unlocked_pieces` rows (`seed-1` and so on) stay valid.
  - SQLite moves from version 3 to 4, and existing v3 data must survive the upgrade.
- **iOS.**
  - iOS keeps `IOSUsageSource` (unavailable/reportOnly).
  - On iOS, Start shows only the Goal step, and Settings hides Reading app, Usage access and Reminder.
  - iOS code is "unverified" because no Mac is available.

## Review Focus

1. **Catch-up re-measures a past day after Android has pruned its events.** The stored minutes must never go down: the upsert keeps the larger value. *(Task 2: `upsert keeps the larger seconds for a date`)*
2. **The user switches reading app in the middle of a day.** Today's minutes from the old app stay, and the history is not reset. *(Task 6: `switching reader keeps history and today's minutes`)*
3. **The goal changes after past days are recorded.** Re-measuring a past day must not rewrite its `goal_minutes`; only today's row takes the new goal. *(Task 2: `goal_minutes is fixed for past days`)*
4. **The reading app is uninstalled, or usage access is revoked, after onboarding.** Today shows "Your reading app isn't installed" or "Allow usage access" with an action, never `0 min` or an endless "not ready". *(Task 9: `reader missing shows choose app`, `permission missing never shows minutes`)*
5. **Reboot, clock change, or notification permission denied.** The alarm is rescheduled on boot and on time or zone change. When permission is denied, the reminder stays off and Settings shows it off. *(Task 7: `nextTrigger` cases; Task 12: `denied permission leaves reminder off`)*

---

## File Structure

| Path | Responsibility |
|---|---|
| `app/assets/fonts/` | Newsreader, Inter Tight and JetBrains Mono variable TTFs, plus their OFL texts |
| `app/assets/paintings/<id>.svg` | 12 paintings, 300×300 viewBox |
| `app/lib/ui/editorial_theme.dart` | `ThemeData` and the colour, spacing and type tokens (`Ink`, `Space`, `TypeStyles`) |
| `app/lib/ui/strings.dart` | All English copy |
| `app/lib/ui/format.dart` | Duration and date formatting |
| `app/lib/ui/widgets/painting_view.dart` | SVG painting with locked pieces masked |
| `app/lib/ui/widgets/milestone_card.dart` | Share-card template, reused by plan 2 |
| `app/lib/domain/album.dart` | Sets, 12 paintings, verses, thresholds, `Album` |
| `app/lib/domain/milestones.dart` | Milestone codes and evaluation |
| `app/lib/domain/journal.dart` | Week/Month/Year buckets with per-day goal |
| `app/lib/domain/usage.dart` | Adds `UsageStatus.readerMissing` and `UsageDay.goalMinutes` |
| `app/lib/data/local_store.dart` | Schema v4, combined history, settings, milestones |
| `app/lib/data/refresh_coordinator.dart` | Serialized measure-and-store, no source key |
| `app/lib/data/device_apps.dart` | `ReaderApp`, `listReaderApps`, `rankReaderApps` |
| `app/lib/data/reminder_channel.dart` | Dart side of the reminder channel |
| `app/lib/app/app_controller.dart` | App state, load, catch-up refresh, settings mutations |
| `app/lib/main.dart` | `startApp`, `MyApp` shell, routes Start ↔ Home tabs |
| `app/lib/screens/start_screen.dart` | 4-step onboarding; `GoalPicker` and `ReaderPicker` are reused by Settings |
| `app/lib/screens/today_screen.dart`, `journal_screen.dart`, `album_screen.dart`, `painting_screen.dart`, `milestone_screen.dart`, `settings_screen.dart`, `community_screen.dart` | Views |
| `app/android/app/src/main/kotlin/.../UsageAccessBridge.kt` | Adds `listLaunchableApps` and `readerMissing`; extracts `readSelectedAppSeconds` |
| `app/android/app/src/main/kotlin/.../Reminder.kt` | `ReminderLogic` (pure), `ReminderScheduler`, `ReminderReceiver`, `RescheduleReceiver` |
| `app/android/app/src/main/kotlin/.../MainActivity.kt` | Registers the reminder channel and handles the permission result |
| `DESIGN.md` | New "App" section |

---

### Task 1: Visual tokens, fonts, copy and formatting

**Files:**
- Create: `app/assets/fonts/{Newsreader.ttf,InterTight.ttf,JetBrainsMono.ttf,OFL-Newsreader.txt,OFL-InterTight.txt,OFL-JetBrainsMono.txt}`, `app/lib/ui/strings.dart`, `app/lib/ui/format.dart`
- Modify: `app/pubspec.yaml` (fonts, `assets/paintings/`, `flutter_svg`), `app/lib/ui/editorial_theme.dart`
- Test: `app/test/format_test.dart`

**Interfaces:**
- Produces:
  - `String formatDuration(int seconds)`
  - `String longDate(DateTime d)` → `Tuesday, December 1`
  - `String shortDate(DateTime d)` → `Mon, Nov 30`
  - `String monthDay(DateTime d)` → `Nov 25`
  - `String monthName(int month)` → `December`
  - `String weekdayInitial(DateTime d)` → `Mo`, `Tu`, … `Su`
  - `class Ink` with `static const Color canvas, tile, hairline, rule, ink, muted, ribbon, cream, locked`
  - `class TypeStyles` with `static TextStyle title` (Newsreader 30), `display` (Newsreader 88, tabular), `figure` (Newsreader 44), `verse` (Newsreader 17, height 1.45), `body` (Inter Tight 15), `label` (Inter Tight 13), `meta` (JetBrains Mono 11, muted)
  - `ThemeData editorialTheme`
  - `abstract final class S` holding the strings below.

- [ ] **Step 1: Download fonts.** From `https://github.com/google/fonts/raw/main/`, save `ofl/newsreader/Newsreader%5Bopsz,wght%5D.ttf` → `Newsreader.ttf`, `ofl/intertight/InterTight%5Bwght%5D.ttf` → `InterTight.ttf`, `ofl/jetbrainsmono/JetBrainsMono%5Bwght%5D.ttf` → `JetBrainsMono.ttf`, and each folder's `OFL.txt` → `OFL-<Family>.txt`. Register the three families in `pubspec.yaml`. Add the asset folder `assets/paintings/` and run `flutter pub add flutter_svg`.

- [ ] **Step 2: Write the failing test** `app/test/format_test.dart`:

```dart
test('formatDuration', () {
  expect(formatDuration(0), '0 min');
  expect(formatDuration(14 * 60 + 59), '14 min');
  expect(formatDuration(120 * 60), '2 h');
  expect(formatDuration(220 * 60), '3 h 40 min');
});
test('dates', () {
  final d = DateTime.utc(2026, 12, 1);
  expect(longDate(d), 'Tuesday, December 1');
  expect(shortDate(DateTime.utc(2026, 11, 30)), 'Mon, Nov 30');
  expect(monthDay(DateTime.utc(2026, 11, 25)), 'Nov 25');
  expect(weekdayInitial(d), 'Tu');
});
```

- [ ] **Step 3: Run it and check it fails.** `cd app && flutter test test/format_test.dart` should FAIL, because the functions don't exist yet.

- [ ] **Step 4: Implement `format.dart`, `strings.dart` and the theme.** Use hand-written English month and weekday arrays (no `intl`). `editorialTheme`:
  - `scaffoldBackgroundColor: Ink.canvas`, default font family `InterTight`.
  - `FilledButton`: black pill, height 48.
  - `OutlinedButton`: white pill, `#e6e6e6` border.
  - `NavigationBar`: indicator is a black pill, and the selected icon and label are white.
  - `Divider`: `Ink.rule`. No elevation anywhere. `ColorScheme.error` stays ink.

  `strings.dart` holds exactly this copy:

```dart
abstract final class S {
  static const tabs = ['Today', 'Journal', 'Album', 'Community'];
  static const cont = 'Continue', save = 'Save', openSettings = 'Open Settings';
  // Start
  static const goalTitle = 'How long do you want to read each day?';
  static const minutes = 'minutes';
  static const goalError = 'Enter a number from 1 to 180';
  static const decrease = 'Decrease by one minute', increase = 'Increase by one minute';
  static const readerTitle = 'Where do you read your Bible?';
  static const showAllApps = 'Show all apps', noApps = 'No apps found';
  static String accessTitle(String app) => 'Let Bible Reminder see your time in $app';
  static const accessBody = 'Android calls this Usage access. Only the minutes for the app you picked are counted, and they stay on this phone.';
  static const inSettings = 'In Settings', accessPath = 'Bible Reminder → Permit usage access';
  static const notNow = 'Not now';
  static const reminderTitle = 'When should we remind you?';
  static const everyDay = 'every day';
  static const reminderQuiet = "On days you've already reached your goal, the reminder stays quiet.";
  static const turnOnReminder = 'Turn on reminder', skip = 'Skip';
  // Today
  static String goalPill(int m) => 'Goal $m min';
  static String leftToday(int m) => '$m min left today';
  static const goalReached = 'Goal reached';
  static String overGoal(int m) => '$m min over goal';
  static const allowAccess = 'Allow usage access';
  static const notReady = "Today's time isn't ready yet";
  static const cantMeasure = "Can't measure on this device";
  static const reportOnly = 'Shown in your iPhone Screen Time report';
  static const readerMissing = "Your reading app isn't installed", chooseApp = 'Choose app';
  static String pieceAway(String title, int piece, String t) => '$title · Piece $piece of 3 · $t away';
  static const allComplete = 'All 12 paintings complete';
  static const thisMonth = 'This month', thisYear = 'This year';
  static const newMilestone = 'New milestone';
  // Milestones
  static String completed(String name) => 'Completed $name';
  static String days(int n) => n == 1 ? '1 day' : '$n days';
  static const ofGoalDays = 'of reaching the daily goal';
  static String hours(int n) => '$n hours';
  static const ofReading = 'of reading';
  // Journal
  static const periods = ['Week', 'Month', 'Year'];
  static String reachedOn(int n) => 'goal reached on ${days(n)}';
  static String soFar(String period) => '$period so far';
  static const legend = 'Filled = goal reached · ring = some reading · plain = no data';
  static const today = 'Today', noData = 'No data', partial = 'partial';
  // Album
  static String albumSummary(int done, String total) => '$done of 12 paintings · $total read';
  static String toGo(String t) => '$t to go';
  static const locked = 'Locked', milestones = 'Milestones';
  static String setPosition(String set, int i) => '$set · $i of 3';
  static String completedOn(String date) => 'Completed $date';
  static String toNextPiece(String t) => '$t to the next piece';
  // Settings
  static const settings = 'Settings', reading = 'Reading', reminder = 'Reminder', about = 'About';
  static const dailyGoal = 'Daily goal', readingApp = 'Reading app', usageAccess = 'Usage access';
  static const on = 'On', off = 'Off';
  static const dailyReminder = 'Daily reminder', time = 'Time', version = 'Version';
  // Errors and placeholders
  static const cantOpenData = "Can't open the data on this phone";
  static const cantOpenSettings = "Can't open Settings";
  static const noPosts = 'No posts yet';
}
```

- [ ] **Step 5: Run the test and check it passes.** `flutter test test/format_test.dart` should PASS.
- [ ] **Step 6: Commit.** `git add app/assets/fonts app/pubspec.* app/lib/ui app/test/format_test.dart && git commit -m "feat(ui): paper-and-ink tokens, bundled fonts, English copy"`

---

### Task 2: Storage v4 with combined history, per-day goal, settings and milestones table

**Files:**
- Modify: `app/lib/data/local_store.dart`, `app/lib/domain/usage.dart`, `app/lib/data/refresh_coordinator.dart`
- Test: `app/test/local_store_test.dart` (rewrite the source-key cases)

**Interfaces:**
- Produces:
  - `UsageStatus.readerMissing`
  - `UsageDay({…, int? goalMinutes})`; `goalMinutes` is allowed only on measured days.
  - `LocalStore`:
    - `upsertMeasuredDay(UsageDay day, {required int goalMinutes, required bool isToday, required DateTime now}) → Future<void>`
    - `readDays(String fromKey, String untilKey) → Future<List<UsageDay>>`. Rows carry `goalMinutes`; a null in the DB falls back to the current goal at read time.
    - `readAlbum() → Future<Album>`
    - `totalSeconds() → Future<int>`
    - `goalDays() → Future<int>`
    - `readSetting(String key) → Future<String?>`, `writeSetting(String key, String? value) → Future<void>` (null deletes)
    - `readMilestones() → Future<List<Milestone>>`, `markMilestonesSeen(Set<String> codes) → Future<void>`
  - `abstract final class Setting { static const readerPackage = 'reader_package', readerLabel = 'reader_label', reminderEnabled = 'reminder_enabled', reminderMinutes = 'reminder_minutes', installDate = 'install_date', onboardingDone = 'onboarding_done'; }`
  - `RefreshCoordinator({required UsageSource source, required LocalStore store})` with `refresh(DayWindow, {required DateTime observedAt, required int goalMinutes, required bool isToday}) → Future<UsageDay>`
- Consumes: `Album.evaluate` (Task 3) and `evaluateMilestones` (Task 5). Until those tasks land, keep calling the current `Album.evaluate(int, Set<String>)`. Tasks 3 and 5 rewire it.

**Schema v4** (`onCreate`, plus `onUpgrade` when `oldVersion < 4`):
- `usage_days(local_date_key TEXT PRIMARY KEY, seconds INTEGER NOT NULL, observed_at INTEGER, goal_minutes INTEGER)`.
  - Upgrade: create `usage_days_v4`, insert one row per date with the largest `seconds` across source keys (and that row's `observed_at`) and `goal_minutes = NULL`, drop the old table, rename.
- `unlocked_pieces` gains `unlocked_at INTEGER`.
- `settings(key TEXT PRIMARY KEY, value TEXT NOT NULL)`.
  - `install_date` is written on create as the local date key of `now`.
  - On upgrade it is the earliest `usage_days` key, or today if the table is empty.
  - On upgrade from a DB that has a goal, also write `onboarding_done = '0'`, so the existing user picks a reader app.
- `milestones(code TEXT PRIMARY KEY, achieved_at INTEGER NOT NULL, seen INTEGER NOT NULL DEFAULT 0)`.

- [ ] **Step 1: Write failing tests** in `local_store_test.dart`:

```dart
test('upsert keeps the larger seconds for a date', () async {
  await store.upsertMeasuredDay(day('2026-11-28', 1500), goalMinutes: 20, isToday: false, now: t0);
  await store.upsertMeasuredDay(day('2026-11-28', 300), goalMinutes: 20, isToday: false, now: t1);
  expect((await store.readDays('2026-11-28', '2026-11-29')).single.seconds, 1500);
});
test('goal_minutes is fixed for past days', () async {
  await store.upsertMeasuredDay(day('2026-11-28', 900), goalMinutes: 15, isToday: true, now: t0);
  await store.upsertMeasuredDay(day('2026-11-28', 1000), goalMinutes: 30, isToday: false, now: t1);
  expect((await store.readDays('2026-11-28', '2026-11-29')).single.goalMinutes, 15);
});
test('today takes the new goal', () async { /* isToday: true twice, 15 then 30 → 30 */ });
test('v3 database upgrades to one combined history', () async {
  // open a raw v3 DB with the old CREATE statements, insert ('pkg.a','2026-11-28',600) and ('platform','2026-11-28',900),
  // plus unlocked 'seed-1' and goal 20, close it, then LocalStore.open the same path
  expect((await store.readDays('2026-11-01', '2026-12-31')).single.seconds, 900);
  expect((await store.readAlbum()).unlockedPieceIds, contains('seed-1'));
  expect(await store.readSetting(Setting.installDate), '2026-11-28');
  expect(await store.readSetting(Setting.onboardingDone), '0');
});
test('settings round-trip and delete', () async { /* write 'x', read 'x', write null, read null */ });
test('non-measured days are never stored', () async { /* pending day upsert → readDays empty */ });
```

- [ ] **Step 2: Run them and check they fail.** `flutter test test/local_store_test.dart` should FAIL to compile or on its assertions.
- [ ] **Step 3: Implement the v4 schema, migration and new API.**
  - The upsert is a single `INSERT … ON CONFLICT(local_date_key) DO UPDATE SET seconds = MAX(seconds, excluded.seconds), observed_at = CASE WHEN excluded.seconds >= seconds THEN excluded.observed_at ELSE observed_at END, goal_minutes = CASE WHEN ? THEN excluded.goal_minutes ELSE COALESCE(goal_minutes, excluded.goal_minutes) END`, where `?` is `isToday`.
  - `goalDays()` counts rows where `seconds >= COALESCE(goal_minutes, <current goal>) * 60`.
  - Update `RefreshCoordinator` to the new signature, keeping its serialized `_tail` chain.
- [ ] **Step 4: Run the tests and check they pass.** `flutter test test/local_store_test.dart test/reporting_day_test.dart` should PASS. Fix call sites in `main.dart` only enough to compile; Task 6 replaces them.
- [ ] **Step 5: Commit.** `git commit -am "feat(store): schema v4 with combined history, per-day goal, settings"`

---

### Task 3: Reward content (4 sets, 12 paintings, WEB verses)

**Files:**
- Modify: `app/lib/domain/album.dart`, `app/lib/data/local_store.dart` (`_evaluateAlbum` writes `unlocked_at`)
- Test: `app/test/album_test.dart`

**Interfaces:**
- Produces:
  - `class PaintingSet { final String id, title; final List<AlbumPicture> pictures; }`
  - `class AlbumPicture { final String id, title, verse, reference; final List<int> thresholds; String get asset => 'assets/paintings/$id.svg'; String pieceId(int i); }`
  - `const List<PaintingSet> paintingSets` and `List<AlbumPicture> get albumPictures`
  - `PaintingSet setOf(AlbumPicture p)`
  - `class PictureState { picture, Set<int> revealedPieces, DateTime? completedAt, int get revealedCount, bool get complete }`
  - `class Album { List<PictureState> pictures; Set<String> unlockedPieceIds; int totalSeconds; int? nextThresholdMinutes; int completedCount; int? get minutesToNextPiece; PictureState? get current /* first incomplete */; static Album evaluate(int measuredSeconds, Map<String, DateTime?> unlocked); }`
  - `completedAt` is the latest `unlocked_at` among the painting's 3 pieces, or null if any piece's date is missing.

**Exact content** (thresholds are cumulative minutes; verse copy is verbatim WEB, curly quotes as shown):

| Set id · title | id · title | thresholds | reference | verse |
|---|---|---|---|---|
| `peace` · From Seed to Peace | `seed` · The Seed | 15, 30, 60 | Mark 4:28 | For the earth bears fruit: first the blade, then the ear, then the full grain in the ear. |
| | `sea` · Through the Storm | 90, 120, 150 | Mark 4:39 | “Peace! Be still!” The wind ceased, and there was a great calm. |
| | `valley` · Green Pastures | 180, 210, 240 | Psalm 23:2 | He makes me lie down in green pastures. He leads me beside still waters. |
| `light` · Light for the Path | `lamp` · The Lamp | 300, 360, 420 | Psalm 119:105 | Your word is a lamp to my feet, and a light for my path. |
| | `morning` · Morning Mercies | 480, 540, 600 | Lamentations 3:23 | They are new every morning. Great is your faithfulness. |
| | `city` · City on a Hill | 660, 720, 780 | Matthew 5:14 | You are the light of the world. A city located on a hill can’t be hidden. |
| `rivers` · Rivers and Roots | `tree` · The Tree by the Stream | 870, 960, 1050 | Psalm 1:3 | He will be like a tree planted by the streams of water, that produces its fruit in its season, whose leaf also does not wither. |
| | `well` · The Well | 1140, 1230, 1320 | John 4:14 | The water that I will give him will become in him a well of water springing up to eternal life. |
| | `vine` · The Vine | 1410, 1500, 1590 | John 15:5 | I am the vine. You are the branches. |
| `wings` · Wings and Mountains | `eagle` · On Eagles’ Wings | 1710, 1830, 1950 | Isaiah 40:31 | They will mount up with wings like eagles. They will run, and not be weary. They will walk, and not faint. |
| | `sparrow` · The Sparrows | 2070, 2190, 2310 | Matthew 10:31 | Therefore don’t be afraid. You are of more value than many sparrows. |
| | `hills` · The Hills | 2430, 2550, 2700 | Psalm 121:1–2 | I will lift up my eyes to the hills. Where does my help come from? My help comes from Yahweh, who made heaven and earth. |

The references for Lamentations and Matthew are narrowed from the spec's ranges (3:22–23 → 3:23, 10:29–31 → 10:31) so each quoted excerpt matches its reference exactly.

- [ ] **Step 1: Write failing tests:**

```dart
test('12 paintings in 4 sets with stable first ids', () {
  expect(albumPictures.map((p) => p.id).take(3), ['seed', 'sea', 'valley']);
  expect(albumPictures, hasLength(12));
  expect(paintingSets.map((s) => s.pictures.length), everyElement(3));
});
test('thresholds strictly increase and end at 2700', () { /* flatten, check sorted, last == 2700 */ });
test('pieces open by total minutes and are never revoked', () {
  final a = Album.evaluate(61 * 60, {'sea-1': null});
  expect(a.pictures.first.complete, isTrue);
  expect(a.unlockedPieceIds, contains('sea-1'));
  expect(a.nextThresholdMinutes, 90);
  expect(a.minutesToNextPiece, 29);
});
test('all complete', () { expect(Album.evaluate(2700 * 60, {}).nextThresholdMinutes, isNull); });
test('completedAt is the last piece date', () { /* seed-1..3 with dates d1<d2<d3 → completedAt == d3 */ });
```

- [ ] **Step 2: Run them and check they fail.** `flutter test test/album_test.dart` should FAIL.
- [ ] **Step 3: Implement the content and `Album` as described.** `_evaluateAlbum` inserts new pieces with `unlocked_at = now`, and `readAlbum` passes the `{piece_id: unlocked_at}` map.
- [ ] **Step 4: Run the tests and check they pass.** `flutter test test/album_test.dart test/local_store_test.dart` should PASS.
- [ ] **Step 5: Commit.** `git commit -am "feat(album): 12 paintings in 4 sets with WEB verses and release thresholds"`

---

### Task 4: Painting art and `PaintingView`

**Files:**
- Create: `app/assets/paintings/{seed,sea,valley,lamp,morning,city,tree,well,vine,eagle,sparrow,hills}.svg`, `app/lib/ui/widgets/painting_view.dart`
- Test: `app/test/painting_view_test.dart`

**Interfaces:**
- Consumes: `AlbumPicture.asset`, `PictureState` (Task 3).
- Produces: `PaintingView({required PictureState state, BorderRadius radius = BorderRadius.zero})`. It fills its parent with the SVG (`BoxFit.cover`) and covers each piece not in `state.revealedPieces` with a `Ink.locked` third. While the painting is incomplete, 1.5px `Ink.canvas` dividers are drawn at 1/3 and 2/3. Its semantics label reads `'<title>, <n> of 3 pieces'`.

**Art rules (from spec):**
- Square `viewBox="0 0 300 300"`, flat filled shapes only (no strokes thinner than 3, no gradients, no text, no people drawn in detail), warm palette.
- Each vertical third must hold part of the subject, so a single opened piece shows something.
- Start `seed`, `sea` and `valley` from the `seed`, `storm` and `pasture` symbols in `album-rewards.html`, and draw the other nine in the same style. Subjects:
  - lamp: an oil lamp lighting a path at dusk
  - morning: sunrise over fields
  - city: a lit hill town at night
  - tree: a tree by a stream
  - well: a stone well
  - vine: grapevine rows
  - eagle: an eagle over a ridge
  - sparrow: two sparrows on a branch
  - hills: layered hills under a wide sky
- Each file stays under 6 KB.

- [ ] **Step 1: Write failing tests:**

```dart
testWidgets('locked pieces are covered', (t) async {
  await t.pumpWidget(wrap(PaintingView(state: PictureState(albumPictures[0], {0}, null))));
  expect(find.byKey(const ValueKey('locked-1')), findsOneWidget);
  expect(find.byKey(const ValueKey('locked-2')), findsOneWidget);
  expect(find.byKey(const ValueKey('locked-0')), findsNothing);
  expect(find.bySemanticsLabel('The Seed, 1 of 3 pieces'), findsOneWidget);
});
test('every painting asset exists and parses', () async {
  for (final p in albumPictures) { final svg = File('assets/paintings/${p.id}.svg').readAsStringSync(); expect(svg, contains('viewBox="0 0 300 300"')); expect(svg.length, lessThan(6144)); }
});
```

- [ ] **Step 2: Run them and check they fail.** `flutter test test/painting_view_test.dart` should FAIL.
- [ ] **Step 3: Draw the 12 SVGs and implement `PaintingView`** (`SvgPicture.asset` in a `Stack` with `Positioned.fill` thirds keyed `locked-<i>`).
- [ ] **Step 4: Run the tests and check they pass.** `flutter test test/painting_view_test.dart` should PASS. Then check the art by eye: a throwaway test pumps all 12 at 120×120 in a grid and runs `flutter test --update-goldens` to write `paintings.png`. Look at it (all 12 must read as one family, and each single third must show something), then delete the throwaway test and the PNG.
- [ ] **Step 5: Commit.** `git add app/assets/paintings app/lib/ui/widgets app/test/painting_view_test.dart && git commit -m "feat(album): 12 flat paintings and masked painting view"`

---

### Task 5: Milestones (evaluation, persistence and card template)

**Files:**
- Create: `app/lib/domain/milestones.dart`, `app/lib/ui/widgets/milestone_card.dart`
- Modify: `app/lib/data/local_store.dart` (evaluate inside the upsert transaction)
- Test: `app/test/milestones_test.dart`

**Interfaces:**
- Produces:
  - `class Milestone { final String code; final DateTime achievedAt; final bool seen; }`
  - `enum MilestoneKind { painting, set, goalDays, hours }`
  - `MilestoneKind kindOf(String code)`
  - `Set<String> achievedCodes({required Album album, required int goalDays})` → `painting:<id>` for complete paintings, `set:<setId>` when all 3 are complete, `goal-days:<n>` for n ∈ {1, 7, 30, 100, 365} ≤ goalDays, and `hours:<n>` for n ∈ {10, 50, 100} where `album.totalSeconds ≥ n·3600`.
  - `String milestoneLabel(String code)`: `S.completed(title)` for painting and set, `S.days(n)` for goal-days, `S.hours(n)` for hours.
  - `MilestoneCard({required String code, required Album album})` draws the spec template:
    - painting: `PaintingView`, then the title (Newsreader 22), then the verse (`TypeStyles.verse`) and the reference (`meta`).
    - set: the three `PaintingView`s in a row, then the set title.
    - goal-days: `S.days(n)` (Newsreader 48), then `S.ofGoalDays`.
    - hours: `S.hours(n)`, then `S.ofReading`.

    It is a white tile with radius 8 and a hairline border.
- `LocalStore`: after each upsert, inserts any newly achieved code with `achieved_at = now`, `seen = 0` (`INSERT OR IGNORE`). Codes are never deleted.

- [ ] **Step 1: Write failing tests:**

```dart
test('codes for paintings, sets, goal days and hours', () {
  final album = Album.evaluate(240 * 60, {});
  expect(achievedCodes(album: album, goalDays: 7), {'painting:seed','painting:sea','painting:valley','set:peace','goal-days:1','goal-days:7'});
  expect(achievedCodes(album: Album.evaluate(600 * 60, {}), goalDays: 0), contains('hours:10'));
});
test('store records a milestone once with its date and it stays', () async {
  // upsert enough seconds for seed → readMilestones has painting:seed, seen false; second upsert keeps achievedAt
});
test('goal days use each day\'s own goal', () async {
  // day1 900s with goal 15 (reached); change goal to 30; day2 900s with goal 30 (not reached) → goalDays()==1
});
testWidgets('goal-days card text', (t) async { /* pump MilestoneCard(code:'goal-days:30') → '30 days', S.ofGoalDays */ });
```

- [ ] **Step 2: Run them and check they fail.** `flutter test test/milestones_test.dart` should FAIL.
- [ ] **Step 3: Implement the domain, the store hook and the card.**
- [ ] **Step 4: Run the tests and check they pass.** `flutter test test/milestones_test.dart test/local_store_test.dart` should PASS.
- [ ] **Step 5: Commit.** `git commit -am "feat(milestones): local milestone codes and share-card template"`

---

### Task 6: `AppController` with catch-up refresh and a user-chosen reader

**Files:**
- Create: `app/lib/app/app_controller.dart`
- Modify: `app/lib/main.dart`, `app/lib/data/usage_source_factory.dart` (no more `String.fromEnvironment`), `app/lib/data/android_usage_source.dart` (maps `'readerMissing'`)
- Test: `app/test/app_controller_test.dart` (new; port the refresh and stale-request cases from `today_screen_test.dart`), `app/test/app_smoke_test.dart`

**Interfaces:**
- Consumes: the Task 2 store API, `Album` (Task 3), `Milestone` (Task 5).
- Produces:

```dart
class AppController extends ChangeNotifier {
  AppController({required LocalStore store, required UsageSource Function(String? readerPackage) sourceFor,
    DateTime Function()? clock, Duration Function()? deviceOffset, TargetPlatform? platform, ReminderChannel? reminder});
  bool get loaded; bool get loadFailed;
  Goal? goal; String? readerPackage, readerLabel; bool onboardingDone; bool reminderEnabled; int reminderMinutes /* default 420 */;
  bool get isAndroid;
  UsageDay? today; List<UsageDay> days /* from min(Jan 1, today-6) to today, today's status included */;
  DateTime? anchor; Duration reportingOffset; Album? album; int monthSeconds, yearSeconds; List<Milestone> milestones;
  Future<void> load();                       // reads goal/settings, then refresh()
  Future<void> refresh();                    // catch-up, see below; ignores stale results like _request today
  Future<void> saveGoal(Goal goal);          // persists, re-evaluates today's goal, reschedules reminder
  Future<void> setReader(String package, String label); // persists, swaps source, refresh(), reschedules
  Future<bool> setReminder({required bool enabled, int? minutes}); // false when permission denied
  Future<void> completeOnboarding();
  Future<void> markSeen(Set<String> codes);
}
```

- **Catch-up:** on every `refresh()`, measure each local day from `max(installDate, today − 6)` through today, oldest first, through the coordinator with `isToday` true only for today. `today` is the status for today.
  - If `readerPackage` is null on Android, `today` is `UsageDay(status: unavailable)` and nothing is measured.
  - `monthSeconds` and `yearSeconds` sum the stored measured days. A non-measured today contributes nothing.
- **App start:** `MyApp({required AppController controller})`. `startApp(Future<LocalStore> Function() openStore)` builds the controller. On a store failure, it shows a `Scaffold` with `S.cantOpenData`.
- **Routing:** `MyApp` routes to `StartScreen` while `goal == null || !onboardingDone`, and otherwise to the Home shell (`NavigationBar` with `S.tabs`). Until Tasks 8–13 replace the screens, the shell hosts the existing screens.
- **Reminder on start:** call `ReminderChannel.schedule` with the current settings whenever `reminderEnabled` (covers app updates).

- [ ] **Step 1: Write failing tests** with a fake `UsageSource` that records the date keys it was asked for:

```dart
test('catch-up measures from install date, at most 7 days', () async {
  // installDate 2026-11-20, clock 2026-12-01 → asked keys == ['2026-11-25',…,'2026-12-01']
});
test('catch-up stores days read while the app was closed', () async { /* fake returns 1200s for 2026-11-29 → days contains it */ });
test('switching reader keeps history and today\'s minutes', () async {
  // reader A gives today 900s → setReader(B) where B gives today 120s → today.seconds == 900 and earlier days unchanged
});
test('no reader on Android → unavailable, nothing stored', () async { … });
test('stale refresh result is ignored', () async { /* port from today_screen_test */ });
```

- [ ] **Step 2: Run them and check they fail.** `flutter test test/app_controller_test.dart` should FAIL.
- [ ] **Step 3: Implement the controller and rewire `main.dart`.** Add `readerMissing` to `AndroidUsageSource`'s status map.
- [ ] **Step 4: Run the tests and check they pass.** `flutter test` should PASS overall, except screen tests whose Vietnamese strings Tasks 8–13 rewrite. Mark any such test `skip: 'rewritten in Task N'` instead of deleting it.
- [ ] **Step 5: Commit.** `git commit -am "feat(app): controller with catch-up refresh and user-chosen reading app"`

---

### Task 7: Android native app list, reader-missing status and reminder

**Files:**
- Modify: `app/android/app/src/main/kotlin/vn/biblereminder/bible_reminder/UsageAccessBridge.kt`, `MainActivity.kt`, `app/android/app/src/main/AndroidManifest.xml`
- Create: `.../Reminder.kt`, `app/lib/data/device_apps.dart`, `app/lib/data/reminder_channel.dart`
- Test: `app/android/app/src/test/kotlin/vn/biblereminder/bible_reminder/ReminderLogicTest.kt`, `app/test/device_apps_test.dart`

**Interfaces:**
- **Usage channel `vn.biblereminder/usage` additions:**
  - `listLaunchableApps` → `List<Map>` of `{package: String, label: String, icon: ByteArray /* PNG, 96px */}`. These are apps with a `MAIN/LAUNCHER` activity, excluding this app, sorted by label.
  - `readSelectedAppDay` replies `status: 'readerMissing'` when `packageManager.getLaunchIntentForPackage(pkg) == null`.
  - Extract `fun readSelectedAppSeconds(context: Context, pkg: String, start: Long, end: Long): UsageResult` from the existing handler so the receiver reuses it.
- **Manifest:**
  - `<queries><intent><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent></queries>`. Do not request `QUERY_ALL_PACKAGES`.
  - Add `POST_NOTIFICATIONS` and `RECEIVE_BOOT_COMPLETED`, plus the two receivers below.
  - Do not add `SCHEDULE_EXACT_ALARM`.
- **Reminder channel `vn.biblereminder/reminder`:**
  - `schedule {hour:int, minute:int, package:String?, goalMinutes:int, offsetSeconds:int}` → `null`. It stores the config in `SharedPreferences("reminder")` and schedules.
  - `cancel` → `null`.
  - `requestPermission` → `bool`. It returns true below API 33 or when already granted; otherwise it calls `ActivityCompat.requestPermissions` and answers from `onRequestPermissionsResult`.
- **`object ReminderLogic`** (pure, unit-tested):
  - `fun nextTrigger(nowMillis: Long, hour: Int, minute: Int, zone: java.time.ZoneId): Long` is the next occurrence strictly after now.
  - `fun shouldNotify(seconds: Long?, goalMinutes: Int): Boolean = seconds == null || seconds < goalMinutes * 60L`
  - `fun body(seconds: Long?, goalMinutes: Int): String?` returns null when seconds is null, otherwise `"${ceil((goal*60 - s)/60)} min to reach today's goal"`.
- **`ReminderScheduler.schedule(context)`** reads the prefs and calls `AlarmManager.setWindow(RTC_WAKEUP, nextTrigger, 10 * 60_000, PendingIntent→ReminderReceiver)`.
- **`ReminderReceiver`:**
  - Computes today's seconds for the stored package over the local day defined by `offsetSeconds`. A non-`measured` result counts as null.
  - If `shouldNotify` is true, it posts on channel `daily_reminder` ("Daily reminder") with title `Time to read` and the optional body. Tapping opens the reader's launch intent, or `MainActivity` if there is none (`FLAG_IMMUTABLE`).
  - It always reschedules for the next day.
- **`RescheduleReceiver`** (exported, for `BOOT_COMPLETED`, `TIME_SET`, `TIMEZONE_CHANGED`) calls `ReminderScheduler.schedule` when enabled.
- **Dart:**
  - `class ReaderApp { final String package, label; final Uint8List? icon; }`
  - `Future<List<ReaderApp>> listReaderApps()`. It returns `[]` on `MissingPluginException` or `PlatformException`.
  - `List<ReaderApp> rankReaderApps(List<ReaderApp>)` puts first the apps whose label contains "bible" (case-insensitive) or whose package is `com.sirma.mobile.bible.android` (YouVersion), keeping order otherwise. A bool `isBibleApp(ReaderApp)` is exposed for the picker split.
  - `class ReminderChannel { Future<void> schedule({required int minutesOfDay, String? package, required int goalMinutes, required Duration offset}); Future<void> cancel(); Future<bool> requestPermission(); }`. A fake is injectable in tests.

- [ ] **Step 1: Write failing tests.** `ReminderLogicTest`:
  - `nextTrigger` at 06:59 → today 07:00.
  - At 07:00:00 → tomorrow 07:00.
  - Across a DST change in `Europe/Berlin` (2026-03-29), the result is local 07:00.
  - `shouldNotify(1200, 20) == false`, `shouldNotify(null, 20) == true`.
  - `body(1150, 20) == "1 min to reach today's goal"`.

  `device_apps_test.dart`: `rankReaderApps([Chrome, Bible Gateway, YouVersion (package com.sirma.mobile.bible.android, label "YouVersion"), Notes])` returns `[Bible Gateway, YouVersion, Chrome, Notes]`.
- [ ] **Step 2: Run them and check they fail.** `cd app/android && ./gradlew testDebugUnitTest` and `cd app && flutter test test/device_apps_test.dart` should both FAIL.
- [ ] **Step 3: Implement the Kotlin and Dart code.**
- [ ] **Step 4: Run the tests and check they pass.** Both commands above should PASS. Then run `cd app && flutter build apk --debug`, which should succeed.
- [ ] **Step 5: Commit.** `git commit -am "feat(android): launchable app list, reader-missing status, daily reminder"`

---

### Task 8: Start (4 steps)

**Files:**
- Create: `app/lib/screens/start_screen.dart` (replaces `goal_setup_screen.dart`, which is deleted)
- Test: `app/test/start_screen_test.dart` (replaces `goal_setup_test.dart`, carrying over its parse and stepper cases)

**Interfaces:**
- Consumes: `AppController` (Task 6), `listReaderApps`, `rankReaderApps`, `isBibleApp`, `ReminderChannel` (Task 7).
- Produces:
  - `StartScreen({required AppController controller, Future<List<ReaderApp>> Function()? loadApps})`
  - `GoalPicker({required int initial, required ValueChanged<Goal> onDone, required String actionLabel})`
  - `ReaderPicker({required Future<List<ReaderApp>> Function() loadApps, String? selected, required void Function(ReaderApp) onDone})`

  Settings reuses both pickers.
- **Layout per mockup `start-journal.html`:**
  - Step marks: 4 bars, 20×3, red for the current step and those before it.
  - Title: Newsreader 28.
  - **Goal:** 48px round −/+ buttons around a Newsreader 88 figure with `S.minutes` beneath. The figure is an editable field: tapping it opens the number keyboard, and the 1–180 validation shows `S.goalError`. Chips 10/15/20/30 (selected one black). Default 20. Primary `S.cont`.
  - **Reader:** white tiles (radius 8; the selected tile has a red border and a red radio) with a 36px app icon, or a letter tile when there is no icon. Bible apps are listed first, and `S.showAllApps` reveals the rest; if no Bible app is found, show all at once. `S.noApps` when the list is empty. `S.cont` is disabled until an app is selected.
  - **Access:** `S.accessTitle(label)`, `S.accessBody`, a tile with `S.inSettings` / `S.accessPath`, primary `S.openSettings`, and text button `S.notNow`. When the app resumes, if `controller.today?.status` is no longer `permissionMissing`, it advances on its own.
  - **Reminder:** a white tile with the time (Newsreader 64), tap for `showTimePicker`, then `S.everyDay` and `S.reminderQuiet`. Primary `S.turnOnReminder` calls `controller.setReminder(enabled: true, minutes:)` and finishes either way. `S.skip` finishes with the reminder off.
  - Finishing calls `controller.completeOnboarding()`. On iOS only the Goal step shows.
  - Existing users (goal set, `onboarding_done = '0'`) start at the Reader step.

- [ ] **Step 1: Write failing widget tests:**
  - `goal step defaults to 20 and chips select`
  - `typing 0 shows S.goalError and does not continue`
  - `reader step shows bible apps first and Show all apps reveals the rest`
  - `Not now still reaches the reminder step`
  - `Skip completes onboarding with reminder off`
  - `existing user starts at reader step`
  - `iOS shows only goal step`
- [ ] **Step 2: Run them and check they fail.** `flutter test test/start_screen_test.dart` should FAIL.
- [ ] **Step 3: Implement the steps.**
- [ ] **Step 4: Run the tests and check they pass.** `flutter test test/start_screen_test.dart` should PASS.
- [ ] **Step 5: Commit.** `git commit -am "feat(start): four-step onboarding in English"`

---

### Task 9: Today

**Files:**
- Modify: `app/lib/screens/today_screen.dart`
- Create: `app/lib/screens/milestone_screen.dart`
- Test: `app/test/today_screen_test.dart` (rewrite the copy assertions; keep the status cases)

**Interfaces:**
- Consumes: `AppController`, `PaintingView`, `MilestoneCard`, `formatDuration`, `longDate`.
- Produces:
  - `TodayScreen({required AppController controller, required VoidCallback onEditGoal, required VoidCallback onSettings, required VoidCallback onChooseApp})`
  - `MilestoneScreen({required String code, required Album album})`: a full page with the `MilestoneCard` centred and a back button. Plan 2 adds Share.

**Layout:**
- **Header row:** title "Today" (Newsreader 30), then the `S.goalPill` chip (opens the goal editor), then a 40px round gear (`Icons.settings_outlined`, semantics `S.settings`).
- **Cream block** (radius 24, padding 24):
  - `longDate` in `meta`.
  - Measured: Newsreader 88 minutes + ` / {goal} min`, a 6px red track, and the status line (`S.leftToday`, `S.goalReached` or `S.overGoal`).
  - Not measured: the block shows only the date and a single status line, with no figure and no bar:
    - `permissionMissing` → `S.allowAccess` + `S.openSettings` button
    - `pending` → `S.notReady`
    - `unavailable` → `S.cantMeasure`
    - `reportOnly` → `S.reportOnly`
    - `readerMissing` → `S.readerMissing` + `S.chooseApp` button (`onChooseApp`)
- **Notice** (if any unseen milestone): a white tile `S.newMilestone` · `milestoneLabel(code)`. Tapping opens `MilestoneScreen` for the newest unseen code, and `markSeen` covers all unseen codes.
- **Painting tile:** a 56px `PaintingView` of `album.current` + `S.pieceAway(title, revealed+1, formatDuration(minutesToNextPiece*60))`; tapping opens `PaintingScreen` (Task 11). When everything is complete it shows `S.allComplete`.
- **Two stats:** `S.thisMonth` / `S.thisYear` with `formatDuration`, hairline top rule, Newsreader 22 value.

- [ ] **Step 1: Write failing tests:**
  - `measured under goal shows 14 / 20 min and 6 min left today`
  - `at goal shows Goal reached`
  - `over goal shows 10 min over goal`
  - `permission missing never shows minutes` (no `min` figure, `Allow usage access` shown)
  - `reader missing shows choose app`
  - `unseen milestone notice opens card and marks seen`
  - `month and year use formatDuration`
- [ ] **Step 2: Run them and check they fail.** `flutter test test/today_screen_test.dart` should FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the tests and check they pass.** `flutter test test/today_screen_test.dart` should PASS.
- [ ] **Step 5: Commit.** `git commit -am "feat(today): paper-and-ink Today with milestone notice"`

---

### Task 10: Journal

**Files:**
- Modify: `app/lib/domain/journal.dart`, `app/lib/screens/journal_screen.dart`
- Test: `app/test/journal_screen_test.dart` (rewrite), plus domain cases in `app/test/journal_test.dart`

**Interfaces:**
- Produces:
  - `enum JournalPeriod { week, month, year }`
  - `JournalBucket` gains `bool goalReached` (day buckets: measured seconds ≥ that day's `goalMinutes·60`, falling back to the current goal) and `int reachedDays`.
  - `Journal.build(period, anchor, days, {required int currentGoalMinutes, Duration reportingOffset})`
  - Month returns one bucket per day of the month. Week returns the last 7 days ending today. Year returns 12 monthly buckets.
  - The partial-day logic is kept.

**Layout:**
- Title "Journal", then the segmented pills `S.periods`.
- Total: Newsreader 44 `formatDuration`, then a meta caption:
  - Week: `"{monthDay(first)} – {monthDay(today)} · {S.reachedOn(n)}"`
  - Month: `"{S.soFar(monthName)} · {S.reachedOn(n)}"`
  - Year: `"{S.soFar('$year')} · {S.reachedOn(n)}"`
- **Week chart:**
  - 7 black bars (top radius 6); today's bar is red.
  - A dashed goal line at the current goal, labelled `"{goal} min"` in meta.
  - A no-data day is a dotted stub, not a bar. Axis labels use `weekdayInitial` in meta.
  - Below the chart, a list newest first: `S.today` for today, otherwise `shortDate`, then `formatDuration`. A partial day adds `" · {S.partial}"`, and a no-data day shows `S.noData`.
- **Month:** a 7-column calendar starting Monday.
  - Reached day: filled black circle with white number.
  - Measured but not reached: 1.5px black ring.
  - No data: plain muted number.
  - Today's number is red. A future day is plain.
  - `S.legend` beneath.
- **Year:** 12 bars, current month red, axis labels `J F M A M J J A S O N D`.
- Semantics: each bar and day reads `"{full date}: {value}"`.

- [ ] **Step 1: Write failing tests:**
  - `week has 7 buckets ending today`
  - `goalReached uses the day's own goal`
  - `missing day is no data, not 0 min`
  - `week caption counts reached days`
  - `month calendar marks reached, ring and plain`
  - `year has 12 bars and current month is red`
- [ ] **Step 2: Run them and check they fail.** `flutter test test/journal_test.dart test/journal_screen_test.dart` should FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the tests and check they pass.** The same command should PASS.
- [ ] **Step 5: Commit.** `git commit -am "feat(journal): week bars, month calendar, year bars"`

---

### Task 11: Album, painting detail and milestones list

**Files:**
- Modify: `app/lib/screens/album_screen.dart`
- Create: `app/lib/screens/painting_screen.dart`
- Test: `app/test/album_screen_test.dart` (rewrite)

**Interfaces:**
- Consumes: `Album`, `paintingSets`, `PaintingView`, `MilestoneScreen`, `controller.milestones`.
- Produces: `AlbumScreen({required AppController controller})`, `PaintingScreen({required PictureState state, required Album album})`.

**Layout:**
- **Album:**
  - Title "Album", then a meta line `S.albumSummary(completedCount, formatDuration(album.totalSeconds))`.
  - For each set, a muted set title, then rows: 56px `PaintingView`, title, three 6px dots (red = opened), and on the right:
    - the reference if the painting is complete
    - `S.toGo(formatDuration(minutesToNextPiece*60))` for `album.current`
    - otherwise `S.locked`
  - A fully locked painting shows a plain `Ink.locked` tile, not its art.
  - When all are done, show the `S.allComplete` line under the summary.
- **Milestones:** below the sets, a section `S.milestones` lists achieved milestones newest first (`milestoneLabel` + `monthDay(achievedAt)`). Tapping opens `MilestoneScreen`. It is hidden when the list is empty.
- **PaintingScreen:**
  - A full-width square `PaintingView` with no radius, then `S.setPosition(set.title, index+1)` (meta), the title (Newsreader 28), and:
    - if complete: the verse (`TypeStyles.verse`), the reference (meta) and `S.completedOn(monthDay(completedAt))` when it is known
    - otherwise: `S.toNextPiece(...)` for the current painting, or `S.locked`
  - No Share button in this plan.
- **iOS:** when `controller.isAndroid` is false, the Album summary line is replaced by `S.reportOnly`, because iPhone minutes can't open pieces.

- [ ] **Step 1: Write failing tests:**
  - `summary counts completed paintings and total time`
  - `current painting shows minutes to go, later ones Locked`
  - `complete painting shows reference`
  - `detail of complete painting shows verse and date`
  - `detail of incomplete painting hides verse`
  - `milestones section lists achieved codes and opens card`
- [ ] **Step 2: Run them and check they fail.** `flutter test test/album_screen_test.dart` should FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the tests and check they pass.** `flutter test test/album_screen_test.dart` should PASS.
- [ ] **Step 5: Commit.** `git commit -am "feat(album): sets, painting detail, milestones list"`

---

### Task 12: Settings and goal editing

**Files:**
- Create: `app/lib/screens/settings_screen.dart`
- Modify: `app/lib/main.dart` (routes: the goal pill opens a page with `GoalPicker(actionLabel: S.save)`; gear → Settings; `onChooseApp` → a page with `ReaderPicker`)
- Test: `app/test/settings_screen_test.dart`

**Interfaces:**
- Consumes: `AppController`, `GoalPicker`, `ReaderPicker`, `ReminderChannel`.
- Produces: `SettingsScreen({required AppController controller})`.

**Layout per `account-settings.html` (Community rows come in plan 2):**
- Title "Settings". Groups use a meta header and a white tile with `#f1f1f1` row rules and 48px rows.
- `S.reading`: `S.dailyGoal` (value `"{n} min"`, opens the goal page), `S.readingApp` (value: label, opens `ReaderPicker`), `S.usageAccess` (value `S.on`/`S.off` from `today.status != permissionMissing`; tapping opens system settings and shows a `S.cantOpenSettings` snackbar on failure).
- `S.reminder`: `S.dailyReminder` switch and `S.time` (value via `TimeOfDay.format`, opens `showTimePicker`, then `setReminder(minutes:)`). Turning the switch on calls `setReminder(enabled: true)`. If permission is denied, the switch stays off.
- `S.about`: `S.version`, read from `const String.fromEnvironment('APP_VERSION', defaultValue: '1.0.0')`, so no new dependency is needed. Plan 3 adds the Privacy policy and Community guidelines rows.
- On iOS, only `S.dailyGoal` and `S.version` show.

- [ ] **Step 1: Write failing tests:**
  - `shows goal, reading app and access state`
  - `changing reading app calls setReader and returns`
  - `denied permission leaves reminder off` (the fake `ReminderChannel.requestPermission` returns false)
  - `time change reschedules with new minutes`
  - `iOS hides reading rows`
- [ ] **Step 2: Run them and check they fail.** `flutter test test/settings_screen_test.dart` should FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run the tests and check they pass.** `flutter test test/settings_screen_test.dart` should PASS.
- [ ] **Step 5: Commit.** `git commit -am "feat(settings): reading, reminder and about settings"`

---

### Task 13: English sweep, DESIGN.md "App" section, device verification

**Files:**
- Modify: `app/lib/screens/community_screen.dart` (`S.noPosts`, centred muted, keep the tab), `DESIGN.md`, `docs/testing/mvp.md` (new section), every remaining test with Vietnamese copy
- Create: `docs/testing/screenshots/v1-*.png`

- [ ] **Step 1: Check that no Vietnamese copy remains.**

```bash
grep -rnP '[ăâđêôơưĂÂĐÊÔƠƯàáảãạằắẳẵặầấẩẫậèéẻẽẹềếểễệìíỉĩịòóỏõọồốổỗộờớởỡợùúủũụừứửữựỳýỷỹỵ]' app/lib app/test app/integration_test app/android/app/src/main
```

  Expected: no output. Code comments may stay in English only.
- [ ] **Step 2: Add the "App" section to `DESIGN.md`.** Insert `## App (Bible Reminder)` before `## Known Gaps`. It records the approved differences in one line each:
  - canvas `#f7f7f5` and white tiles
  - Newsreader for titles, figures and verses; Inter Tight replaces figmaSans; JetBrains Mono 11 in sentence case
  - ribbon `#9E2B25` as the only accent (progress and today only)
  - muted text `#555`
  - the cream block `#f4ecd6` for Today
  - locked pieces `#E9E4DA`
  - unused marketing parts (marquee, pricing, footer, magenta)
- [ ] **Step 3: Run the full checks.**
  - `cd app && flutter analyze` should report no issues.
  - `timeout 300 flutter test` should PASS with no skipped tests left from Task 6.
  - `cd android && ./gradlew testDebugUnitTest` should PASS.
- [ ] **Step 4: Verify on the emulator** (`emulator-5554`, API 36) with `flutter build apk --debug`, plus `adb install -r` of the app and `tools/test_reader` (the test reader app).
  - Fresh install (`pm clear`): run the 4 Start steps, picking the test reader. Grant access via `adb shell appops set vn.biblereminder.bible_reminder GET_USAGE_STATS allow`. Turn on the reminder at a time 2 minutes ahead.
  - Read in the test reader for 2 minutes, then return. Today shows minutes, the Journal week shows a red bar for today, and Album shows `The Seed` progress.
  - Revoke access with `appops … ignore`. Today shows `Allow usage access`, never `0 min`.
  - Uninstall the test reader. Today shows `Your reading app isn't installed`.
  - With the goal not reached, the reminder notification arrives within its 10-minute window. With the goal reached (goal 1 min after reading), no notification arrives.
  - Upgrade path: install the current `main` build first, create a goal and data, then install this build. Start opens at the Reader step, and the existing minutes and `seed-1` piece remain.
  - Save screenshots `v1-start-goal.png`, `v1-start-reader.png`, `v1-today.png`, `v1-journal-week.png`, `v1-journal-month.png`, `v1-album.png`, `v1-painting.png`, `v1-settings.png`, `v1-milestone.png` to `docs/testing/screenshots/`. Record each case, its command and its result in `docs/testing/mvp.md` under `## v1 plan 1`.
- [ ] **Step 5: Compare against the mockups by eye.**
  - Check every screenshot against `design-md-align.html` and `start-journal.html`: one block per screen, red only on progress and today, no shadows, the 4px grid, no leftover filler text.
  - Run the template check from unslop: swap the product name. Would the screen still fit another app? If yes, revisit the copy.
- [ ] **Step 6: Commit.** `git add -A app DESIGN.md docs/testing && git commit -m "chore(v1): English sweep, DESIGN.md app section, emulator verification"`
