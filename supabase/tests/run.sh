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
select set_profile('Concurrent Rename', 1);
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

echo "ALL SQL TESTS PASSED"
