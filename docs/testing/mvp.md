# MVP development gate — 1 December 2026

Host: Linux, Flutter 3.50.1 stable; Android emulator `sdk_gphone64_x86_64`, Android 16 / API 36, `emulator-5554`. Commands use `PATH=/home/goback-server/sdk/flutter/bin:/home/goback-server/sdk/android/platform-tools:$PATH`. This is not a store-release approval.

| Area | Result | Command and evidence |
|---|---|---|
| Static analysis | passed | `cd app && flutter analyze` — no issues, 6.0s. |
| Unit/widget | passed | `cd app && timeout 290s flutter test` — 52 tests passed and process exited. Includes status, dates, album and privacy tests. |
| Kotlin unit | passed | `cd app/android && ./gradlew testDebugUnitTest` — BUILD SUCCESSFUL, 1m 11s. |
| Android emulator E2E | passed (development build) | Full walkthrough below, including a real 20-minute measured day and an observed album unlock (Hạt giống, 1/3 mảnh) crossing the 15-minute threshold. |
| Release build and artifact inspection | passed | `cd app && flutter build apk --release` — `build/app/outputs/flutter-apk/app-release.apk` (48.2 MB), sequential retry succeeded. An initial release build concurrent with a debug build failed due to a generated plugin registration compilation error; see below. |
| iOS | not run | No command: no macOS/Xcode or iOS Simulator on this host; Android and fake results do not establish iOS behavior. |
| Physical device and store | blocked | No command: deferred release gate. Real reader, permission changes, lock/reboot, midnight/time-zone changes, accessibility, artwork/font rights, backup, store privacy and signed internal builds remain unverified. |

## Release gates

The app cannot ship until users can confirm which reading app is measured, and measurement must stay off until that confirmation and Usage Access have both been granted.

The album artwork and thresholds are development placeholders, not release assets or final values. Lock-screen behaviour and revocation through Settings remain unverified; the emulator walkthrough used `appops` for revocation.

On first use after the reporting update, the app captures a fixed UTC offset. It does not follow travel or daylight saving time. Historical rows are never rebucketed, but a fresh measurement for the same date can replace its snapshot.

## Android emulator observations

Built with `cd app && flutter build apk --debug --dart-define=READER_PACKAGE=vn.biblereminder.testreader`; installed that APK and `tools/test_reader/app/build/outputs/apk/debug/app-debug.apk` with `adb install -r`. Used `adb shell pm clear vn.biblereminder.bible_reminder` followed by `adb shell am start -n vn.biblereminder.bible_reminder/.MainActivity`. First launch showed [goal setup](screenshots/goal-setup.png); accepted 10 minutes. Increased the value in edit and canceled, then force-stopped and relaunched: goal remained 10. All four tabs opened.

Before granting permission the app showed [permission needed, not zero](screenshots/today-permission-missing.png). Granted with `adb shell appops set vn.biblereminder.bible_reminder GET_USAGE_STATS allow`; launched the test reader via `adb shell monkey -p vn.biblereminder.testreader 1`. A first check after ~80 s produced 3 minutes, below the 15-minute first threshold, so the album correctly stayed at 0/3. That earlier observation is [journal](screenshots/journal.png), showing 1 December with 3 minutes; it is not a simultaneous state with the later check below. The check was then repeated with the test reader held in the foreground for ~16.6 minutes (`/tmp/bible-unlock-check.py`), after which [Today](screenshots/today-measured-20min.png) showed 20 minutes against a 10-minute goal with the bar at 100% and `Vượt 10 phút`, and [album](screenshots/album-unlocked.png) showed **Hạt giống — Đã mở 1/3 mảnh**, next threshold 30 minutes, 0/3 pictures complete. That is an observed unlock driven by measured minutes, not a fixture. The 20-minute total includes the earlier short interval and any prior test-reader usage that day, not solely the hold period. [Community](screenshots/community.png) showed its empty state. After `adb shell appops set vn.biblereminder.bible_reminder GET_USAGE_STATS ignore`, force-stop and relaunch again showed permission needed rather than a numeric zero.

