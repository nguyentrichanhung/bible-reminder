-- The admin console: the all-posts list, hiding, deletion and name resets.
-- A..E are members, M is the admin, N has no profile.
do $$
begin
  insert into auth.users (id, email) values
    ('a3a00000-0000-4000-8000-00000000000a', 'admin-a@example.com'),
    ('b3b00000-0000-4000-8000-00000000000b', 'admin-b@example.com'),
    ('c3c00000-0000-4000-8000-00000000000c', 'admin-c@example.com'),
    ('d3d00000-0000-4000-8000-00000000000d', 'admin-d@example.com'),
    ('e3e00000-0000-4000-8000-00000000000e', 'admin-e@example.com'),
    ('ad000000-0000-4000-8000-00000000000f', 'admin-m@example.com'),
    ('f3f00000-0000-4000-8000-000000000010', 'admin-n@example.com');
  perform tests.as_user('a3a00000-0000-4000-8000-00000000000a');
  perform set_profile(auth.uid(), 'Alice', 1);
  perform tests.as_user('b3b00000-0000-4000-8000-00000000000b');
  perform set_profile(auth.uid(), 'Bob', 2);
  perform tests.as_user('c3c00000-0000-4000-8000-00000000000c');
  perform set_profile(auth.uid(), 'Carol', 3);
  perform tests.as_user('d3d00000-0000-4000-8000-00000000000d');
  perform set_profile(auth.uid(), 'Dave', 4);
  perform tests.as_user('e3e00000-0000-4000-8000-00000000000e');
  perform set_profile(auth.uid(), 'Eve', 5);
  perform tests.as_user('ad000000-0000-4000-8000-00000000000f');
  perform set_profile(auth.uid(), 'Mod', 0);
  perform tests.as_owner();
  update profiles set is_admin = true where id = 'ad000000-0000-4000-8000-00000000000f';
  raise notice 'PASS seed members, an admin and a user without a profile';
end $$;

do $$
declare
  v_post uuid := gen_random_uuid();
begin
  perform tests.as_user('a3a00000-0000-4000-8000-00000000000a');
  perform tests.expect_error($q$select * from admin_posts()$q$, 'not_allowed');
  perform tests.expect_error(
    format('select admin_set_hidden(auth.uid(), %L, true)', v_post), 'not_allowed');
  perform tests.expect_error(
    format('select admin_delete_post(auth.uid(), %L)', v_post), 'not_allowed');
  perform tests.expect_error(
    format('select admin_reset_name(auth.uid(), %L, false)', 'b3b00000-0000-4000-8000-00000000000b'),
    'not_allowed');

  -- A caller with no profile is not an admin either.
  perform tests.as_user('f3f00000-0000-4000-8000-000000000010');
  perform tests.expect_error($q$select * from admin_posts()$q$, 'not_allowed');

  perform tests.as_anon();
  perform tests.expect_error($q$select * from admin_posts()$q$, 'permission denied for function');
  perform tests.as_owner();
  raise notice 'PASS only an admin may call the admin functions';
end $$;

do $$
declare
  v_post uuid;
  v_row record;
  v_names text[];
