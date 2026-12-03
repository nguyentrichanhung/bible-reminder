-- Profiles: tables are closed, every write goes through set_profile.
do $$
begin
  insert into auth.users (id, email) values
    ('a11ce000-0000-4000-8000-000000000001', 'grace@example.com'),
    ('b0b00000-0000-4000-8000-000000000002', 'bob@example.com');
  raise notice 'PASS seed users';
end $$;

do $$
begin
  perform tests.as_anon();
  perform tests.expect_error('select * from profiles', 'permission denied');
  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  perform tests.expect_error($q$insert into profiles (id, name, avatar) values ('a11ce000-0000-4000-8000-000000000001', 'Hacker', 0)$q$, 'permission denied');
  perform tests.expect_error('update profiles set is_admin = true', 'permission denied');
  perform tests.as_owner();
  raise notice 'PASS direct table access is denied';
end $$;

do $$
begin
  perform tests.as_anon();
  perform tests.expect_error($q$select set_profile(auth.uid(), 'Grace', 0)$q$, 'permission denied for function');
  perform tests.as_owner();
  raise notice 'PASS anonymous cannot call set_profile';
end $$;

do $$
begin
  perform tests.as_anon();
  perform tests.expect_error(
    $q$select trim_profile_name(' Grace ')$q$, 'permission denied for function');
  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  perform tests.expect_error(
    $q$select trim_profile_name(' Grace ')$q$, 'permission denied for function');
  perform tests.as_owner();
  raise notice 'PASS the name trimmer is not part of the public API';
end $$;

do $$
begin
  perform tests.as_user(null);
  perform tests.expect_error($q$select set_profile(auth.uid(), 'Grace', 0)$q$, 'not_signed_in');
  perform tests.as_owner();
  raise notice 'PASS authenticated without a subject is not signed in';
end $$;

do $$
declare
  v_row record;
  v_rows int;
begin
  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  select * into v_row from set_profile(auth.uid(), '  Grace M.  ', 3);
  if v_row.name is distinct from 'Grace M.' or v_row.avatar is distinct from 3 then
    raise exception 'set_profile returned name "%" avatar %', v_row.name, v_row.avatar;
  end if;
  select count(*) into v_rows from my_profile();
  if v_rows <> 1 then
    raise exception 'my_profile returned % rows', v_rows;
  end if;
  select * into v_row from my_profile();
  if v_row.name is distinct from 'Grace M.' or v_row.avatar is distinct from 3
     or v_row.is_admin or v_row.name_locked or v_row.name_changed_at is null then
    raise exception 'my_profile returned %', v_row;
  end if;
  perform tests.as_owner();
  raise notice 'PASS the first set creates the profile';
end $$;

do $$
declare
  v_row record;
begin
  update profiles set name_changed_at = now() - interval '31 days'
  where id = 'a11ce000-0000-4000-8000-000000000001';
  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  perform tests.expect_error($q$select set_profile(auth.uid(), E'\t\t', 0)$q$, 'name_length');
  perform tests.expect_error(format('select set_profile(auth.uid(), %L, 0)', chr(160) || chr(12288)), 'name_length');
  perform tests.expect_error(format('select set_profile(auth.uid(), %L, 0)', chr(133) || chr(1680)), 'name_length');
  select * into v_row from set_profile(auth.uid(), E'\tGrace' || chr(160), 2);
  if v_row.name is distinct from 'Grace' or v_row.avatar is distinct from 2 then
    raise exception 'trimmed to name "%" avatar %', v_row.name, v_row.avatar;
  end if;
  perform tests.as_owner();
  raise notice 'PASS whitespace around a name is trimmed';
end $$;

do $$
declare
  v_row record;
begin
  update profiles set name_changed_at = now() - interval '31 days'
  where id = 'a11ce000-0000-4000-8000-000000000001';
  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  select * into v_row from set_profile(auth.uid(), chr(8203) || 'Grace', 3);
  if v_row.name is distinct from chr(8203) || 'Grace' or char_length(v_row.name) <> 6 then
    raise exception 'zero-width space returned "%" with % code points', v_row.name, char_length(v_row.name);
  end if;
  perform tests.as_owner();
  raise notice 'PASS a zero-width space inside a name is kept';
end $$;

do $$
declare
  v_row record;
begin
  update profiles set name_changed_at = now() - interval '31 days'
  where id = 'a11ce000-0000-4000-8000-000000000001';
  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  perform tests.expect_error($q$select set_profile(auth.uid(), 'G', 0)$q$, 'name_length');
  perform tests.expect_error($q$select set_profile(auth.uid(), '   ', 0)$q$, 'name_length');
  perform tests.expect_error(format('select set_profile(auth.uid(), %L, 0)', repeat('a', 25)), 'name_length');
  select * into v_row from set_profile(auth.uid(), repeat('😀', 12) || 'abcdefghijkl', 1);
  if char_length(v_row.name) <> 24 then
    raise exception '24 code points kept as % code points', char_length(v_row.name);
  end if;
  perform tests.as_owner();
  raise notice 'PASS name length counts code points';
end $$;

do $$
begin
  insert into banned_terms (term) values ('badword');
  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  perform tests.expect_error($q$select set_profile(auth.uid(), 'Bad Word', 0)$q$, 'name_not_allowed');
  perform tests.expect_error($q$select set_profile(auth.uid(), 'b4dw0rd', 0)$q$, 'name_not_allowed');
  perform tests.expect_error($q$select set_profile(auth.uid(), 'xxBADWORDxx', 0)$q$, 'name_not_allowed');
  perform tests.as_owner();
  raise notice 'PASS banned terms are blocked after normalisation';
