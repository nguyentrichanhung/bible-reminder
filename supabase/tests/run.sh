#!/usr/bin/env bash
# Runs the SQL tests against a throwaway Postgres container.
set -euo pipefail

cd "$(dirname "$0")/../.."

image="${POSTGRES_IMAGE:-postgres:15-alpine}"
container=br-sql-test
port=55432

if docker ps -a --format '{{.Names}}' | grep -qx "$container"; then
  echo "container $container already exists; remove it before running the SQL tests" >&2
  exit 1
fi

cleanup() { docker rm -f "$container" >/dev/null 2>&1 || true; }
trap cleanup EXIT

docker run -d --rm --name "$container" \
  -e POSTGRES_PASSWORD=test \
  -p "127.0.0.1:$port:5432" \
  "$image" >/dev/null

# The initdb temp server is unix-socket only, so probing over TCP waits for the real one.
for _ in $(seq 1 60); do
  if docker exec "$container" pg_isready -h 127.0.0.1 -U postgres -d postgres -q; then
    break
  fi
  sleep 0.5
done
if ! docker exec "$container" pg_isready -h 127.0.0.1 -U postgres -d postgres -q; then
  echo "$image did not become ready" >&2
  docker logs "$container" 2>&1 | tail -20 >&2
  exit 1
fi

apply() {
  docker exec -i "$container" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q -f - < "$1"
}