begin
  perform tests.as_owner();
  select p.proargnames into v_names from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'admin_posts';
  if v_names is distinct from array[
       'p_sort', 'p_offset', 'p_limit', 'id', 'author', 'author_name', 'code',
       'created_at', 'hidden_by_admin', 'hidden_by', 'author_name_locked'] then
    raise exception 'admin_posts returns %', v_names;
  end if;

  perform tests.as_user('b3b00000-0000-4000-8000-00000000000b');
  select create_post(auth.uid(), 'painting:seed') into v_post;

  perform tests.as_user('c3c00000-0000-4000-8000-00000000000c');
  perform hide_post(auth.uid(), v_post);
  perform tests.as_user('d3d00000-0000-4000-8000-00000000000d');
  perform hide_post(auth.uid(), v_post);
  perform hide_person(auth.uid(), 'b3b00000-0000-4000-8000-00000000000b');
  perform tests.as_user('e3e00000-0000-4000-8000-00000000000e');
  perform hide_person(auth.uid(), 'b3b00000-0000-4000-8000-00000000000b');

  perform tests.as_user('ad000000-0000-4000-8000-00000000000f');
  select * into v_row from admin_posts() where id = v_post;
  if not found then
    raise exception 'admin_posts lost the post';
  end if;
  if v_row.hidden_by <> 3 then
    raise exception 'hidden_by was %', v_row.hidden_by;
  end if;
  if v_row.author_name is distinct from 'Bob'
     or v_row.code is distinct from 'painting:seed'
     or v_row.hidden_by_admin or v_row.author_name_locked then
    raise exception 'admin_posts returned %', v_row;
  end if;
  if (select pg_typeof(hidden_by) from admin_posts() limit 1) is distinct from 'integer'::regtype then
    raise exception 'hidden_by is not an int';
  end if;
  perform tests.as_owner();
  raise notice 'PASS hidden_by counts each person once';
end $$;

do $$
declare
  v_hidden uuid;
  v_first uuid;
begin
  perform tests.as_owner();
  select id into v_hidden from posts
  where author = 'b3b00000-0000-4000-8000-00000000000b' and code = 'painting:seed';

  perform tests.as_user('c3c00000-0000-4000-8000-00000000000c');
  perform create_post(auth.uid(), 'painting:sea');

  perform tests.as_user('ad000000-0000-4000-8000-00000000000f');
  select id into v_first from admin_posts('most_hidden') limit 1;
  if v_first is distinct from v_hidden then
    raise exception 'most_hidden put % first', v_first;
  end if;
  perform tests.expect_error($q$select * from admin_posts('oldest')$q$, 'bad_sort');
  perform tests.as_owner();
  raise notice 'PASS most_hidden puts the most hidden post first and refuses an unknown sort';
end $$;

do $$
declare
  v_post uuid;
  v_row record;
  v_rows int;
begin
  perform tests.as_owner();
  select id into v_post from posts
  where author = 'c3c00000-0000-4000-8000-00000000000c' and code = 'painting:sea';

  perform tests.as_user('ad000000-0000-4000-8000-00000000000f');
  perform admin_set_hidden(auth.uid(), v_post, true);
  select * into v_row from admin_posts() where id = v_post;
  if not found or not v_row.hidden_by_admin then
    raise exception 'admin_posts did not report the post as hidden';
  end if;

  perform tests.as_anon();
  select count(*) into v_rows from feed(p_limit => 50) where id = v_post;
  if v_rows <> 0 then
    raise exception 'an admin hidden post is still in the anon feed';
  end if;
  perform tests.as_user('c3c00000-0000-4000-8000-00000000000c');
  select count(*) into v_rows from feed(p_limit => 50) where id = v_post;
  if v_rows <> 0 then
    raise exception 'an admin hidden post is still in the author''s feed';
  end if;

  perform tests.as_user('ad000000-0000-4000-8000-00000000000f');
  perform admin_set_hidden(auth.uid(), v_post, false);
  perform tests.as_anon();
  select count(*) into v_rows from feed(p_limit => 50) where id = v_post;
  if v_rows <> 1 then
    raise exception 'the post did not come back: % in the anon feed', v_rows;
  end if;
  perform tests.as_user('ad000000-0000-4000-8000-00000000000f');
  select * into v_row from admin_posts() where id = v_post;
  if not found or v_row.hidden_by_admin then
    raise exception 'admin_posts still reports the post as hidden';
  end if;
  perform tests.as_owner();
  raise notice 'PASS an admin hide removes the post everywhere and an admin unhide restores it';
end $$;

do $$
declare
  v_name text;
  v_row record;
  v_changed timestamptz;
