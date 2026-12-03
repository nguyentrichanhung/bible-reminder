# Supabase setup

The app keeps authentication and Community data in Supabase. This is the owner's
runbook for the two projects, Google sign-in and the keep-alive job.

`<project-ref>` and `<owner email>` are placeholders the Supabase dashboard fills
in. No key, secret or project URL belongs in Git.

## Run the SQL tests

```sh
bash supabase/tests/run.sh
```

Needs Docker. The script starts a throwaway Postgres container named
`br-sql-test` on port 55432, applies the migrations and the tests, and removes
the container when it ends.

## Runbook

1. **Create the projects.** In the Supabase dashboard, create two free-tier
   projects: `bible-reminder-test` for the live check and `bible-reminder-prod`
   for release. They can sit in different organisations.

2. **Apply the migrations.** For each project, either link it and push:

   ```sh
   supabase link --project-ref <project-ref>
   supabase db push
   ```

   or paste `20261202000000_community_profiles.sql`,
   `20261202000100_community_posts.sql` and
   `20261202000200_community_admin.sql` from `supabase/migrations/` into the SQL
   editor of that project, in that order. Do both projects; the tests and the
   app expect the same schema.

3. **Google Cloud.** In a Google Cloud project:
   - Create a **Web** OAuth client. Paste its ID and secret into Supabase ›
     Authentication › Providers › Google in each project, and keep the ID for
     step 4.
   - Create an **Android** OAuth client for the package
     `vn.biblereminder.bible_reminder` with the debug keystore's SHA-1:

     ```sh
     keytool -list -v -keystore ~/.android/debug.keystore -storepass android
     ```

     Add the upload key and the Play App Signing SHA-1 in Plan 3, when the app is
     packaged for the store.
   - The iOS client is unverified: no iOS build has run against it.

4. **Make the app config files.** Copy `app/config/community.example.json` to
   `app/config/community.test.json` and `app/config/community.prod.json`, and
   fill in that project's `SUPABASE_URL` and `SUPABASE_ANON_KEY` (the anon key,
   never the service-role key), the Web client ID from step 3 as
   `GOOGLE_WEB_CLIENT_ID`, and `GOOGLE_IOS_CLIENT_ID` when there is an iOS
   client. These files are gitignored; only the example file is committed.

5. **Run the app against the test project.**

   ```sh
   cd app
   flutter run --dart-define-from-file=config/community.test.json
   ```

6. **Make the first admin.** In the app, sign in and finish the name and
   picture screen (Join Community). Signing in alone does not create the
   profile row. Then, in the SQL editor of the project you signed in to, run:

   ```sql
   update profiles set is_admin = true
   where id = (select id from auth.users where email = '<owner email>');
   ```

   The editor must report `UPDATE 1`. `UPDATE 0` means the profile isn't
   there yet, so finish the name screen first and run it again.

   `is_admin` is never writable from the app: the profile RPCs set the name and
   picture only, so this update is the only way in. The All posts row and the
   admin screen appear on the next launch.

7. **Add the keep-alive secrets.** In the GitHub repository, add
   `SUPABASE_PROD_URL` and `SUPABASE_PROD_ANON_KEY` under Settings › Secrets and
   variables › Actions. `.github/workflows/supabase-keepalive.yml` calls the
   `ping` RPC once a day with them and holds no other secret. Run the workflow
   once by hand (Actions › Supabase keep-alive › Run workflow) to check it.

## Free-tier pause

A free-tier project pauses after about a week without activity, and a paused
project answers no requests until it is restored. The keep-alive job only pings
prod. The test project can pause between checks; restore it from the dashboard
(open the project and choose **Restore project**) before running the app
against it.

## Delete account

Deleting the account in the app calls a server-side RPC that removes the
`auth.users` row. Every Community table reaches that row through a foreign key
that cascades, so the profile, posts, reactions and hides go with it. The goal,
minutes and paintings stay on the phone. The live check on the test project
still confirms that the RPC is allowed to delete from `auth.users`, and that no
rows are left behind.
