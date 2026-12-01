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