## Release artifact inspection

After the sequential release build, extracted the APK and checked both filenames and bytes:

```sh
APK=app/build/app/outputs/flutter-apk/app-release.apk
d=$(mktemp -d); unzip -q "$APK" -d "$d"
unzip -Z1 "$APK" | grep -iE 'testreader|fixture|test_reader' || echo '(none)'
grep -a -i -l -r -E 'vn\.biblereminder\.testreader|test_reader|fixture' "$d"
grep -RniE 'fixture|testreader|test_reader|READER_PACKAGE' app/lib app/android/app/src/main
```

Output: APK filename search `(none)`; extracted-byte search no matches; source search only `app/lib/main.dart:28: readerPackage: const String.fromEnvironment('READER_PACKAGE'),`. This is a marker-based check, not proof against arbitrarily renamed fixture code. The release command supplied no define; `String.fromEnvironment` defaults to empty and `app/lib/data/android_usage_source.dart` returns unavailable for an empty package. Additionally, `adb install -r app/build/app/outputs/flutter-apk/app-release.apk`, force-stop and start on the permission-granted emulator showed [“Môi trường này không thể đo.”](screenshots/release-unavailable.png), not a measured zero.

The first `flutter build apk --release`, run concurrently with the debug Flutter build, failed in `:app:compileReleaseJavaWithJavac`: generated `GeneratedPluginRegistrant.java` referred to missing `dev.flutter.plugins.integration_test.IntegrationTestPlugin`. A subsequent non-concurrent release build succeeded. The evidence is consistent with a shared generated-file race during concurrent builds, but the cause was not independently proven; avoid concurrent Flutter builds in the same checkout.

## Post-fix re-verification (same day, after the whole-branch fixes)

`flutter analyze` — no issues; `timeout 300 flutter test` — 57 tests passed and the process exited (the earlier hang is gone); `cd app/android && ./gradlew testDebugUnitTest` — BUILD SUCCESSFUL, 12 Kotlin cases, 0 failures.

Emulator, debug build with `--dart-define=READER_PACKAGE=vn.biblereminder.testreader`, fresh app data, Usage Access granted: first run showed goal setup. The test reader was foregrounded ~200 s; reopening Bible Reminder then showed [Today](screenshots/today-measured.png) `3 phút`, `Còn 7 phút`, with the bar at roughly 30 %, and [album](screenshots/album.png) `Đã hoàn tất 0/3 tranh`, `Hạt giống — Đã mở 0/3 mảnh`, next threshold 15 minutes. So the measured value tracks observed foreground time and does **not** unlock anything below the threshold after the corroboration change.

Note: the app's local data was cleared between the earlier 20-minute observation and this one by reinstalling the app, so the album legitimately reset to 0/3. The 20-minute unlock earlier in this record still stands as the observed unlock evidence.

Still unverified after the fixes: lock-screen behaviour, revocation through the Settings UI (the walkthrough uses `appops`), time-zone change on a device, backup exclusion on a real device, and everything iOS. Album artwork and the 15/30/45 — 60/75/90 — 120/150/180 thresholds remain development placeholders.

## v1 plan 1

Same emulator (`emulator-5554`, Android 16 / API 36). This build: `cd app && flutter build apk --debug`, installed with `adb install -r`. Test reader: `cd tools/test_reader && ./gradlew -q assembleDebug`, installed with `adb install -r tools/test_reader/app/build/outputs/apk/debug/app-debug.apk`. Usage access is granted and revoked with `appops`; `POST_NOTIFICATIONS` was granted with `adb shell pm grant vn.biblereminder.bible_reminder android.permission.POST_NOTIFICATIONS` before onboarding, so the system dialog did not appear and only delivery was observed.