begin
  perform tests.as_user('ad000000-0000-4000-8000-00000000000f');
  v_name := admin_reset_name(auth.uid(), 'b3b00000-0000-4000-8000-00000000000b', false);
  if v_name !~ '^Reader [0-9]{4}$' then
    raise exception 'a reset returned "%"', v_name;
  end if;

  perform tests.as_user('b3b00000-0000-4000-8000-00000000000b');
  select * into v_row from set_profile(auth.uid(), 'Bobby', 2);
  if not found or v_row.name is distinct from 'Bobby' then
    raise exception 'B could not rename after a reset: %', v_row;
  end if;

  perform tests.as_owner();
  select name_changed_at into v_changed from profiles
  where id = 'b3b00000-0000-4000-8000-00000000000b';

  perform tests.as_user('ad000000-0000-4000-8000-00000000000f');
  v_name := admin_reset_name(auth.uid(), 'b3b00000-0000-4000-8000-00000000000b', true);
  if v_name !~ '^Reader [0-9]{4}$' then
    raise exception 'a locked reset returned "%"', v_name;
  end if;

  perform tests.as_owner();
  select * into v_row from profiles where id = 'b3b00000-0000-4000-8000-00000000000b';
  if not v_row.name_locked or v_row.name is distinct from v_name
     or v_row.name_changed_at is distinct from v_changed then
    raise exception 'the locked reset left %', v_row;
  end if;

  perform tests.as_user('b3b00000-0000-4000-8000-00000000000b');
  perform tests.expect_error($q$select set_profile(auth.uid(), 'Roberto', 2)$q$, 'name_locked');
  perform tests.as_owner();
  raise notice 'PASS a reset clears the cooldown and a lock holds until it is removed';
end $$;

do $$
declare
  v_post uuid;
  v_rows int;
begin
  perform tests.as_owner();
  select id into v_post from posts
  where author = 'b3b00000-0000-4000-8000-00000000000b' and code = 'painting:seed';

  perform tests.as_user('c3c00000-0000-4000-8000-00000000000c');
  perform react(auth.uid(), v_post, 'amen');
  perform tests.as_owner();
  select count(*) into v_rows from reactions where post = v_post;
  if v_rows <> 1 then
    raise exception 'expected one reaction before deleting, found %', v_rows;
  end if;

  perform tests.as_user('ad000000-0000-4000-8000-00000000000f');
  perform admin_delete_post(auth.uid(), v_post);

  perform tests.as_owner();
  select count(*) into v_rows from posts where id = v_post;
  if v_rows <> 0 then
    raise exception 'the post survived';
  end if;
  select count(*) into v_rows from reactions where post = v_post;
  if v_rows <> 0 then
    raise exception '% reactions survived the post', v_rows;
  end if;
  select count(*) into v_rows from post_hides where post = v_post;
  if v_rows <> 0 then
    raise exception '% post hides survived the post', v_rows;
  end if;
  raise notice 'PASS deleting a post takes its reactions and hides with it';
end $$;

do $$
declare
  v_missing uuid := gen_random_uuid();
  v_rows int;
begin
  -- The admin may act on a row somebody deleted a moment ago.
  perform tests.as_user('ad000000-0000-4000-8000-00000000000f');
  perform admin_set_hidden(auth.uid(), v_missing, true);
  perform admin_delete_post(auth.uid(), v_missing);
  perform admin_reset_name(auth.uid(), v_missing, true);
  perform tests.as_owner();
  select count(*) into v_rows from profiles where id = v_missing;
  if v_rows <> 0 then
    raise exception 'a reset of a missing user created a profile';
  end if;
  raise notice 'PASS acting on a missing row is a silent no-op';
end $$;

do $$
begin
  -- Leave no posts behind: posts_test.sql counts every post in the database.
  delete from auth.users where id in (
    'a3a00000-0000-4000-8000-00000000000a',
    'b3b00000-0000-4000-8000-00000000000b',
    'c3c00000-0000-4000-8000-00000000000c',
    'd3d00000-0000-4000-8000-00000000000d',
    'e3e00000-0000-4000-8000-00000000000e',
    'ad000000-0000-4000-8000-00000000000f',
    'f3f00000-0000-4000-8000-000000000010');
  raise notice 'PASS admin test rows are removed';
end $$;
