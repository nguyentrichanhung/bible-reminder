# Bible Reminder

A Flutter app for Android and iOS that helps you keep a daily Bible-reading
habit. It measures the time you spend in the Bible app you choose, reminds you
once a day, and rewards your progress with paintings and milestones. An optional
Community feed lets readers cheer each other's milestones.

- **Today:** see the minutes read against your daily goal.
- **Journal:** a week, month or year chart of your reading time.
- **Album:** paintings and milestone cards you unlock as you read.
- **Reminder:** one daily notification, 07:00 by default. On Android it's skipped
  when today's goal is already met.
- **Community** (optional, needs sign-in): a public feed of milestone cards with
  three reactions. There's no free text. You can hide a post or a person.

The app works fully offline. It makes no network request until you open
Community, tap Share, or open Settings while signed in.

## Tech stack

| Part | Technology |
|------|------------|
| App | Flutter 3.50.1 (Dart 3.14), Android minSdk 24 |
| Reading time | Android `UsageStatsManager` (Kotlin); iOS Screen Time (unverified) |
| Backend | Supabase (Postgres, Auth, RPCs with row-level security) |
| Sign-in | Google; Apple on iOS (unverified) |
| CI | GitHub Actions (Supabase keep-alive) |

## Repository layout

```text
.
├── app/                    Flutter app
│   ├── lib/
│   │   ├── app/            app state and controller
│   │   ├── data/           local storage, usage-time sources, reminder channel
│   │   ├── domain/         goals, album and milestone rules
│   │   ├── community/      Supabase client, auth, Community controller (all network code)
│   │   ├── screens/        one file per screen
│   │   └── ui/             theme, strings, shared widgets
│   ├── android/            Android host, usage-time and reminder code (Kotlin)
│   ├── ios/                iOS host
│   ├── config/             build-time config; only community.example.json is in Git
│   ├── test/               unit and widget tests
│   └── integration_test/   on-device tests
├── supabase/
│   ├── migrations/         database schema, applied in filename order
│   ├── tests/              SQL tests (run in Docker)
│   └── README.md           backend runbook
├── tools/
│   ├── test_reader/        small Android app that stands in for a Bible app in device tests
│   └── test_android_backup_policy.py   checks the Android backup rules
├── docs/
│   ├── superpowers/        design specs and implementation plans
│   ├── testing/            manual test records and screenshots
│   └── ios-screen-time.md  iOS Screen Time notes
├── .github/workflows/      supabase-keepalive.yml
└── DESIGN.md               visual design system
```

## Prerequisites

- Flutter 3.50.1 stable, with the Android SDK and an emulator or device.
- `ninja` on `PATH`. The `jni` package needs it to build.
- Docker, for the SQL tests.
- For iOS: a Mac with Xcode. App Store distribution also needs Apple's Family
  Controls entitlement (see `app/README.md`).
- For Community: a Supabase project and Google OAuth clients (see
  [Backend](#backend-supabase)).

## Getting started

```sh
git clone git@github.com:nguyentrichanhung/bible-reminder.git
cd bible-reminder/app
flutter pub get
flutter run                 # Community shows "unavailable" without config
```

To run with Community turned on, create a config file and pass it at build time:

```sh
cp config/community.example.json config/community.test.json   # then fill it in
flutter run --dart-define-from-file=config/community.test.json
```

The config keys are `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `GOOGLE_WEB_CLIENT_ID`
and `GOOGLE_IOS_CLIENT_ID`. Real config files are git-ignored. Don't commit
keys or URLs.

## Testing

```sh
cd app
flutter analyze
flutter test                                 # unit and widget tests
flutter test integration_test -d <device>    # on-device; install tools/test_reader first
cd ..
bash supabase/tests/run.sh                   # SQL tests in a throwaway Postgres container
python3 tools/test_android_backup_policy.py  # Android backup rules
```

Manual test records are in `docs/testing/mvp.md`.

## Build and deploy

### Android

```sh
cd app
# Debug APK for testing
flutter build apk --debug --dart-define-from-file=config/community.test.json

# Release bundle for Google Play
flutter build appbundle --release --dart-define-from-file=config/community.prod.json
```

The release bundle is written to `app/build/app/outputs/bundle/release/`.
Play upload signing, the privacy policy links and the store listing aren't set
up yet; the Android release plan covers them. The app targets a public Google
Play release for ages 13+, starting with a closed test.

Application ID: `vn.biblereminder.bible_reminder`.

### iOS

Bundle ID: `vn.biblereminder.bibleReminder`. The iOS code builds on a Mac
(`flutter build ios`) but hasn't been verified on a device. Before release, set
the URL scheme placeholder `REPLACE_ME` in `app/ios/Runner/Info.plist` to the Google iOS
client's reversed ID.

### Backend (Supabase)

There are two Supabase projects: `bible-reminder-test` and `bible-reminder-prod`.
For each one:

1. Apply `supabase/migrations/*.sql` in order, with `supabase db push` or the
   SQL editor.
2. Configure Google sign-in in Supabase and Google Cloud.
3. Fill in `app/config/community.<env>.json`.
4. Make the first admin.

The full step-by-step runbook is in [`supabase/README.md`](supabase/README.md).

Free-tier projects pause after a week without use. The GitHub Actions workflow
`supabase-keepalive.yml` pings production once a day. Set the repository secrets
`SUPABASE_PROD_URL` and `SUPABASE_PROD_ANON_KEY` to enable it.

## Documentation

- [`DESIGN.md`](DESIGN.md): colours, type, spacing and components.
- [`docs/superpowers/specs/`](docs/superpowers/specs): product and design specs.
- [`docs/superpowers/plans/`](docs/superpowers/plans): implementation plans.
- [`supabase/README.md`](supabase/README.md): backend runbook.
- [`app/README.md`](app/README.md): app-level notes, including the iOS entitlement.

## Status

- Version 1.0: the UI, rewards, reminder and Community are done.
- Live Supabase and Google sign-in haven't been checked yet (issue #3).
- Known edge cases are listed in issue #4.
- Android release preparation is next.

Bible text: World English Bible (public domain). Fonts: Newsreader, Inter Tight
and JetBrains Mono (SIL Open Font License).
