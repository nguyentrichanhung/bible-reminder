# Bible Reminder 1.0 — Plan 2: Community and Supabase Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn the empty Community tab into a public feed of system-made milestone cards. The plan covers:
- Sign-in with Google (and with Apple on iOS, unverified).
- A display name plus a preset picture.
- Amen / Well done / Keep going reactions.
- Hiding a post or a person.
- An admin "All posts" screen.

Throughout, minutes, goal and the reading app never leave the phone.

**Architecture:**
- **Server.** All server logic is Postgres functions (RPCs) in Supabase migrations.
  - Tables have RLS on and no client grants, so every read and write goes through a `security definer` function that checks `auth.uid()`.
  - Account deletion is a definer function that deletes the `auth.users` row, and FKs cascade the rest.
  - So no Edge Function and no service key exist at all (Ruling P2-R1, below).
- **App.** Everything network-related lives in `app/lib/community/`, behind `CommunityApi` and `CommunityAuth` interfaces.
  - A `CommunityController` (ChangeNotifier) owns the state.
  - Screens get the controller and are tested with fakes.

**Tech Stack:**
- Flutter 3.50.1 / Dart.
- `supabase_flutter ^2.18.3`, `google_sign_in ^7.2.0`, `sign_in_with_apple ^8.2.0` (iOS only, unverified).
- Postgres 15 (Supabase).
- SQL tests run with `psql` against a throwaway `postgres:15-alpine` Docker container.
- The keep-alive job is a GitHub Actions cron.

**Spec:** `docs/superpowers/specs/2026-12-01-bible-reminder-v1-design.md`. The sections that matter are "Community", "Settings", "All posts (chỉ admin)", "Cột mốc tạo thẻ chia sẻ" and "Máy chủ (Supabase)". The spec is in Vietnamese and all app copy is English.