| Case | Command | Result |
|---|---|---|
| No Vietnamese copy left | `grep -rnP '[ăâđêôơưĂÂĐÊÔƠƯàáảãạằắẳẵặầấẩẫậèéẻẽẹềếểễệìíỉĩịòóỏõọồốổỗộờớởỡợùúủũụừứửữựỳýỷỹỵ]' app/lib app/test app/integration_test app/android/app/src/main` | PASS — no text matches. The only two hits are `mipmap-hdpi/ic_launcher.png` and `mipmap-xxxhdpi/ic_launcher.png`; reading the bytes shows every match falls inside the PNG colour palette, so neither icon carries Vietnamese text. |
| Fresh install, Start steps | `adb shell pm clear vn.biblereminder.bible_reminder`, `adb shell am start -n vn.biblereminder.bible_reminder/.MainActivity` | PASS — [goal](screenshots/v1-start-goal.png) then [reading app](screenshots/v1-start-reader.png), usage access, reminder. Picking Test reader and Continue moved to the access step with the reader's label in the title; Open Settings, then Back, advanced to the reminder step on resume. |
| Measured minutes reach Today, Journal week and Album | test reader held in the foreground, then reopen the app | PASS — [Today](screenshots/v1-today.png) `38 / 20 min`, `18 min over goal`, the New milestone card and The Seed tile; [Journal week](screenshots/v1-journal-week.png) red bar on today, `Nov 25 – Dec 1 · goal reached on 1 day`; [Album](screenshots/v1-album.png) `0 of 12 paintings · 38 min read`, The Seed `2 of 3` with 22 min to go. The 38 minutes came from a 17.5-minute hold in the test reader on the same day while building the upgrade fixture; the brief's 2-minute hold was not repeated after this install. |
| Journal month | tap Month | PASS — [month](screenshots/v1-journal-month.png) fills December 1 red and shows the legend. |
| Painting detail | tap the The Seed row in Album | PASS — [painting](screenshots/v1-painting.png): two revealed pieces, the third locked in `#E9E4DA`, `22 min to the next piece`. |
| Milestone | tap the New milestone card on Today | PASS — [milestone](screenshots/v1-milestone.png) shows `1 day` and `of reaching the daily goal`. |
| Settings | gear button on Today | PASS — [settings](screenshots/v1-settings.png) shows Reading (goal, app, access On), Reminder (On, 10:40 PM) and About (1.0.0). |
| Reminder when the goal is not met | goal 60 min with 38 min measured, reminder 11:05 PM, then poll `adb shell dumpsys notification --noredact` every 30 s | PASS — `dumpsys alarm` scheduled `origWhen=2026-12-01 23:05:00.000 window=+10m0s0ms`; the notification appeared at 23:07:36 with `android.title=Time to read` and `android.text=22 min to reach today's goal` ([shade](screenshots/v1-reminder-notification.png)). |
| Reminder when the goal is reached | goal 20 min with 38 min measured, reminder 10:40 PM | PASS — the 22:40 alarm fired and was rescheduled to 2026-12-02 22:40, and `dumpsys notification --noredact` never listed the app. Checked at 22:51. |
| Usage access revoked | `adb shell appops set vn.biblereminder.bible_reminder GET_USAGE_STATS ignore`, force-stop, relaunch | PASS — [Today](screenshots/v1-today-permission.png) replaces the day figure with `Allow usage access` and an Open Settings button; no measured zero is shown. |
| Reading app uninstalled | `adb uninstall vn.biblereminder.testreader`, force-stop, relaunch | PASS — [Today](screenshots/v1-today-reader-missing.png) shows `Your reading app isn't installed` and a Choose app button. |
| Upgrade from main | build main (`git worktree add --detach /tmp/br-main main`, `flutter build apk --debug --dart-define=READER_PACKAGE=vn.biblereminder.testreader`), install it, set a 10-minute goal and 38 measured minutes, then `adb install -r` this build | PASS — Start opened at the Reader step ([screenshot](screenshots/v1-upgrade-start-reader.png)); after finishing, [Today](screenshots/v1-upgrade-today.png) kept 38 minutes and the Seed kept its two revealed pieces, shown as `Piece 3 of 3 · 22 min away`. |

