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

echo "ALL SQL TESTS PASSED"
