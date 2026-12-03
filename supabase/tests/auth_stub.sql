-- Stand-in for the parts of Supabase that migrations depend on.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin;

create schema auth;

create table auth.users (
  id uuid primary key,
  email text
);

create function auth.uid() returns uuid
language sql stable as $$
  select nullif(current_setting('request.jwt.claims', true)::json->>'sub', '')::uuid
$$;

-- As on Supabase, clients may call auth.uid(); auth tables stay closed.
grant usage on schema auth to anon, authenticated;

-- Supabase grants new public tables to anon and authenticated; migrations must revoke.
alter default privileges in schema public grant all on tables to anon, authenticated;