**Base:** branch from `feat/v1-ui-rewards` (PR #2, HEAD `49ee96a`), or from `main` once PR #2 is merged. Plan 1's code (`AppController`, `MilestoneCard`, `MilestoneScreen`, `AlbumScreen`, `SettingsScreen`, `S`, `Palette`, `TypeStyles`) is assumed present.

## Global Constraints

**Privacy and content**
- Never send minutes, goal, reading-app package or label, or any usage data to the server. The only user-made content is the display name. Posts carry only a milestone code.
- No free text anywhere except the display name.
- No Report button and no report queue. Viewers can only "Hide this post" or "Hide posts from {name}". Every hide counts toward the admin's "Hidden by N people".

**Server rules**
- Display name: 2–24 characters after trimming, counted in Unicode code points (`char_length` on the server, `runes.length` in Dart). It is checked against a banned-terms list. After the first set, it can be changed once every 30 days. A locked name can never be changed. All of this is enforced on the server.
- Post codes: only `painting:<id>` for the 12 ids `seed sea valley lamp morning city tree well vine eagle sparrow hills`; `set:<id>` for `peace light rivers wings`; `goal-days:<n>` for n ∈ {1, 7, 30, 100, 365}; and `hours:<n>` for n ∈ {10, 50, 100}. A user can post each code once.
- One reaction per person per post, of kind `amen` | `well_done` | `keep_going`. It can be changed or removed.
- `is_admin` is set only by the owner, directly in the database. No function writes it.
- Reset name sets the name to `Reader` plus 4 random digits (`Reader 4821`). Lock name does the same and sets `name_locked = true` permanently.

**Sign-in and configuration**
- Reading the feed needs no account. Reacting, sharing and profile actions need sign-in and a profile.
- Android: Google only. iOS: Apple and Google. iOS code is written but marked `// iOS: unverified` on every iOS-only branch.
- The Supabase URL, anon key and Google client IDs come from `--dart-define-from-file=config/community.<env>.json`. Those files are gitignored, except `config/community.example.json`.
- A build without config, or a server that doesn't answer, shows `Community is unavailable right now` in the Community tab, and every other tab works normally.

**Free tier**
- Supabase free tier, with two projects (prod and test). A daily keep-alive calls `ping()` on prod.

**Design**
- Copy comes only from `S` (`app/lib/ui/strings.dart`).
- Tokens come only from `Palette` and `TypeStyles`: spacing 4/8/12/16/24/32/48, radius 8 for tiles, 24 for sheets, pill for buttons; black-pill selection; no shadows; ribbon red only for progress and today.

**Test rules** (from Plan 1)
- Run `timeout 300 flutter test --timeout 30s`.
- Wrap real I/O inside `testWidgets` in `tester.runAsync`.
- Never call `pumpAndSettle` against an endless animation.
- Kill stray `flutter_tester` processes by PID only.
- Never run two Flutter or Gradle builds at once.
- Toolchain: `export PATH=/home/goback-server/sdk/flutter/bin:/home/goback-server/sdk/android/platform-tools:$PATH`.

## Review Focus

1. **Supabase paused or unreachable in the middle of a session.**
   - The feed shows `S.communityUnavailable` and the other tabs keep working.
   - A failed reaction or hide rolls back and shows `S.cantReach`.
   - Tests: Task 6 (controller) and Task 8 (screen).
2. **The session is revoked, or the account was deleted on another device.**
   - Any `CommunityFailure.signedOut` drops the controller to `signedOut` without a crash or a stuck spinner.
   - Test: Task 6.
3. **A post whose code this app version doesn't know** (a future milestone).
   - The row is skipped and the rest of the feed renders.
   - Tests: Task 4 (parsing) and Task 8.
4. **Double taps on a reaction, Share, Join Community, Delete account or an admin action.**
   - Each sends one request; further taps are ignored while it is in flight.
   - Tests: Task 6 and Task 11.
5. **Awkward names:** whitespace only, surrounding spaces, emoji, exactly 24 code points, 25 code points.
   - The client counter and the server agree.
   - Tests: Task 1 (SQL) and Task 7 (widget).

## Rulings made while planning (the owner should confirm)

- **P2-R1:** Use Postgres RPCs instead of Edge Functions.
  - The spec names Edge Functions for "create post" and "delete account".
  - `security definer` SQL functions enforce the same server-side checks (fixed code list, once per user, delete the auth user plus cascade). They need no service key and no Deno deploy, and they are testable with `psql`.
  - Cost if wrong: if Supabase blocks deleting `auth.users` from SQL, `delete_account` must move to an Edge Function. Task 13 checks this on the test project.
- **P2-R2:** Account deletion is immediate. The spec says "within 30 days"; immediate satisfies it.
- **P2-R3:** What counts toward "Hidden by N":
  - It is the number of distinct people who hid that post, or who hid its author.
- **P2-R4:** How name changes interact:
  - Changing only the picture is never limited.
  - Saving the same trimmed name doesn't count as a name change.
  - An admin Reset (without lock) clears `name_changed_at`, so the person may pick a new name at once.
- **P2-R5:** Privacy and legal links:
  - Privacy policy and Community guidelines links, plus the account-deletion web page, belong to Plan 3, which produces the pages.
  - Plan 2 adds no About links.
- **P2-R6:** Behaviour after sign-in:
  - After sign-in and profile creation, the user returns to where they were and taps again.
  - The app doesn't replay the reaction or Share that started the sign-in.

---

## File structure

```
supabase/
  migrations/20261202000000_community_profiles.sql   Task 1: profiles, banned_terms, my_profile, set_profile, ping
  migrations/20261202000100_community_posts.sql      Task 2: posts, reactions, hides, feed and member RPCs, delete_account
  migrations/20261202000200_community_admin.sql      Task 3: admin RPCs
  tests/auth_stub.sql      Supabase roles + auth.users + auth.uid() for the throwaway DB
  tests/helpers.sql        tests.as_user(uuid), tests.as_anon(), tests.expect_error(sql, code)
  tests/profiles_test.sql, posts_test.sql, admin_test.sql
  tests/run.sh             starts postgres:15-alpine, applies stub + migrations + tests, always removes the container
  README.md                Task 12: deploy runbook (projects, OAuth, first admin, config files)
app/lib/community/
  community_api.dart       Task 4: models, CommunityFailure, CommunityApi interface
  supabase_community_api.dart  Task 4: RPC implementation (rpc function injected)
  community_config.dart    Task 5: dart-define config
  community_auth.dart      Task 5: CommunityAuth interface + Supabase/Google/Apple implementation
  community_controller.dart  Task 6
app/lib/ui/widgets/avatar.dart, app/assets/avatars/*.svg   Task 7
app/lib/screens/profile_screen.dart                       Task 7
app/lib/screens/community_gate.dart                       Task 7: ensureMember(context, controller)
app/lib/screens/community_screen.dart                     Task 8 (rewrite)
app/lib/screens/hidden_people_screen.dart                 Task 10
app/lib/screens/admin_posts_screen.dart                   Task 11
.github/workflows/supabase-keepalive.yml                  Task 12
```

---

### Task 1: Server — profiles, names and the SQL test harness

**Files:**
- Create:
  - `supabase/migrations/20261202000000_community_profiles.sql`
  - `supabase/tests/auth_stub.sql`, `supabase/tests/helpers.sql`, `supabase/tests/run.sh`, `supabase/tests/profiles_test.sql`

**Interfaces:**
- Produces:
  - Table `profiles(id uuid pk references auth.users on delete cascade, name text not null, avatar smallint not null check (avatar between 0 and 7), is_admin bool not null default false, name_changed_at timestamptz, name_locked bool not null default false, created_at timestamptz not null default now())`.
  - Table `banned_terms(term text primary key)`.
  - `public.ping() returns int`, granted to `anon` and `authenticated`.
  - `public.my_profile() returns table(id uuid, name text, avatar int, is_admin bool, name_locked bool, name_changed_at timestamptz)`: zero or one row.
  - `public.set_profile(p_name text, p_avatar int) returns table(...)`, the same shape as `my_profile`.
- Errors: `raise exception using errcode = 'P0001', message = <code>`, where the code is one of:
  - `not_signed_in`
  - `name_length`
  - `name_not_allowed`
  - `name_too_soon:<ISO-8601 instant when allowed>`
  - `name_locked`
  - `bad_avatar`
- Test helpers, used by Tasks 2 and 3:
  - `tests.as_user(uuid)` sets `role authenticated` and `request.jwt.claims` to `{"sub": <uuid>}`.
  - `tests.as_anon()` sets `role anon` and empty claims.
  - `tests.as_owner()` resets the role.
  - `tests.expect_error(sql text, code text)` raises unless `sql` fails with a message starting with `code`.

- [ ] **Step 1: Write the harness.**
  - `auth_stub.sql` creates:
    - roles `anon`, `authenticated` and `service_role` (nologin);
    - schema `auth`, with `auth.users(id uuid primary key, email text)`;
    - `auth.uid()` returning `nullif(current_setting('request.jwt.claims', true)::json->>'sub', '')::uuid`.
  - It also runs the default grants Supabase applies to new public tables (`alter default privileges in schema public grant all on tables to anon, authenticated`). The migration must defeat those grants.
  - `run.sh`:
    - It runs `docker run -d --rm --name br-sql-test -e POSTGRES_PASSWORD=test -p 127.0.0.1:55432:5432 postgres:15-alpine`.
    - It waits for `pg_isready`.
    - It applies, with `psql -v ON_ERROR_STOP=1`: `auth_stub.sql`, then `helpers.sql`, then every migration in name order, then every `*_test.sql`.
    - It sets `trap 'docker rm -f br-sql-test' EXIT`.
    - It prints `ALL SQL TESTS PASSED` and exits 0 only on success.

- [ ] **Step 2: Write the failing tests in `profiles_test.sql`.** Each block is one test, run in one `do $$ … $$` with `assert`. The tests:
  - **Direct table access is denied.**
    - As `anon`, `tests.expect_error('select * from profiles', 'permission denied')`.
    - As a user, the same holds for `insert into profiles …` and `update profiles set is_admin = true`.
  - **Anonymous users can't create a profile.** `tests.expect_error($$select set_profile('Grace', 0)$$, 'not_signed_in')` as anon.
  - **The first set succeeds.**
    - User A runs `set_profile('  Grace M.  ', 3)`. It returns name `Grace M.` and avatar 3.
    - `my_profile()` returns that one row with `is_admin = false`.
  - **Name length counts code points.**
    - These fail with `name_length`: `'G'`, `'   '`, 25 code points.
    - 24 code points succeeds, including `'😀'` repeated 12 times with 12 letters (24 code points total).
  - **Banned terms.**
    - The owner inserts the term `badword`.
    - These fail with `name_not_allowed`: `'Bad Word'`, `'b4dw0rd'`, `'xxBADWORDxx'`.
    - Normalisation: lower-case, map `0→o 1→i 3→e 4→a 5→s 7→t @→a $→s`, then drop every character that is not `a–z`.
  - **The 30-day rule.**
    - A sets a name. Changing it immediately fails with `name_too_soon:` followed by an instant 30 days after `name_changed_at`.
    - Saving the same trimmed name with a new avatar succeeds and leaves `name_changed_at` unchanged (P2-R4).
    - The owner sets `name_changed_at = now() - interval '31 days'`; the change then succeeds.
  - **Locked names.** The owner sets `name_locked = true`. A rename fails with `name_locked`, and an avatar-only change succeeds.
  - **Avatar range.** `set_profile('Grace', 8)` fails with `bad_avatar`.
  - **Callers can't grant themselves admin.** No signature of `set_profile` accepts an admin flag. After any call sequence `is_admin` stays false.
  - **`ping()`** returns 1 as anon.

- [ ] **Step 3: Run and confirm it fails.** Run `bash supabase/tests/run.sh`. Expected: it exits non-zero because the function `set_profile` doesn't exist yet.

- [ ] **Step 4: Write the migration.**
  - Create the tables.
  - Run `alter table … enable row level security` with no policies.
  - Run `revoke all on profiles, banned_terms from anon, authenticated`.
  - Seed `banned_terms` with a short list of common English slurs and profanities, about 40 terms. The implementer chooses them, lower-case and letters only.
  - Write `set_profile` as `security definer`, with `set search_path = public`. Then `revoke execute on function … from public` and grant `execute` to `authenticated` only (`ping` also goes to `anon`).

- [ ] **Step 5: Run again.** Run `bash supabase/tests/run.sh`. Expected: `ALL SQL TESTS PASSED`.

- [ ] **Step 6: Commit.**
  ```bash
  git add supabase
  git commit -m "feat(server): community profiles with server-side name rules"
  ```

### Task 2: Server — posts, reactions, hides, feed, account deletion

**Files:**
- Create:
  - `supabase/migrations/20261202000100_community_posts.sql`
  - `supabase/tests/posts_test.sql`

**Interfaces:**
- Consumes: `profiles` and the helpers from Task 1.
- Produces these tables, all with RLS on, no policies, and all grants revoked from `anon` and `authenticated`:
  - `posts(id uuid pk default gen_random_uuid(), author uuid not null references profiles(id) on delete cascade, code text not null, created_at timestamptz not null default now(), hidden_by_admin bool not null default false, unique(author, code))`. Add an index on `(created_at desc, id desc)`.
  - `reactions(post uuid references posts on delete cascade, member uuid references profiles on delete cascade, kind text not null check (kind in ('amen','well_done','keep_going')), primary key(post, member))`.
  - `post_hides(member uuid references profiles on delete cascade, post uuid references posts on delete cascade, created_at timestamptz default now(), primary key(member, post))`.
  - `person_hides(member uuid references profiles on delete cascade, hidden uuid references profiles on delete cascade, created_at timestamptz default now(), primary key(member, hidden), check (member <> hidden))`.
- Produces these RPCs. All are `security definer` and granted to `authenticated`, except `feed`, which is also granted to `anon`:
  - `feed(p_before_created timestamptz default null, p_before_id uuid default null, p_limit int default 20) returns table(id uuid, author uuid, author_name text, author_avatar int, code text, created_at timestamptz, amen int, well_done int, keep_going int, my_reaction text, is_mine bool)`.
    - Ordering is newest first.
    - Paging is a keyset on `(created_at, id) < (p_before_created, p_before_id)`.
    - `p_limit` is clamped to 1..50.
    - The feed excludes posts with `hidden_by_admin`, posts in the caller's `post_hides`, and posts whose author is in the caller's `person_hides`. The hide filters are skipped when `auth.uid()` is null.
  - `my_post_codes() returns setof text`.
  - `create_post(p_code text) returns uuid`. Errors:
    - `not_signed_in`
    - `no_profile`
    - `unknown_code` when the code is not in the Global Constraints list
    - `already_posted`
  - `delete_post(p_post uuid) returns void`. Only the author may delete; anyone else gets `not_allowed`.
  - `react(p_post uuid, p_kind text) returns void`. A null kind removes the reaction; otherwise it upserts. Errors: `bad_kind`, `no_profile`. A missing post is a silent no-op.
  - `hide_post(p_post uuid)`, `hide_person(p_user uuid)`, `unhide_person(p_user uuid)` return void and are idempotent. Hiding yourself fails with `not_allowed`.
  - `hidden_people() returns table(id uuid, name text, avatar int)`, newest hide first.
  - `delete_account() returns void`. It runs `delete from auth.users where id = auth.uid()`, and FK cascades remove the profile, posts, reactions and hides (P2-R1, P2-R2).

- [ ] **Step 1: Write the failing tests in `posts_test.sql`.** Set up users A, B and C, each with a profile, and user N without one. The tests:
  - **Posting a code.** A runs `create_post('painting:seed')` and gets back an id.
    - Running it again fails with `already_posted`.
    - `create_post('painting:moon')` and `create_post('hours:20')` fail with `unknown_code`.
    - N gets `no_profile`, and anon gets `not_signed_in`.
  - **Every code on the list is accepted.** All 24 allowed codes are accepted for B (a loop over the list).
  - **The feed works for anon.** Anon sees A's post with `author_name` and `author_avatar`, and the counts are all 0.
    - The returned columns hold nothing beyond the declared table. In particular there are no hide counts and no `is_admin`.
  - **Paging.** B posts 25 codes. The keyset is stable: page 1 returns 20 rows, and page 2 (cursor = last row) returns the remaining 6 rows (25 plus A's 1), with no duplicates.
  - **Reactions.** C reacts with `amen`, then switches to `well_done`.
    - In C's feed the post shows `amen=0, well_done=1, my_reaction='well_done'`.
    - Reacting with `null` removes it.
    - `bad_kind` is raised for `'love'`.
  - **Hides only affect the person who hides.**
    - After C runs `hide_post` on A's post, C's feed excludes it while B's feed still has it.
    - After C runs `hide_person(B)`, all of B's posts disappear for C only.
    - `hidden_people()` for C lists B. After `unhide_person(B)` they return.
    - `hide_person(C)` run by C fails with `not_allowed`.
  - **Admin-hidden posts.** The owner sets `hidden_by_admin = true` on a post, and it is gone for everyone, including its author.
  - **Deleting a post.** B running `delete_post` on A's post fails with `not_allowed`. A's own delete removes the post, and its reactions go with it.
  - **`my_post_codes()`** for A returns exactly A's codes.
  - **Deleting the account.** A runs `delete_account()`.
    - Afterwards `auth.users`, `profiles`, `posts`, `reactions`, `post_hides` and `person_hides` hold no rows referencing A, checked as owner.
    - B's and C's rows are untouched.
  - **Direct access is denied.** `select * from posts`, `reactions`, `post_hides` and `person_hides` are all denied for `anon` and `authenticated`.

- [ ] **Step 2: Run and confirm it fails.** Run `bash supabase/tests/run.sh`. Expected: it fails because the function `create_post` doesn't exist.

- [ ] **Step 3: Write the migration.** Put the allowed-code list in one `immutable` SQL function, `allowed_code(text) returns bool`, so Task 3 and future versions edit a single place.

- [ ] **Step 4: Run again.** Run `bash supabase/tests/run.sh`. Expected: `ALL SQL TESTS PASSED`. The Task 1 tests must still pass.

- [ ] **Step 5: Commit.**
  ```bash
  git commit -m "feat(server): posts, reactions, hides, feed and account deletion"
  ```

### Task 3: Server — admin functions

**Files:**
- Create:
  - `supabase/migrations/20261202000200_community_admin.sql`
  - `supabase/tests/admin_test.sql`

**Interfaces:**
- Consumes: the tables from Tasks 1 and 2.
- Produces these functions. All are `security definer`, granted to `authenticated`, and each raises `not_allowed` unless the caller's `profiles.is_admin` is true:
  - `admin_posts(p_sort text default 'newest', p_offset int default 0, p_limit int default 50) returns table(id uuid, author uuid, author_name text, code text, created_at timestamptz, hidden_by_admin bool, hidden_by int, author_name_locked bool)`.
    - It includes admin-hidden posts.
    - `p_sort` is `'newest'`, ordered by `created_at desc, id desc`, or `'most_hidden'`, ordered by `hidden_by desc, created_at desc, id desc`. Anything else raises `bad_sort`.
    - `hidden_by` is the number of distinct members in (people who hid this post) ∪ (people who hid its author) (P2-R3).
  - `admin_set_hidden(p_post uuid, p_hidden bool) returns void`.
  - `admin_delete_post(p_post uuid) returns void`.
  - `admin_reset_name(p_user uuid, p_lock bool) returns text`.
    - It sets the name to `'Reader ' || lpad((floor(random()*10000))::int::text, 4, '0')` and returns that name.
    - With `p_lock = false` it sets `name_changed_at = null`. With `p_lock = true` it sets `name_locked = true` and leaves `name_changed_at` as it is (P2-R4).
  - None of the three action functions raises for a missing post or user. The admin may act on a row deleted a moment ago.

- [ ] **Step 1: Write the failing tests in `admin_test.sql`.** The owner sets `is_admin = true` for user M.
  - **Only an admin may call these.** Non-admin A gets `not_allowed` from all four functions.
  - **`hidden_by` counts distinct people.**
    - A post by B is hidden by C and by D, and D also hid B.
    - E hid B but not the post.
    - Expect `hidden_by = 3` (C, D, E). D counts once.
  - **Sort by most hidden.** `'most_hidden'` puts that post first. `bad_sort` is raised for `'oldest'`.
  - **Hide and unhide.** After `admin_set_hidden(post, true)` the post is gone from every `feed()`, but `admin_posts` still lists it with `hidden_by_admin = true`. Calling it with `false` restores the post.
  - **Reset and lock.**
    - `admin_reset_name(B, false)` returns a name matching `^Reader [0-9]{4}$`. B can then rename immediately.
    - `admin_reset_name(B, true)` leaves B's `set_profile` with a new name failing with `name_locked`.
  - **Delete.** `admin_delete_post` removes the post along with its reactions and hides.
  - **Acting on a missing row** is a silent no-op: `admin_set_hidden` and `admin_delete_post` with a random uuid don't raise.

- [ ] **Step 2: Run and confirm it fails.** Run `bash supabase/tests/run.sh`. Expected: FAIL, because `admin_posts` doesn't exist.

- [ ] **Step 3: Write the migration.**

- [ ] **Step 4: Run again.** Expected: `ALL SQL TESTS PASSED`.

- [ ] **Step 5: Commit.**
  ```bash
  git commit -m "feat(server): admin all-posts functions"
  ```

### Task 4: App — dependencies, CommunityApi, the Supabase implementation and the privacy boundary

**Files:**
- Modify:
  - `app/pubspec.yaml`: add `supabase_flutter: ^2.18.3`, `google_sign_in: ^7.2.0` and `sign_in_with_apple: ^8.2.0`.
  - `app/android/app/src/main/AndroidManifest.xml`: add `<uses-permission android:name="android.permission.INTERNET"/>`.
  - `app/test/privacy_source_test.dart`
- Create:
  - `app/lib/community/community_api.dart`
  - `app/lib/community/supabase_community_api.dart`
  - `app/test/supabase_community_api_test.dart`

**Interfaces:**
- Produces in `community_api.dart`. No Flutter or Supabase imports are allowed here, so fakes and screens can import it freely:

```dart
enum Reaction { amen, wellDone, keepGoing } // wire: 'amen' | 'well_done' | 'keep_going'
enum AdminSort { newest, mostHidden }       // wire: 'newest' | 'most_hidden'
enum CommunityFailure { unavailable, signedOut, noProfile, nameLength, nameNotAllowed,
  nameTooSoon, nameLocked, alreadyPosted, notAllowed, unknown }
class CommunityException implements Exception {
  const CommunityException(this.failure, {this.retryAt});
  final CommunityFailure failure; final DateTime? retryAt; // retryAt only for nameTooSoon
}
class Profile { final String id, name; final int avatar; final bool isAdmin, nameLocked; final DateTime? nameChangedAt; }
class FeedPost { final String id, authorId, authorName, code; final int authorAvatar;
  final DateTime createdAt; final Map<Reaction, int> counts; final Reaction? mine; final bool isMine;
  FeedPost copyWith({Map<Reaction, int>? counts, Reaction? Function()? mine}); }
class FeedCursor { final DateTime createdAt; final String id; }
class HiddenPerson { final String id, name; final int avatar; }
class AdminPost { final String id, authorId, authorName, code; final DateTime createdAt;
  final bool hiddenByAdmin, authorNameLocked; final int hiddenBy; }
abstract interface class CommunityApi {
  Future<List<FeedPost>> feed({FeedCursor? before, int limit = 20});
  Future<Profile?> myProfile();
  Future<Profile> setProfile({required String name, required int avatar});
  Future<Set<String>> myPostCodes();
  Future<void> createPost(String code);
  Future<void> deletePost(String postId);
  Future<void> react(String postId, Reaction? reaction);
  Future<void> hidePost(String postId);
  Future<void> hidePerson(String userId);
  Future<void> unhidePerson(String userId);
  Future<List<HiddenPerson>> hiddenPeople();
  Future<void> deleteAccount();
  Future<List<AdminPost>> adminPosts({required AdminSort sort, int offset = 0, int limit = 50});
  Future<void> adminSetHidden(String postId, bool hidden);
  Future<void> adminDeletePost(String postId);
  Future<String> adminResetName(String userId, {required bool lock});
}
```

- Produces in `supabase_community_api.dart`: `class SupabaseCommunityApi implements CommunityApi`. Its constructor is `SupabaseCommunityApi(Future<dynamic> Function(String fn, Map<String, dynamic> params) rpc)`. Production passes `(fn, params) => Supabase.instance.client.rpc(fn, params: params)`.
  - **Parameter names** are exactly the SQL names from Tasks 1–3 (`p_name`, `p_avatar`, `p_code`, `p_post`, `p_kind`, `p_user`, `p_hidden`, `p_lock`, `p_sort`, `p_offset`, `p_limit`, `p_before_created`, `p_before_id`).
  - **Feed rows** whose code makes `kindOf` throw are dropped (Review Focus 3).
  - **Error mapping:**
    - A `PostgrestException` whose message starts with a code from Tasks 1–3 maps to the matching failure. `name_too_soon:<iso>` maps to `nameTooSoon` with `retryAt` parsed from the ISO value.
    - `not_signed_in` and JWT/auth errors (HTTP 401, `PGRST301`) map to `signedOut`.
    - Socket, timeout and 5xx errors map to `unavailable`. Anything else maps to `unknown`.

- [ ] **Step 1: Write the failing tests** in `supabase_community_api_test.dart`, using a recording fake `rpc`:
  - **`only codes and ids leave the phone`.** Call every method once and record `(fn, params)`. For each call, assert the param keys are a subset of the SQL names above. Then assert no value anywhere in the recorded params equals the fixture's goal (`20`), minutes (`2280`) or reader package (`'vn.biblereminder.testreader'`).
  - **`feed parses rows and skips unknown codes`.** Three rows are given: `painting:seed`, `badge:moon` and `hours:10`. Expect two `FeedPost`s. Counts and `mine` are parsed, and `well_done` maps to `Reaction.wellDone`.
  - **`feed sends the keyset cursor`.** `p_before_created` is ISO-8601 UTC and `p_before_id` is the cursor id.
  - **`errors map to failures`.** It is table-driven:
    - `name_too_soon:2026-12-31T00:00:00Z` → `nameTooSoon` with `retryAt` 2026-12-31.
    - `name_locked` → `nameLocked`.
    - `already_posted` → `alreadyPosted`.
    - code `PGRST301` → `signedOut`.
    - a `SocketException` → `unavailable`.
    - `boom` → `unknown`.
  - **`react sends null to remove`.** It sends `{'p_post': id, 'p_kind': null}`.

- [ ] **Step 2: Rewrite `privacy_source_test.dart`.**
  - Keep the HTTP detector.
  - Add `package:supabase`, `package:supabase_flutter`, `package:google_sign_in` and `package:sign_in_with_apple` to it.
  - Allow matches only under `lib/community/`, except in `lib/community/community_api.dart`.
  - Add a test that `lib/main.dart` is the only file outside `lib/community/` allowed to import `package:supabase_flutter`. It is used only for `Supabase.initialize` (Task 5).

- [ ] **Step 3: Run the new tests and confirm they fail.** Run `timeout 300 flutter test test/supabase_community_api_test.dart test/privacy_source_test.dart --timeout 30s`. Expected: FAIL, because the files don't exist yet.

- [ ] **Step 4: Implement both files.** Run `flutter pub get` and keep `pubspec.lock` committed.

- [ ] **Step 5: Run the checks.**
  - Run the two test files plus the full suite. Expected: all pass.
  - Run `flutter analyze`. Expected: `No issues found!`.

- [ ] **Step 6: Commit.**
  ```bash
  git commit -m "feat(community): API boundary with a privacy-checked Supabase client"
  ```

### Task 5: App — configuration, sign-in and startup wiring

**Files:**
- Create:
  - `app/lib/community/community_config.dart`
  - `app/lib/community/community_auth.dart`
  - `app/config/community.example.json`
  - `app/test/community_config_test.dart`
- Modify:
  - `app/lib/main.dart`: `main()` and `startApp`.
  - Root `.gitignore`: add `app/config/community.*.json` and `!app/config/community.example.json`.
  - `app/ios/Runner/Info.plist`: add the reversed Google iOS client id as a URL scheme. This is iOS only and unverified.

**Interfaces:**
- Produces:
  - `class CommunityConfig { final String url, anonKey, googleWebClientId, googleIosClientId; bool get isConfigured; static CommunityConfig fromEnvironment(); }`
    - It reads `String.fromEnvironment` for the keys `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `GOOGLE_WEB_CLIENT_ID` and `GOOGLE_IOS_CLIENT_ID`.
    - `isConfigured` is true when the URL, anon key and web client id are all non-empty.
  - `enum SignInProvider { google, apple }`
  - The auth interface:

```dart
abstract interface class CommunityAuth {
  String? get userId;                       // null when signed out
  Stream<String?> get userIdChanges;
  List<SignInProvider> get providers;        // Android: [google]; iOS: [apple, google]
  Future<bool> signIn(SignInProvider provider); // false when the user cancels; throws CommunityException(unavailable) on failure
  Future<void> signOut();
}
```

  - `class SupabaseCommunityAuth implements CommunityAuth`, built as `SupabaseCommunityAuth(SupabaseClient client, CommunityConfig config, TargetPlatform platform)`:
    - **Google:** call `GoogleSignIn.instance.initialize(serverClientId: config.googleWebClientId, clientId: <iOS id on iOS>)` once, then `authenticate()`. Take the `idToken` and call `client.auth.signInWithIdToken(provider: OAuthProvider.google, idToken: …)`. Follow the google_sign_in 7 example in the `supabase_flutter` README in the pub cache. If that example also passes an access token, get it the same way it does.
    - **Apple** (iOS: unverified): create a random raw nonce and send its SHA-256 to `SignInWithApple.getAppleIDCredential`. Then call `signInWithIdToken(provider: OAuthProvider.apple, idToken: …, nonce: rawNonce)`.
    - **Cancel:** `GoogleSignInException` with code `canceled`, or Apple `AuthorizationErrorCode.canceled`, returns false.
    - **`signOut()`:** calls `client.auth.signOut()` and also `GoogleSignIn.instance.signOut()`.
  - Changed signature: `startApp(Future<LocalStore> Function() openStore, {CommunityController? community})`.
    - `main()` builds a `CommunityConfig`.
    - If it is configured, `main()` awaits `Supabase.initialize(url:, anonKey:)`. On any exception it treats the build as unconfigured.
    - It then passes `CommunityController(api: SupabaseCommunityApi(...), auth: SupabaseCommunityAuth(...))`, or `CommunityController.unconfigured()` (Task 6).

- [ ] **Step 1: Write the failing test** in `community_config_test.dart`. `CommunityConfig(url: '', anonKey: 'k', googleWebClientId: 'w', googleIosClientId: '').isConfigured` is false, and with all three required keys set it is true.

- [ ] **Step 2: Run it and confirm it fails.** Then implement the config, the auth and the `main` wiring. `main` must still start when unconfigured: the existing `app_smoke_test` passes without dart-defines.

- [ ] **Step 3: Run the checks.** Run the full suite plus `flutter analyze`, then `flutter build apk --debug` once. Expected: all pass, and the build succeeds.

- [ ] **Step 4: Commit.**
  ```bash
  git commit -m "feat(community): config from dart-defines, Google sign-in, Apple on iOS (unverified)"
  ```

### Task 6: App — CommunityController

**Files:**
- Create:
  - `app/lib/community/community_controller.dart`
  - `app/test/community_controller_test.dart`
  - `app/test/fakes/fake_community.dart`: `FakeCommunityApi` and `FakeCommunityAuth`. Their failures are scriptable per method, and each records its calls. Tasks 7–11 reuse them.

**Interfaces:**
- Consumes: `CommunityApi`, `CommunityAuth` and `CommunityException` from Tasks 4 and 5.
- Produces:

```dart
enum CommunityState { unconfigured, loading, unavailable, signedOut, needsProfile, member }
class CommunityController extends ChangeNotifier {
  CommunityController({required CommunityApi api, required CommunityAuth auth});
  CommunityController.unconfigured();               // state stays unconfigured; every action is a no-op
  CommunityState get state;
  Profile? get profile;
  List<FeedPost> get posts;                          // loaded pages, newest first
  bool get hasMore; bool get loadingMore;
  Set<String> get postedCodes;                       // empty unless member
  List<SignInProvider> get providers;
  Future<void> start();                              // first feed page + (if signed in) profile and postedCodes
  Future<void> refresh();                            // reload from the top
  Future<void> loadMore();                           // next page via FeedCursor of the last post; no-op if !hasMore or in flight
  Future<bool> signIn(SignInProvider p);             // true when signed in; then state is member or needsProfile
  Future<void> saveProfile({required String name, required int avatar}); // throws CommunityException for name errors
  Future<void> react(String postId, Reaction kind);  // tapping the current reaction removes it
  Future<void> hidePost(String postId);
  Future<void> hidePerson(String userId);            // removes all loaded posts by userId
  Future<void> deletePost(String postId);
  Future<void> share(String code);                   // createPost, then adds to postedCodes; alreadyPosted counts as success
  Future<void> signOut();
  Future<void> deleteAccount();
}
```

- Rules:
  - `start()` always loads the feed, even when signed out.
  - If the first page throws `unavailable`, the state is `unavailable`. `refresh()` can recover from it.
  - `react`, `hidePost`, `hidePerson` and `deletePost` are optimistic. The list changes and listeners are notified before the API call. On failure, restore the exact previous list and rethrow the `CommunityException`.
  - Each of `react` (per post), `share` (per code), `saveProfile`, `deleteAccount` and `loadMore` ignores new calls while one is in flight (Review Focus 4).
  - Any `CommunityFailure.signedOut` from any call means: call `auth.signOut()`, clear `profile` and `postedCodes`, set `state = signedOut`, and keep the feed as is (Review Focus 2).
  - Auth stream changes to null follow the same path.
  - `deleteAccount()` calls `api.deleteAccount()` and then `auth.signOut()`. The controller has no `LocalStore` dependency, so reading data can't be touched.

- [ ] **Step 1: Write the failing tests** in `community_controller_test.dart`, using the fakes.
  - **`signed out still reads the feed`**: state is `signedOut`, posts are loaded, `postedCodes` is empty.
  - **`unavailable server shows unavailable and refresh recovers`.**
  - **`first sign-in without a profile needs a profile, then member after saveProfile`.**
  - **`saveProfile surfaces nameTooSoon with retryAt`.**
  - **`react is optimistic, toggles off, and rolls back on failure`.** Counts are checked: amen 2 → 3 with mine `amen`; tapping again gives 2 with mine null; and the failure path restores 3/amen.
  - **`double react while in flight sends one call`.**
  - **`hidePerson removes every loaded post by that author`.**
  - **`loadMore pages with the last post's cursor and stops when a page is short`.** 45 posts arrive in pages of 20, 20 and 5; `hasMore` is false after the third.
  - **`share adds to postedCodes; alreadyPosted is treated as shared`.**
  - **`a signedOut failure anywhere drops to signedOut and keeps the feed`.**
  - **`deleteAccount calls the API once then signs out`.** Even on a double tap, there is one call.
  - **`unconfigured controller ignores every action`.**

- [ ] **Step 2: Run and confirm they fail.** Then implement.

- [ ] **Step 3: Run the checks.** Run the full suite plus `flutter analyze`. Expected: all pass, with no analyzer issues.

- [ ] **Step 4: Commit.**
  ```bash
  git commit -m "feat(community): controller with optimistic actions and session loss handling"
  ```

### Task 7: App — avatars, profile screen, strings, sign-in gate, relative time

**Files:**
- Create:
  - `app/assets/avatars/{leaf,wave,lamp,sun,tree,drop,grape,bird}.svg`
  - `app/lib/ui/widgets/avatar.dart`
  - `app/lib/screens/profile_screen.dart`
  - `app/lib/screens/community_gate.dart`
  - `app/test/profile_screen_test.dart`
- Modify:
  - `app/pubspec.yaml`: add the assets entry `assets/avatars/`.
  - `app/lib/ui/strings.dart`
  - `app/lib/ui/format.dart`
  - `app/test/format_test.dart`

**Interfaces:**
- Produces `Avatar({required int index, double size = 40})`. It is a circle filled with one of the colours below, with that index's motif centred at 55% of the size.

  | Index | Colour | Motif colour | Motif |
  |---|---|---|---|
  | 0 | `#dceeb1` | ink | leaf |
  | 1 | `#c5b0f4` | ink | wave |
  | 2 | `#f4ecd6` | ink | lamp |
  | 3 | `#efd4d4` | ink | sun |
  | 4 | `#c8e6cd` | ink | tree |
  | 5 | `#f3c9b6` | ink | drop |
  | 6 | `#1f1d3d` | white | grape |
  | 7 | `#e4ebd9` | ink | bird |

  Each motif is a single-colour flat SVG in the style of the paintings. Draw the shapes in `currentColor` and colour them through `ColorFilter`. Semantics label: `S.avatarLabel(index)`.
- Produces `String relativeTime(DateTime then, DateTime now)`:
  - under 1 min → `just now`
  - under 60 min → `{n} min ago`
  - under 24 h → `{n} h ago`
  - under 7 days → `{n} d ago`
  - otherwise `monthDay(then)`
  - A future `then` counts as `just now`.
- Produces `ProfileScreen({required CommunityController controller})`. It creates the profile when `controller.profile == null`, and edits it otherwise.
  - Layout:
    - The title `S.profileTitle` (Newsreader).
    - A `S.displayName` field, prefilled when editing, with helper text `S.nameHelp`.
    - A live counter `{n}/24`, counting `runes.length` of the trimmed text.
    - `S.picture`, then an 8-avatar grid. The selection is a 2px black ring, and each target is 48dp.
    - A black pill button: `S.join` when creating, `S.save` when editing.
  - Validation and errors:
    - The button is disabled while the trimmed rune count is outside 2–24.
    - The server errors show inline under the field: `S.nameNotAllowed`, `S.nameTooSoon(monthDay(retryAt))` and `S.nameLocked`. While locked, the field is read-only, shows `S.nameLocked`, and the picture can still be saved.
    - `unavailable` shows the SnackBar `S.cantReach`.
    - On success the screen pops with `true`.
- Produces `Future<bool> ensureMember(BuildContext context, CommunityController c)`:
  - If the state is `member`, return true.
  - If it is `signedOut`, show a bottom sheet (radius 24) with `S.joinTitle`, `S.joinBody`, and one black pill per `c.providers` (`S.continueApple`, `S.continueGoogle`). The chosen provider runs `c.signIn`; a cancel returns false, and a failure shows the SnackBar `S.signInFailed`.
  - If the state is then `needsProfile`, push `ProfileScreen` and return its result.
  - `unavailable` or `unconfigured` shows the SnackBar `S.communityUnavailable` and returns false.
- Adds these strings to `S`, exactly:

```dart
// Community
static const communityUnavailable = 'Community is unavailable right now';
static const cantReach = "Couldn't reach Community. Try again.";
static const signInFailed = "Couldn't sign in. Try again.";
static const joinTitle = 'Share your paintings and milestones';
static const joinBody = 'Your minutes and goal stay private.';
static const continueGoogle = 'Continue with Google', continueApple = 'Continue with Apple';
static const profileTitle = 'How should others see you?';
static const displayName = 'Display name', picture = 'Picture', join = 'Join Community';
static const nameHelp = '2–24 characters. Your Google name is never shown.';
static const nameNotAllowed = "This name isn't allowed. Try another.";
static String nameTooSoon(String date) => 'You can change your name again on $date';
static const nameLocked = "This name can't be changed";
static String avatarLabel(int i) => 'Picture ${i + 1}';
static const kindPainting = 'completed a painting', kindSet = 'completed a set',
    kindMilestone = 'reached a milestone';
static const reactions = ['Amen', 'Well done', 'Keep going'];
static String reactionCount(String label, int n) => n == 0 ? label : '$label $n';
static const hidePost = 'Hide this post', deletePost = 'Delete post';
static String hidePerson(String name) => 'Hide posts from $name';
static const share = 'Share', shared = 'Shared';
static const justNow = 'just now';
static String minAgo(int n) => '$n min ago';
static String hoursAgo(int n) => '$n h ago';
static String daysAgo(int n) => '$n d ago';
// Settings › Community and Admin
static const community = 'Community', nameAndPicture = 'Name and picture',
    hiddenPeople = 'Hidden people', noHiddenPeople = 'No one is hidden', unhide = 'Unhide',
    signOut = 'Sign out', deleteAccount = 'Delete account', cancel = 'Cancel';
static const deleteTitle = 'Delete your Community account?';
static const deleteBody = 'Your name, picture, posts and reactions are removed from our server within 30 days. Your goal, minutes and paintings stay on this phone.';
static const admin = 'Admin', allPosts = 'All posts', newest = 'Newest', mostHidden = 'Most hidden';
static String hiddenBy(int n) => n == 1 ? 'Hidden by 1 person' : 'Hidden by $n people';
static const visible = 'Visible', hiddenState = 'Hidden', hide = 'Hide', delete = 'Delete',
    resetName = 'Reset name', lockName = 'Lock name';
static const lockConfirm = "Lock this name? The person won't be able to change it again.";
static const deletePostConfirm = 'Delete this post for everyone?';
```

- [ ] **Step 1: Write the failing tests.**
  - In `format_test.dart`, test `relativeTime`: 0 s, 59 s, 60 s, 59 min, 60 min, 23 h, 24 h, 6 d, 7 d, and a future time.
  - In `profile_screen_test.dart`:
    - `join is disabled until 2 to 24 code points`: ` G ` is disabled; `Grace` is enabled; 25 code points (including emoji) is disabled; 24 code points is enabled, with the counter showing `24/24`.
    - `server name errors show inline`: one case each for the 3 errors, through `FakeCommunityApi`.
    - `locked name is read-only but the picture still saves`.
    - `avatar targets are 48dp and announce Picture n`.
    - `ensureMember signs in, then opens the profile when none exists`.
    - `ensureMember on Android offers only Google`.
    - `cancelled sign-in returns false without a SnackBar`.
    - `320 dp at 2.0x text has no overflow`.

- [ ] **Step 2: Run and confirm they fail.** Then implement.

- [ ] **Step 3: Run the checks.** Run the full suite and analyze. Expected: all pass, with no analyzer issues.

- [ ] **Step 4: Commit.**
  ```bash
  git commit -m "feat(community): avatars, profile screen and the sign-in gate"
  ```

### Task 8: App — Community feed screen

**Files:**
- Modify:
  - `app/lib/screens/community_screen.dart` (full rewrite)
  - `app/lib/ui/widgets/milestone_card.dart`
  - `app/lib/main.dart`: pass the controller and call `start()` the first time the tab opens.
  - `app/test/community_screen_test.dart` (rewrite)

**Interfaces:**
- Consumes: `CommunityController` (Task 6), plus `Avatar`, `relativeTime` and `ensureMember` (Task 7).
- Produces `CommunityScreen({required CommunityController controller})`.
- Produces a changed `MilestoneCard({required String code, Album? album})`. When `album` is null, the painting and set cards show every piece complete. Posts from other people don't depend on the viewer's album, and existing callers keep passing `album`.
- Layout, top to bottom:
  1. The title `S.tabs[3]` (Newsreader, as on the other tabs).
  2. **The state block.**
     - When the state is `signedOut`: a white tile (radius 8, hairline) with `S.joinTitle`, `S.joinBody`, and one black pill per provider. A tap runs `ensureMember`.
     - When it is `unavailable` or `unconfigured`: the single muted line `S.communityUnavailable`. No tile and no spinner.
  3. **The feed**, newest first, pull-to-refresh. When the list is empty and the state is not unavailable, show `S.noPosts`.
  4. **Each post** is a white tile (radius 8, hairline, padding 16):
     - Header: avatar (32), name (body w500), then on a second line `kind · relativeTime` in meta style.
       - `kind` is `S.kindPainting` or `S.kindSet` by `kindOf(code)`; goalDays and hours use `S.kindMilestone`.
     - The ⋯ icon button (48dp target) sits at the right of the header:
       - On your own post: `S.deletePost`, with a confirm dialog.
       - On another person's post: `S.hidePost` and `S.hidePerson(name)`.
     - Body: `MilestoneCard(code: code)` with no album.
     - Footer: three pills from `S.reactions` with `S.reactionCount`. Mine is a black pill with white text; the others are white with a hairline. Each target is 48dp.
       - Tapping while not a member runs `ensureMember` first.
       - A failure shows the SnackBar `S.cantReach`.
  5. **Paging.** `loadMore()` fires when the scroll position is within 600 px of the end. A small `CircularProgressIndicator` shows only while `loadingMore`.

- [ ] **Step 1: Write the failing tests** in `community_screen_test.dart`, with fakes. Keep the existing tests at 320 dp at 1.0x and 2.0x with no overflow, adapted to the new screen.
  - **`signed out shows the join tile and the feed`.**
  - **`unavailable shows one line and the other tabs still work`.** Use the full `MyApp` and switch to Today.
  - **`a post shows avatar, name, kind, time, card and reactions`.**
  - **`my reaction is a black pill and tapping it again removes it`.**
  - **`reaction while signed out opens sign-in`.**
  - **`own post menu offers delete; others offer the two hides`.**
  - **`hide person removes their posts from the list`.**
  - **`failed reaction restores counts and shows cantReach`.**
  - **`scrolling near the end loads the next page`.**
  - **`an unknown code from a newer app is not shown`.** The fake api returns it unfiltered, and the screen guards with `kindOf`.
  - **`MilestoneCard without album shows a complete painting`.**

- [ ] **Step 2: Run and confirm they fail.** Then implement.

- [ ] **Step 3: Run the checks.** Run the full suite and analyze. Expected: all pass, with no analyzer issues.

- [ ] **Step 4: Commit.**
  ```bash
  git commit -m "feat(community): public feed with reactions, hides and paging"
  ```

### Task 9: App — the Share entry points

**Files:**
- Modify:
  - `app/lib/screens/milestone_screen.dart`
  - `app/lib/screens/album_screen.dart`, the `_MilestoneRow`
  - `app/lib/main.dart`: pass the controller through
  - `app/test/album_screen_test.dart`
  - `app/test/milestone_screen_test.dart` (create it if missing)

**Interfaces:**
- Consumes: `CommunityController.share`, `postedCodes` and `state`; `ensureMember`.
- Produces:
  - `MilestoneScreen({required String code, required Album album, required CommunityController community})`.
  - `AlbumScreen(controller:, community:)`.
- Behaviour:
  - Under the card, the MilestoneScreen shows a black pill `S.share`.
    - If the code is already in `postedCodes`, the pill is a disabled white pill reading `S.shared` instead.
    - The pill is hidden entirely when the state is `unconfigured`.
    - A tap runs `ensureMember` and then `share(code)`. On success the label becomes `S.shared`; on failure it shows the SnackBar `S.cantReach`.
  - Album milestone rows:
    - An unposted milestone gets a trailing small white pill `S.share` (48dp target). It shares in place by the same path, and it is hidden when unconfigured.
    - A posted milestone shows the meta text `S.shared` instead.
- Privacy: sharing sends only the code, as already pinned by Task 4's test.

- [ ] **Step 1: Write the failing tests.**
  - **`milestone screen shares once and then shows Shared`.** A double tap makes one `createPost` call.
  - **`already posted milestone shows Shared disabled`.**
  - **`album rows show Share only for unposted milestones`.**
  - **`no Share button when Community is unconfigured`.**
  - **`share while signed out goes through sign-in and profile first`.**

- [ ] **Step 2: Run and confirm they fail.** Then implement.

- [ ] **Step 3: Run the checks.** Run the full suite and analyze.

- [ ] **Step 4: Commit.**
  ```bash
  git commit -m "feat(community): share milestones from the milestone page and the album"
  ```

### Task 10: App — the Settings › Community section and Hidden people

**Files:**
- Modify:
  - `app/lib/screens/settings_screen.dart`
  - `app/test/settings_screen_test.dart`
- Create:
  - `app/lib/screens/hidden_people_screen.dart`
  - `app/test/hidden_people_screen_test.dart`

**Interfaces:**
- Consumes: `CommunityController` (`profile`, `signOut`, `deleteAccount`), `CommunityApi.hiddenPeople` and `unhidePerson`, `ProfileScreen`.
  - Add `Future<List<HiddenPerson>> hiddenPeople()` and `Future<void> unhidePerson(String id)` to `CommunityController`. They pass straight through. `unhidePerson` follows the in-flight rule and then calls `refresh()`.
- Produces:
  - `SettingsScreen({required AppController controller, required CommunityController community})`.
  - `HiddenPeopleScreen({required CommunityController community})`.
- The section appears between Reminder and About, and only when the state is `member`. Its heading is `S.community`, and it has these rows:
  1. `S.nameAndPicture`, with the current name as its value. It pushes `ProfileScreen`.
  2. `S.hiddenPeople`. It pushes `HiddenPeopleScreen`.
  3. `S.signOut`.
  4. `S.deleteAccount`, in ribbon red. It opens a dialog with `S.deleteTitle`, `S.deleteBody`, `S.cancel` and a destructive `S.deleteAccount` button. A confirm runs `deleteAccount`; a failure shows the SnackBar `S.cantReach`.
- When `profile.isAdmin` is true, an extra section `S.admin` appears with one row, `S.allPosts`, which pushes `AdminPostsScreen` (Task 11). Until Task 11 lands, Task 10 pushes a placeholder `Scaffold`, and Task 11 replaces it.
- `HiddenPeopleScreen` lists rows of avatar, name and an `S.unhide` white pill. With an empty list it shows `S.noHiddenPeople`. While loading it shows a spinner; on error it shows `S.cantReach`.

- [ ] **Step 1: Write the failing tests.**
  - **`community section appears only for members`.**
  - **`delete account asks first and keeps reading data`.** After confirming, the `AppController`'s goal, days and album are unchanged, and the state is `signedOut`.
  - **`cancel keeps the account`.**
  - **`admin row only for admins`.**
  - **`hidden people lists and unhides`.**
  - **`empty hidden list shows No one is hidden`.**

- [ ] **Step 2: Run and confirm they fail.** Then implement.

- [ ] **Step 3: Run the checks.** Run the full suite and analyze.

- [ ] **Step 4: Commit.**
  ```bash
  git commit -m "feat(community): settings section, hidden people and account deletion"
  ```

### Task 11: App — the admin "All posts" screen

**Files:**
- Create:
  - `app/lib/screens/admin_posts_screen.dart`
  - `app/test/admin_posts_screen_test.dart`
- Modify:
  - `app/lib/screens/settings_screen.dart`: replace the placeholder.

**Interfaces:**
- Consumes the `CommunityApi` admin methods, reached through `CommunityController`. Add the pass-through methods `adminPosts`, `adminSetHidden`, `adminDeletePost` and `adminResetName`. Each action follows the in-flight rule for its post or user id.
- Produces `AdminPostsScreen({required CommunityController community})`.
  - Title: `S.allPosts`.
  - Sort: a segmented pill with `S.newest` and `S.mostHidden`. It uses the same component as the Journal periods: the selected segment is a black pill.
  - Paging: offset-based, 50 per page, and it loads more near the end.
  - Each row:
    - Line 1: `milestoneLabel(code)` and the post kind.
    - Line 2 (meta): author name, `relativeTime`, `S.hiddenBy(n)`, and `S.visible` or `S.hiddenState`.
    - The ⋯ menu:
      - `S.hide` or `S.unhide`, depending on the current state.
      - `S.delete`, which confirms with `S.deletePostConfirm`.
      - `S.resetName`.
      - `S.lockName`, which confirms with `S.lockConfirm`.
    - Results update the row in place: a deleted row is removed, and a reset updates the author name on every row by that author.
    - A failure shows the SnackBar `S.cantReach`.
    - A `notAllowed` failure, for an admin flag that was revoked, pops the screen.
  - A row for a post deleted in the meantime: the action succeeds silently, as Task 3 specifies.

- [ ] **Step 1: Write the failing tests.**
  - **`lists posts with hidden counts and state`.**
  - **`most hidden sort asks the API for mostHidden`.**
  - **`hide toggles to Unhide in place`.**
  - **`delete asks first and removes the row`.**
  - **`reset name updates every row by that author`.**
  - **`lock asks first`.**
  - **`double tap on an action sends one call`.**
  - **`notAllowed pops back to Settings`.**
  - **`320 dp at 2.0x has no overflow`.**

- [ ] **Step 2: Run and confirm they fail.** Then implement.

- [ ] **Step 3: Run the checks.** Run the full suite and analyze.

- [ ] **Step 4: Commit.**
  ```bash
  git commit -m "feat(community): admin all-posts screen"
  ```

### Task 12: Keep-alive, the deploy runbook and the docs

**Files:**
- Create:
  - `.github/workflows/supabase-keepalive.yml`
  - `supabase/README.md`
- Modify:
  - `DESIGN.md`, the "App" section: Community tile, post, reaction pill and avatars.
  - `docs/testing/mvp.md`: add a `## v1 plan 2` heading with empty case rows for Task 13.

**Details:**
- **The workflow**:
  - Triggers: `on: schedule: - cron: '17 3 * * *'` and `workflow_dispatch`.
  - One job runs `curl --fail -sS -X POST "$SUPABASE_URL/rest/v1/rpc/ping" -H "apikey: $SUPABASE_ANON_KEY" -H "Authorization: Bearer $SUPABASE_ANON_KEY" -H 'Content-Type: application/json' -d '{}'`.
  - It reads the repository secrets `SUPABASE_PROD_URL` and `SUPABASE_PROD_ANON_KEY`.
  - It contains no other secret.
- **The `README.md`** is for the owner. It is a numbered runbook:
  1. Create two projects, `bible-reminder-test` and `bible-reminder-prod`, on the free tier.
  2. Apply the migrations with `supabase db push`, or paste them in order in the SQL editor.
  3. Google Cloud setup:
     - Create a Web OAuth client and paste its ID and secret into Supabase Auth › Google.
     - Create an Android OAuth client for `vn.biblereminder.bible_reminder` with the SHA-1 of the debug keystore (`keytool -list -v -keystore ~/.android/debug.keystore -storepass android`). Add the upload key and Play App Signing SHA-1 later, in Plan 3.
     - Note: the iOS client is unverified.
  4. Create `app/config/community.test.json` and `app/config/community.prod.json` from the example file.
  5. Run `flutter run --dart-define-from-file=config/community.test.json`.
  6. First admin: sign in once in the app, then run `update profiles set is_admin = true where id = (select id from auth.users where email = '<owner email>');`.
  7. Add the GitHub secrets for the keep-alive.
- **Check:** `python3 -c "import yaml,sys; yaml.safe_load(open('.github/workflows/supabase-keepalive.yml'))"` exits 0, and `bash supabase/tests/run.sh` still passes.
- **Commit:**
  ```bash
  git commit -m "chore(community): keep-alive job, deploy runbook and design notes"
  ```

### Task 13: Live check against the test project (gated on owner inputs)

**Blocked until the owner provides:**
- the test project's URL and anon key;
- Google OAuth configured in Supabase;
- the Android OAuth client with the emulator's debug SHA-1;
- an email for the first admin.

The controller asks the owner for these when Task 12 is done. Never put them in Git.

- [ ] **Step 1:** Apply the three migrations to the test project, following the runbook.

- [ ] **Step 2:** Build with `flutter build apk --debug --dart-define-from-file=config/community.test.json` and install it on `emulator-5554` (API 36).

- [ ] **Step 3:** Run each case below and record it in `docs/testing/mvp.md` under `## v1 plan 2` as PASS, FAIL or UNVERIFIED, with a screenshot `docs/testing/screenshots/v2-*.png`.
  1. Signed out, the feed loads (it may be empty).
  2. Sign in with Google, create a profile (name and picture), Join.
  3. Share a milestone from the Album. It appears in the feed with the right card.
  4. React, change the reaction, remove it.
  5. A second account (a second Google account on the emulator) hides the post and then hides the person. Then unhide the person from Settings.
  6. Make the first account an admin. All posts shows "Hidden by 1 person" (P2-R3). Then Hide/Unhide, Reset name and Lock name.
  7. A rename within 30 days shows the too-soon message.
  8. Turn airplane mode on: Community shows `Community is unavailable right now`, and Today and Journal still work.
  9. Delete the account. In the dashboard, the auth user and the rows are gone (this confirms P2-R1 on real Supabase). Today's data on the phone is unchanged.
  10. Privacy: capture the requests with `adb logcat` plus the Supabase API logs. Only codes, ids and the name/avatar go out.

- [ ] **Step 4:** Commit the docs and screenshots.
  ```bash
  git commit -m "docs(testing): v1 plan 2 live community checks"
  ```