apply supabase/tests/auth_stub.sql
apply supabase/tests/helpers.sql
for file in supabase/migrations/*.sql; do
  if [ -e "$file" ]; then apply "$file"; fi
done
for file in supabase/tests/*_test.sql; do
  apply "$file"
done

# set_profile must lock the row before reading name_locked/name_changed_at: a second
# session that reaches the function while the lock is held has to see the committed values.
lock_user=a11ce000-0000-4000-8000-000000000001
lock_marker=/tmp/br-sql-lock-held
docker exec "$container" rm -f "$lock_marker"

docker exec -i "$container" psql -U postgres -d postgres -q >/dev/null <<SQL &
begin;
update profiles set name_locked = true, name_changed_at = now() - interval '31 days'
where id = '$lock_user';
\! touch $lock_marker
-- Commit only once the other session is actually blocked by this backend, 10 s at most.
-- pg_stat_activity cannot be used here: it hides backends that connect after this
-- transaction started, and pg_locks/pg_blocking_pids have no such filter.
do \$\$
declare i int;
begin
  for i in 1..100 loop
    if exists (
      select 1 from pg_locks w
      where not w.granted
        and w.pid <> pg_backend_pid()
        and pg_blocking_pids(w.pid) @> array[pg_backend_pid()]
    ) then
      return;
    end if;
    perform pg_sleep(0.1);
  end loop;
  raise exception 'session 2 never waited on the row lock';
end \$\$;
commit;
SQL
locker=$!

for _ in $(seq 1 100); do
  if docker exec "$container" test -f "$lock_marker"; then break; fi
  sleep 0.1
done
if ! docker exec "$container" test -f "$lock_marker"; then
  echo "the lock holder never started" >&2
  exit 1
fi

blocked=$(docker exec -i "$container" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -tA 2>&1 <<SQL
begin;
set local role authenticated;
set local request.jwt.claims = '{"sub":"$lock_user"}';
select set_profile(auth.uid(), 'Concurrent Rename', 1);
commit;
SQL
) || true
if ! wait "$locker"; then
  echo "the lock holder failed; the other session never waited on the lock" >&2
  exit 1
fi

if ! grep -q 'name_locked' <<<"$blocked"; then
  echo "set_profile did not wait for the row lock: $blocked" >&2
  exit 1
fi
echo "PASS set_profile waits for the row lock"

# react and the hides must hold the target row before writing: the concurrent delete waits
# for them instead of racing them. Session 1 keeps its transaction open and commits only once
# session 2 is seen blocked by it; the check then counts the rows that had to disappear.
race_user=9ace0000-0000-4000-8000-000000000001
hidee=9ace0000-0000-4000-8000-000000000004
nohidee=9ace0000-0000-4000-8000-000000000005
race_post=9ace0000-0000-4000-8000-000000000002
race_post2=9ace0000-0000-4000-8000-000000000003
hidden_post=9ace0000-0000-4000-8000-000000000006
nohidden_post=9ace0000-0000-4000-8000-000000000007
missing_post=9ace0000-0000-4000-8000-00000000fffd
missing_user=9ace0000-0000-4000-8000-00000000fffe
docker exec -i "$container" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q <<SQL
insert into auth.users (id, email) values
  ('$race_user', 'racer@example.com'),
  ('$hidee', 'hidee@example.com'),
  ('$nohidee', 'nohidee@example.com');
insert into profiles (id, name, avatar) values
  ('$race_user', 'Racer', 0),
  ('$hidee', 'Hidee', 1),
  ('$nohidee', 'Nohidee', 2);
insert into posts (id, author, code) values
  ('$race_post', '$race_user', 'painting:seed'),
  ('$race_post2', '$race_user', 'painting:sea'),
  ('$hidden_post', '$race_user', 'painting:valley'),
  ('$nohidden_post', '$race_user', 'set:peace');
insert into post_hides (member, post) values ('$race_user', '$nohidden_post');
insert into person_hides (member, hidden) values ('$race_user', '$nohidee');
SQL

# Usage: race <label> <session-1 sql> <session-2 sql> <session-2 user> [<check sql>]
#        [<session-1 user>] [<expected error in session 2>]
# The check must report the rows that had to disappear, as "x/y" expected to be 0/0.
# An expected error is for races where session 2 failing is the right outcome.
race_no=0
race() {
  local label=$1 first=$2 second=$3 second_user=$4 check=${5:-} first_user=${6:-$race_user}
  local second_error=${7:-}
  local marker reactor output left

  race_no=$((race_no + 1))
  marker=/tmp/br-sql-race-lock-$race_no
  docker exec "$container" rm -f "$marker"

  docker exec -i "$container" psql -U postgres -d postgres -q -v ON_ERROR_STOP=1 >/dev/null <<SQL &
begin;
set local role authenticated;
set local request.jwt.claims = '{"sub":"$first_user"}';
$first;
reset role;
\! touch $marker
-- Commit only once session 2 is actually blocked by this backend, 10 s at most.
do \$\$
declare i int;
begin
  for i in 1..100 loop
    if exists (
      select 1 from pg_locks w
      where not w.granted
        and w.pid <> pg_backend_pid()
        and pg_blocking_pids(w.pid) @> array[pg_backend_pid()]
    ) then
      return;
    end if;
    perform pg_sleep(0.1);
  end loop;
  raise exception 'session 2 never waited for session 1';
end \$\$;
commit;
SQL
  reactor=$!

  for _ in $(seq 1 100); do
    if docker exec "$container" test -f "$marker"; then break; fi
    sleep 0.1
  done
  if ! docker exec "$container" test -f "$marker"; then
    echo "session 1 never started the $label race" >&2
    exit 1
  fi

  output=$(docker exec -i "$container" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -tA 2>&1 <<SQL
begin;
set local role authenticated;
set local request.jwt.claims = '{"sub":"$second_user"}';
$second;
commit;
SQL
  ) || true
  if ! wait "$reactor"; then
    echo "session 1 failed during the $label race; session 2 never waited for it" >&2
    exit 1
  fi
  if [ -n "$second_error" ]; then
    if ! grep -q "$second_error" <<<"$output"; then
      echo "the $label second session did not fail with $second_error: $output" >&2
      exit 1
    fi
  elif grep -q ERROR <<<"$output"; then
    echo "the $label second session errored after waiting: $output" >&2
    exit 1
  fi

  if [ -n "$check" ]; then
    left=$(docker exec -i "$container" psql -U postgres -d postgres -tA -c "$check")
    if [ "$left" != "0/0" ]; then
      echo "after the $label race $left rows were left" >&2
      exit 1
    fi
  fi
}

race "react with a reaction" \
  "select react(auth.uid(), '$race_post', 'amen')" \
  "select delete_post(auth.uid(), '$race_post')" \
  "$race_user" \
  "select (select count(*) from posts where id = '$race_post')
        || '/' || (select count(*) from reactions where post = '$race_post')"
echo "PASS react waits for the post row lock"

# The uncommitted reaction row blocks the cascade delete by itself, so the race above passes
# with or without the post lock. The no-op variants below write nothing, so only the row lock
# can hold session 2 back: remove the lock and they stop waiting at once.
race "react without a reaction" \
  "select react(auth.uid(), '$race_post2', null)" \
  "select delete_post(auth.uid(), '$race_post2')" \
  "$race_user" \
  "select (select count(*) from posts where id = '$race_post2')
        || '/' || (select count(*) from reactions where post = '$race_post2')"
echo "PASS react locks the post even when it writes nothing"

race "hide post" \
  "select hide_post(auth.uid(), '$hidden_post')" \
  "select delete_post(auth.uid(), '$hidden_post')" \
  "$race_user" \
  "select (select count(*) from posts where id = '$hidden_post')
        || '/' || (select count(*) from post_hides where post = '$hidden_post')"
echo "PASS hide_post waits for the post row lock"

race "hide post again" \
  "select hide_post(auth.uid(), '$nohidden_post')" \
  "select delete_post(auth.uid(), '$nohidden_post')" \
  "$race_user" \
  "select (select count(*) from posts where id = '$nohidden_post')
        || '/' || (select count(*) from post_hides where post = '$nohidden_post')"
echo "PASS hide_post locks the post even when it writes nothing"

race "hide person" \
  "select hide_person(auth.uid(), '$hidee')" \
  "select delete_account(auth.uid())" \
  "$hidee" \
  "select (select count(*) from profiles where id = '$hidee')
        || '/' || (select count(*) from person_hides where member = '$hidee' or hidden = '$hidee')"
echo "PASS hide_person waits for the profile row lock"

race "hide person again" \
  "select hide_person(auth.uid(), '$nohidee')" \
  "select delete_account(auth.uid())" \
  "$nohidee" \
  "select (select count(*) from profiles where id = '$nohidee')
        || '/' || (select count(*) from person_hides where member = '$nohidee' or hidden = '$nohidee')"
echo "PASS hide_person locks the profile even when it writes nothing"

# The hides must also hold the caller's own profile: these calls write nothing and lock no target,
# so only that lock can hold a concurrent deletion of the caller's account back (R33a).
caller_post=9ace0000-0000-4000-8000-00000000a001
caller_person=9ace0000-0000-4000-8000-00000000a002
docker exec -i "$container" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q <<SQL
insert into auth.users (id, email) values
  ('$caller_post', 'caller-post@example.com'),
  ('$caller_person', 'caller-person@example.com');
insert into profiles (id, name, avatar) values
  ('$caller_post', 'Caller Post', 0),
  ('$caller_person', 'Caller Person', 1);
SQL

race "hide post as a member being deleted" \
  "select hide_post(auth.uid(), '$missing_post')" \
  "select delete_account(auth.uid())" \
  "$caller_post" \
  "select (select count(*) from profiles where id = '$caller_post')
        || '/' || (select count(*) from post_hides where member = '$caller_post')" \
  "$caller_post"
echo "PASS hide_post locks the caller's profile"

race "hide person as a member being deleted" \
  "select hide_person(auth.uid(), '$missing_user')" \
  "select delete_account(auth.uid())" \
  "$caller_person" \
  "select (select count(*) from profiles where id = '$caller_person')
        || '/' || (select count(*) from person_hides where member = '$caller_person')" \
  "$caller_person"
echo "PASS hide_person locks the caller's profile"

# admin_reset_name must hold the profile row before writing: a set_profile that arrives during
# the reset waits, then fails on the lock the reset just applied.
name_admin=ad000000-0000-4000-8000-000000000001
name_user=b1b10000-0000-4000-8000-000000000002
docker exec -i "$container" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q <<SQL
insert into auth.users (id, email) values
  ('$name_admin', 'name-admin@example.com'),
  ('$name_user', 'name-user@example.com');
insert into profiles (id, name, avatar, is_admin) values
  ('$name_admin', 'Mod', 0, true),
  ('$name_user', 'Namey', 1, false);
SQL

race "admin name reset" \
  "select admin_reset_name(auth.uid(), '$name_user', true)" \
  "select set_profile(auth.uid(), 'Renamed', 0)" \
  "$name_user" \
  "select (select count(*) from profiles where id = '$name_user' and not name_locked)
        || '/' || (select count(*) from profiles where id = '$name_user' and name not like 'Reader %')" \
  "$name_admin" \
  "name_locked"
echo "PASS admin_reset_name waits for and applies the profile row lock"

docker exec -i "$container" psql -U postgres -d postgres -q \
  -c "delete from auth.users where id in ('$name_admin', '$name_user')" >/dev/null

docker exec -i "$container" psql -U postgres -d postgres -q \
  -c "delete from auth.users where id = '$race_user'" >/dev/null

echo "ALL SQL TESTS PASSED"