end $$;

do $$
declare
  v_row record;
begin
  perform tests.as_user('b0b00000-0000-4000-8000-000000000002');
  select * into v_row from set_profile(auth.uid(), 'Graceful', 1);
  if v_row.name is distinct from 'Graceful' or v_row.avatar is distinct from 1 then
    raise exception 'first set returned name "%" avatar %', v_row.name, v_row.avatar;
  end if;
  perform tests.as_owner();
  insert into banned_terms (term) values ('grace');
  perform tests.as_user('b0b00000-0000-4000-8000-000000000002');
  select * into v_row from set_profile(auth.uid(), 'Graceful', 4);
  if v_row.name is distinct from 'Graceful' or v_row.avatar is distinct from 4 then
    raise exception 'avatar-only save after the ban returned name "%" avatar %', v_row.name, v_row.avatar;
  end if;
  perform tests.expect_error($q$select set_profile(auth.uid(), 'Graceful Grace', 2)$q$, 'name_not_allowed');
  perform tests.as_owner();
  delete from banned_terms where term = 'grace';
  raise notice 'PASS banned terms only block a new name';
end $$;

do $$
declare
  v_before timestamptz;
  v_after timestamptz;
  v_expected timestamptz;
  v_message text;
  v_row record;
begin
  update profiles set name = 'Grace M.', avatar = 3, name_changed_at = now(), name_locked = false
  where id = 'a11ce000-0000-4000-8000-000000000001';
  select name_changed_at + interval '30 days' into v_expected
  from profiles where id = 'a11ce000-0000-4000-8000-000000000001';

  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  begin
    perform set_profile(auth.uid(), 'Grace M. Two', 4);
  exception when others then
    v_message := sqlerrm;
  end;
  if not starts_with(coalesce(v_message, ''), 'name_too_soon:') then
    raise exception 'expected name_too_soon, got "%"', coalesce(v_message, 'no error');
  end if;
  if replace(v_message, 'name_too_soon:', '')::timestamptz is distinct from v_expected then
    raise exception 'allowed instant % is not %', replace(v_message, 'name_too_soon:', ''), v_expected;
  end if;

  perform tests.as_owner();
  select name_changed_at into v_before from profiles where id = 'a11ce000-0000-4000-8000-000000000001';
  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  perform set_profile(auth.uid(), '  Grace M.  ', 5);
  perform tests.as_owner();
  select name_changed_at into v_after from profiles where id = 'a11ce000-0000-4000-8000-000000000001';
  if v_after is distinct from v_before then
    raise exception 'avatar-only save moved name_changed_at from % to %', v_before, v_after;
  end if;

  update profiles set name_changed_at = now() - interval '31 days'
  where id = 'a11ce000-0000-4000-8000-000000000001';
  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  select * into v_row from set_profile(auth.uid(), 'Grace After Thirty', 4);
  if v_row.name is distinct from 'Grace After Thirty' or v_row.avatar is distinct from 4 then
    raise exception 'rename returned name "%" avatar %', v_row.name, v_row.avatar;
  end if;
  perform tests.as_owner();
  raise notice 'PASS names can change once per 30 days';
end $$;

do $$
declare
  v_row record;
begin
  update profiles set name_locked = true, name_changed_at = now() - interval '31 days'
  where id = 'a11ce000-0000-4000-8000-000000000001';
  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  perform tests.expect_error($q$select set_profile(auth.uid(), 'Locked Attempt', 4)$q$, 'name_locked');
  select * into v_row from set_profile(auth.uid(), 'Grace After Thirty', 6);
  if v_row.avatar is distinct from 6 then
    raise exception 'avatar-only change while locked returned avatar %', v_row.avatar;
  end if;
  perform tests.as_owner();
  update profiles set name_locked = false where id = 'a11ce000-0000-4000-8000-000000000001';
  raise notice 'PASS a locked name still accepts a new avatar';
end $$;

do $$
begin
  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  perform tests.expect_error($q$select set_profile(auth.uid(), 'Grace After Thirty', 8)$q$, 'bad_avatar');
  perform tests.as_owner();
  raise notice 'PASS avatars are 0 to 7';
end $$;

do $$
declare
  v_args int;
  v_admin bool;
begin
  select p.pronargs into v_args from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'set_profile';
  if v_args is distinct from 3 then
    raise exception 'set_profile must take (p_as, p_name, p_avatar), its argument count is %', v_args;
  end if;

  perform tests.as_user('a11ce000-0000-4000-8000-000000000001');
  perform set_profile(auth.uid(), 'Grace After Thirty', 7);
  select is_admin into v_admin from my_profile();
  if v_admin then
    raise exception 'caller became admin';
  end if;
  perform tests.as_owner();
  select p.is_admin into v_admin from profiles p where p.id = 'a11ce000-0000-4000-8000-000000000001';
  if v_admin then
    raise exception 'profile became admin';
  end if;
  raise notice 'PASS set_profile cannot grant admin';
end $$;

do $$
begin
  perform tests.as_anon();
  if ping() <> 1 then
    raise exception 'ping did not return 1';
  end if;
  perform tests.as_owner();
  raise notice 'PASS ping answers anon';
end $$;