Notes:
- Today's month and year totals read `No data` when no stored measurement falls in the period, and `0 min` only for a measured total under a minute. Under R26 a stored measurement still counts even when today cannot be measured; R27 keeps it in the Journal while the Today card shows the live state instead of a figure. The Journal screenshots were refreshed after the goal-label fix (a6c7610), so `v1-journal-week.png` and `v1-journal-month.png` show the current layout.
- The reminder cases use a 10-minute window because the alarm is inexact on purpose. `UNVERIFIED` on this pass: lock-screen delivery, the Settings usage-access toggle, and time-zone changes.

- Reminder delivery after the final fixes (2026-12-02 01:27 KST, goal 20, nothing read today): notification posted (channel daily_reminder), lastFiredDate=2026-12-02 recorded, next alarm 2026-12-03 01:27. PASS.

## v1 plan 2

Community against the `bible-reminder-test` project. Build: `cd app && flutter build apk --debug --dart-define-from-file=config/community.test.json`, installed on `emulator-5554` (API 36). Screenshots are `screenshots/v2-*.png`. The live project isn't set up yet (owner decision 2026-12-02): every live row is UNVERIFIED until issue #3 runs it.

| Case | Command | Result |
|---|---|---|
| Feed loads while signed out | live build above | UNVERIFIED: needs the live project (issue #3) |
| Sign in with Google, then Join | live build above | UNVERIFIED: needs the live project (issue #3) |
| First profile: display name and picture | live build above | UNVERIFIED: needs the live project (issue #3) |
| Name rules: 2–24 characters, banned words, the 30-day cooldown, the admin lock | live build above | UNVERIFIED: needs the live project (issue #3) |
| Share from a milestone on Today | live build above | UNVERIFIED: needs the live project (issue #3) |
| Share from the Album | live build above | UNVERIFIED: needs the live project (issue #3) |
| Feed paging past the first 20 posts | live build above | UNVERIFIED: needs the live project (issue #3) |
| Reactions: add, change, remove | live build above | UNVERIFIED: needs the live project (issue #3) |
| Hide a post | live build above | UNVERIFIED: needs the live project (issue #3) |
| Hide a person, then unhide in Settings › Hidden people | live build above | UNVERIFIED: needs the live project (issue #3) |
| Admin: All posts, Hide/Unhide, Delete, Reset name, Lock name | live build above | UNVERIFIED: needs the live project (issue #3) |
| Sign out | live build above | UNVERIFIED: needs the live project (issue #3) |
| Delete account, and the dashboard shows no auth user, profile, posts, reactions or hides | live build above | UNVERIFIED: needs the live project (issue #3) |
| Offline first: no Community request until the Community tab opens | live build above | UNVERIFIED: needs the live project (issue #3) |
| Keep-alive workflow run | live build above | UNVERIFIED: needs the live project (issue #3) |

### Emulator pass without Supabase config (2026-12-02 22:45 KST)

Build: `cd app && flutter build apk --debug` (no dart-defines, from `ed06b64`), installed over the Plan 1 app on `emulator-5554` (API 36). This checks the no-config fallback and that Plan 1 is unchanged. It does not cover any live row above.

| Case | Command | Result |
|---|---|---|
| Upgrade keeps Plan 1 data (goal 20, Test reader, 38 min, reminder 1:27 AM) | install -r, open Today, Settings | PASS |
| Community tab shows only `Community is unavailable right now`, with no join tile or feed (`v2-community-unconfigured.png`) | tap Community | PASS |
| Settings has no Community or Admin section (`v2-settings-unconfigured.png`) | open Settings | PASS |
| Journal Week and Album render as in Plan 1 | tap Journal, Album | PASS |
| Share entry points | Album shows 0 of 12 paintings, so there is no milestone to share; the hidden-when-unconfigured rule is covered by widget tests | UNVERIFIED on device |
| Cold start | `am start -W`: TotalTime 11.5–12.7 s on a debug build with host load ~31; the unconfigured path skips Supabase init. Plan 3 measures a release build | UNVERIFIED |

Today read `Today's time isn't ready yet` because the test reader had not been opened today. That is the known Plan 1 follow-up from `main` (`16d0fbf`), not a Plan 2 change.
