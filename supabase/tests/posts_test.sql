-- Posts, reactions, hides, the public feed and account deletion.
-- A, B and C have profiles, N has none.
do $$
begin
  insert into auth.users (id, email) values
    ('a0a00000-0000-4000-8000-00000000000a', 'alice@example.com'),
    ('b0b00000-0000-4000-8000-00000000000b', 'bob@example.com'),
    ('c0c00000-0000-4000-8000-00000000000c', 'carol@example.com'),
    ('f00d0000-0000-4000-8000-00000000000d', 'nadia@example.com');
  perform tests.as_user('a0a00000-0000-4000-8000-00000000000a');
  perform set_profile(auth.uid(), 'Alice', 1);
  perform tests.as_user('b0b00000-0000-4000-8000-00000000000b');
  perform set_profile(auth.uid(), 'Bob', 2);
  perform tests.as_user('c0c00000-0000-4000-8000-00000000000c');
  perform set_profile(auth.uid(), 'Carol', 3);
  perform tests.as_owner();
  raise notice 'PASS seed users and profiles';
end $$;

do $$
declare
  v_post uuid;
begin
  perform tests.as_user('a0a00000-0000-4000-8000-00000000000a');
  select create_post(auth.uid(), 'painting:seed') into v_post;
  if v_post is null then
    raise exception 'create_post returned no id';
  end if;
  perform tests.expect_error($q$select create_post(auth.uid(), 'painting:seed')$q$, 'already_posted');
  perform tests.expect_error($q$select create_post(auth.uid(), 'painting:moon')$q$, 'unknown_code');
  perform tests.expect_error($q$select create_post(auth.uid(), 'hours:20')$q$, 'unknown_code');

  perform tests.as_user('f00d0000-0000-4000-8000-00000000000d');
  perform tests.expect_error($q$select create_post(auth.uid(), 'painting:seed')$q$, 'no_profile');

  perform tests.as_user(null);
  perform tests.expect_error($q$select create_post(auth.uid(), 'painting:seed')$q$, 'not_signed_in');

  perform tests.as_anon();
  perform tests.expect_error($q$select create_post(auth.uid(), 'painting:seed')$q$, 'permission denied for function');
  perform tests.as_owner();
  raise notice 'PASS one post per known code, for members only';
end $$;

do $$
declare
  v_codes text[] := array[
    'painting:seed', 'painting:sea', 'painting:valley', 'painting:lamp',
    'painting:morning', 'painting:city', 'painting:tree', 'painting:well',
    'painting:vine', 'painting:eagle', 'painting:hills', 'painting:sparrow',
    'set:peace', 'set:light', 'set:rivers', 'set:wings',
    'goal-days:1', 'goal-days:7', 'goal-days:30', 'goal-days:100', 'goal-days:365',
    'hours:10', 'hours:50', 'hours:100'
  ];
  v_code text;
  v_rows int;
begin
  perform tests.as_user('b0b00000-0000-4000-8000-00000000000b');
  foreach v_code in array v_codes loop
    perform create_post(auth.uid(), v_code);
  end loop;
  select count(*) into v_rows from my_post_codes() as c(code);
  if v_rows <> 24 then
    raise exception 'B has % codes after posting all 24', v_rows;
  end if;
  perform tests.as_owner();
  raise notice 'PASS every allowed code is accepted';
end $$;

do $$
declare
  v_codes text[];
begin
  perform tests.as_user('a0a00000-0000-4000-8000-00000000000a');
  select array_agg(c.code) into v_codes from my_post_codes() as c(code);
  if v_codes is distinct from array['painting:seed'] then
    raise exception 'my_post_codes returned %', v_codes;
  end if;
  perform tests.as_owner();
  raise notice 'PASS my_post_codes lists the caller''s codes';
end $$;

do $$
declare
  v_post uuid;
  v_row record;
  v_names text[];
  v_rows int;
begin
  perform tests.as_owner();
  select id into v_post from posts where author = 'a0a00000-0000-4000-8000-00000000000a'
    and code = 'painting:seed';

  select p.proargnames into v_names from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'feed';
  if v_names is distinct from array[
       'p_before_created', 'p_before_id', 'p_limit', 'id', 'author', 'author_name',
       'author_avatar', 'code', 'created_at', 'amen', 'well_done', 'keep_going',
       'my_reaction', 'is_mine'] then
    raise exception 'feed returns %', v_names;
  end if;

  perform tests.as_anon();
  select count(*) into v_rows from feed(p_limit => 50) where id = v_post;
  if v_rows <> 1 then
    raise exception 'anon found % rows for the post', v_rows;
  end if;
  select * into v_row from feed(p_limit => 50) where id = v_post;
  if v_row.author_name is distinct from 'Alice' or v_row.author_avatar is distinct from 1 then
    raise exception 'anon saw name "%" avatar %', v_row.author_name, v_row.author_avatar;
  end if;
  if v_row.amen <> 0 or v_row.well_done <> 0 or v_row.keep_going <> 0 then
    raise exception 'anon saw counts %/%/%', v_row.amen, v_row.well_done, v_row.keep_going;
  end if;
  if v_row.my_reaction is not null or v_row.is_mine then
    raise exception 'anon saw reaction "%" mine %', v_row.my_reaction, v_row.is_mine;
  end if;
  perform tests.as_owner();
  raise notice 'PASS the feed answers anon with the author name and zero counts';
end $$;

do $$
declare
  v_rows int;
  v_ids uuid[];
  v_sorted uuid[];
  v_more uuid[];
  v_cursor record;
begin
  perform tests.as_owner();
  select count(*) into v_rows from posts;
  if v_rows <> 25 then
    raise exception 'expected 25 posts before paging, found %', v_rows;
  end if;
  perform tests.as_user('c0c00000-0000-4000-8000-00000000000c');
  perform create_post(auth.uid(), 'painting:sea');

  perform tests.as_anon();
  select array_agg(id) into v_ids from feed();
  select array_agg(id order by created_at desc, id desc) into v_sorted from feed();
  if v_ids is distinct from v_sorted then
    raise exception 'the feed is not newest first';
  end if;
  if coalesce(array_length(v_ids, 1), 0) <> 20 then
    raise exception 'page 1 had % rows', coalesce(array_length(v_ids, 1), 0);
  end if;

  select created_at, id into v_cursor from feed() where id = v_sorted[20];
  select array_agg(id) into v_more
  from feed(p_before_created => v_cursor.created_at, p_before_id => v_cursor.id);
  if coalesce(array_length(v_more, 1), 0) <> 6 then
    raise exception 'page 2 had % rows', coalesce(array_length(v_more, 1), 0);
  end if;
  if v_more && v_ids then
    raise exception 'page 2 repeated rows from page 1';
  end if;
  if (select count(distinct x) from unnest(v_ids || v_more) as x) <> 26 then
    raise exception 'pages 1 and 2 did not cover all 26 posts once';
  end if;

  select count(*) into v_rows from feed(p_limit => 0);
  if v_rows <> 1 then
    raise exception 'p_limit 0 returned % rows', v_rows;
  end if;
  select count(*) into v_rows from feed(p_limit => 500);
  if v_rows <> 26 then
    raise exception 'p_limit 500 returned % rows', v_rows;
  end if;
  perform tests.as_owner();
  raise notice 'PASS the keyset pages through every post once';
end $$;

do $$
declare
  v_post uuid;
  v_row record;
begin
  perform tests.as_owner();
  select id into v_post from posts where author = 'a0a00000-0000-4000-8000-00000000000a'
    and code = 'painting:seed';

  perform tests.as_user('c0c00000-0000-4000-8000-00000000000c');
  perform react(auth.uid(), v_post, 'amen');
  perform react(auth.uid(), v_post, 'well_done');
  select * into v_row from feed(p_limit => 50) where id = v_post;
  if v_row.amen <> 0 or v_row.well_done <> 1 or v_row.keep_going <> 0 then
    raise exception 'switching the reaction left counts %/%/%',
      v_row.amen, v_row.well_done, v_row.keep_going;
  end if;
  if v_row.my_reaction is distinct from 'well_done' or v_row.is_mine then
    raise exception 'C saw reaction "%" mine %', v_row.my_reaction, v_row.is_mine;
  end if;

  perform react(auth.uid(), v_post, null);
  select * into v_row from feed(p_limit => 50) where id = v_post;
  if v_row.well_done <> 0 or v_row.my_reaction is not null then
    raise exception 'removing the reaction left % and "%"', v_row.well_done, v_row.my_reaction;
  end if;

  perform tests.expect_error(format('select react(auth.uid(), %L, %L)', v_post, 'love'), 'bad_kind');
  perform tests.as_user('f00d0000-0000-4000-8000-00000000000d');
  perform tests.expect_error(format('select react(auth.uid(), %L, %L)', v_post, 'amen'), 'no_profile');
  perform tests.as_user('c0c00000-0000-4000-8000-00000000000c');
  perform react(auth.uid(), gen_random_uuid(), 'amen');
  perform tests.as_owner();
  raise notice 'PASS one reaction per person, changeable and removable';
end $$;

do $$
declare
  v_post uuid;
  v_rows int;
  v_person record;
begin
  perform tests.as_owner();
  select id into v_post from posts where author = 'a0a00000-0000-4000-8000-00000000000a'
    and code = 'painting:seed';

  perform tests.as_user('c0c00000-0000-4000-8000-00000000000c');
  perform hide_post(auth.uid(), v_post);
  perform hide_post(auth.uid(), v_post);
  select count(*) into v_rows from feed(p_limit => 50) where id = v_post;
  if v_rows <> 0 then
    raise exception 'C still sees the post C hid';
  end if;
  perform tests.as_user('b0b00000-0000-4000-8000-00000000000b');
  select count(*) into v_rows from feed(p_limit => 50) where id = v_post;
  if v_rows <> 1 then
    raise exception 'B lost a post C hid';
  end if;
  perform tests.as_anon();
  select count(*) into v_rows from feed(p_limit => 50) where id = v_post;
  if v_rows <> 1 then
    raise exception 'a hide by one member removed the post for anon';
  end if;

  perform tests.as_user('c0c00000-0000-4000-8000-00000000000c');
  perform hide_person(auth.uid(), 'b0b00000-0000-4000-8000-00000000000b');
  select count(*) into v_rows from feed(p_limit => 50)
  where author = 'b0b00000-0000-4000-8000-00000000000b';
  if v_rows <> 0 then
    raise exception 'C still sees % of B''s posts', v_rows;
  end if;
  select count(*) into v_rows from hidden_people();
  if v_rows <> 1 then
    raise exception 'hidden_people returned % rows', v_rows;
  end if;
  select * into v_person from hidden_people();
  if v_person.id is distinct from 'b0b00000-0000-4000-8000-00000000000b'
     or v_person.name is distinct from 'Bob' or v_person.avatar is distinct from 2 then
    raise exception 'hidden_people returned % "%" %', v_person.id, v_person.name, v_person.avatar;
  end if;
  perform tests.as_user('b0b00000-0000-4000-8000-00000000000b');
  select count(*) into v_rows from feed(p_limit => 50)
  where author = 'b0b00000-0000-4000-8000-00000000000b';
  if v_rows <> 24 then
    raise exception 'B sees % of his own posts', v_rows;
  end if;
  perform tests.as_anon();
  select count(*) into v_rows from feed(p_limit => 50)
  where author = 'b0b00000-0000-4000-8000-00000000000b';
  if v_rows <> 24 then
    raise exception 'a hide by one member removed % of B''s posts for anon', 24 - v_rows;
  end if;

  perform tests.as_user('c0c00000-0000-4000-8000-00000000000c');
  perform unhide_person(auth.uid(), 'b0b00000-0000-4000-8000-00000000000b');
  select count(*) into v_rows from feed(p_limit => 50)
  where author = 'b0b00000-0000-4000-8000-00000000000b';
  if v_rows <> 24 then
    raise exception 'B''s posts did not come back: % visible', v_rows;
  end if;
  select count(*) into v_rows from hidden_people();
  if v_rows <> 0 then
    raise exception 'hidden_people still lists % people', v_rows;
  end if;
  perform tests.expect_error(
    $q$select hide_person(auth.uid(), 'c0c00000-0000-4000-8000-00000000000c')$q$, 'not_allowed');
  perform tests.as_owner();
  raise notice 'PASS hides only affect the person who hides';
end $$;

do $$
declare
  v_post uuid;
begin
  perform tests.as_owner();
  select id into v_post from posts where author = 'a0a00000-0000-4000-8000-00000000000a'
    and code = 'painting:seed';

  -- A caller with no profile cannot hide: the app maps 42501 to a lost
  -- session, so the menu that is only shown to members never pretends (R33).
  perform tests.as_user('f00d0000-0000-4000-8000-00000000000d');
  perform tests.expect_error_state(format('select hide_post(auth.uid(), %L)', v_post), '42501');
  perform tests.expect_error_state(
    $q$select hide_person(auth.uid(), 'b0b00000-0000-4000-8000-00000000000b')$q$, '42501');

  -- A target that is already gone is not an error.
  perform tests.as_user('c0c00000-0000-4000-8000-00000000000c');
  perform hide_post(auth.uid(), gen_random_uuid());
  perform hide_person(auth.uid(), gen_random_uuid());

  perform tests.as_owner();
  raise notice 'PASS hides need a caller profile and ignore a gone target';
end $$;

do $$
declare
  v_post uuid;
  v_rows int;
begin
  perform tests.as_owner();
  select id into v_post from posts where author = 'c0c00000-0000-4000-8000-00000000000c';
  update posts set hidden_by_admin = true where id = v_post;

  perform tests.as_anon();
  select count(*) into v_rows from feed(p_limit => 50) where id = v_post;
  if v_rows <> 0 then
    raise exception 'anon still sees an admin hidden post';
  end if;
  perform tests.as_user('c0c00000-0000-4000-8000-00000000000c');
  select count(*) into v_rows from feed(p_limit => 50) where id = v_post;
  if v_rows <> 0 then
    raise exception 'the author still sees an admin hidden post';
  end if;

  perform tests.as_owner();
  update posts set hidden_by_admin = false where id = v_post;
  raise notice 'PASS admin hidden posts are gone for everyone';
end $$;

do $$
declare
  v_post uuid;
  v_rows int;
begin
  perform tests.as_owner();
  select id into v_post from posts where author = 'a0a00000-0000-4000-8000-00000000000a'
    and code = 'painting:seed';
  perform tests.as_user('c0c00000-0000-4000-8000-00000000000c');
  perform react(auth.uid(), v_post, 'amen');
  perform tests.as_owner();
  select count(*) into v_rows from reactions where post = v_post;
  if v_rows <> 1 then
    raise exception 'expected 1 reaction, found %', v_rows;
  end if;

  perform tests.as_user('b0b00000-0000-4000-8000-00000000000b');
  perform tests.expect_error(format('select delete_post(auth.uid(), %L)', v_post), 'not_allowed');
  if not exists (select 1 from feed(p_limit => 50) where id = v_post) then
    raise exception 'a refused delete removed the post';
  end if;

  perform tests.as_user('a0a00000-0000-4000-8000-00000000000a');
  perform delete_post(auth.uid(), v_post);
  perform tests.as_owner();
  if exists (select 1 from posts where id = v_post) then
    raise exception 'the post survived its delete';
  end if;
  select count(*) into v_rows from reactions where post = v_post;
  if v_rows <> 0 then
    raise exception '% reactions survived the post', v_rows;
  end if;
  raise notice 'PASS only the author deletes a post, and its reactions go with it';
end $$;

do $$
declare
  v_post uuid;
  v_c_post uuid;
  v_b_posts int;
  v_c_posts int;
  v_rows int;
begin
  perform tests.as_owner();
  select id into v_c_post from posts where author = 'c0c00000-0000-4000-8000-00000000000c';
  select count(*) into v_b_posts from posts where author = 'b0b00000-0000-4000-8000-00000000000b';
  select count(*) into v_c_posts from posts where author = 'c0c00000-0000-4000-8000-00000000000c';

  perform tests.as_user('a0a00000-0000-4000-8000-00000000000a');
  select create_post(auth.uid(), 'painting:seed') into v_post;
  perform react(auth.uid(), v_c_post, 'amen');
  perform hide_post(auth.uid(), v_c_post);
  perform hide_person(auth.uid(), 'b0b00000-0000-4000-8000-00000000000b');
  perform delete_account(auth.uid());
  perform tests.as_owner();

  if exists (select 1 from auth.users where id = 'a0a00000-0000-4000-8000-00000000000a') then
    raise exception 'the user row survived';
  end if;
  if exists (select 1 from profiles where id = 'a0a00000-0000-4000-8000-00000000000a') then
    raise exception 'the profile survived';
  end if;
  if exists (select 1 from posts where author = 'a0a00000-0000-4000-8000-00000000000a') then
    raise exception 'a post survived';
  end if;
  if exists (select 1 from reactions where member = 'a0a00000-0000-4000-8000-00000000000a') then
    raise exception 'a reaction survived';
  end if;
  if exists (select 1 from post_hides where member = 'a0a00000-0000-4000-8000-00000000000a') then
    raise exception 'a post hide survived';
  end if;
  if exists (select 1 from person_hides
             where member = 'a0a00000-0000-4000-8000-00000000000a'
                or hidden = 'a0a00000-0000-4000-8000-00000000000a') then
    raise exception 'a person hide survived';
  end if;

  if (select count(*) from posts where author = 'b0b00000-0000-4000-8000-00000000000b')
     <> v_b_posts then
    raise exception 'B''s posts changed';
  end if;
  if (select count(*) from posts where author = 'c0c00000-0000-4000-8000-00000000000c')
     <> v_c_posts then
    raise exception 'C''s posts changed';
  end if;
  select count(*) into v_rows from reactions where post = v_c_post;
  if v_rows <> 0 then
    raise exception '% reactions stayed on C''s post', v_rows;
  end if;
  raise notice 'PASS deleting the account takes its rows and leaves others alone';
end $$;

do $$
begin
  perform tests.as_anon();
  perform tests.expect_error('select * from posts', 'permission denied');
  perform tests.expect_error('select * from reactions', 'permission denied');
  perform tests.expect_error('select * from post_hides', 'permission denied');
  perform tests.expect_error('select * from person_hides', 'permission denied');
  perform tests.as_user('c0c00000-0000-4000-8000-00000000000c');
  perform tests.expect_error('select * from posts', 'permission denied');
  perform tests.expect_error('select * from reactions', 'permission denied');
  perform tests.expect_error('select * from post_hides', 'permission denied');
  perform tests.expect_error('select * from person_hides', 'permission denied');
  perform tests.expect_error(
    $q$insert into posts (author, code) values ('c0c00000-0000-4000-8000-00000000000c', 'painting:seed')$q$,
    'permission denied');
  perform tests.as_owner();
  raise notice 'PASS direct table access is denied';
end $$;

do $$
declare
  v_me uuid;
  v_other uuid;
  v_post uuid;
  v_before bigint[];
  v_after bigint[];
begin
  perform tests.as_owner();
  select id into v_me from profiles order by id limit 1;
  select id into v_other from profiles where id <> v_me order by id limit 1;
  select id into v_post from posts limit 1;
  v_before := array[
    (select count(*) from auth.users), (select count(*) from profiles),
    (select count(*) from posts), (select count(*) from reactions),
    (select count(*) from post_hides), (select count(*) from person_hides),
    (select count(*) from posts where hidden_by_admin)];

  -- A request started for another account (a stale token swap) does nothing.
  perform tests.as_user(v_me);
  perform tests.expect_error(format('select set_profile(%L, %L, 1)', v_other, 'Someone Else'), 'wrong_account');
  perform tests.expect_error(format('select create_post(%L, %L)', v_other, 'painting:hills'), 'wrong_account');
  perform tests.expect_error(format('select delete_post(%L, %L)', v_other, v_post), 'wrong_account');
  perform tests.expect_error(format('select react(%L, %L, %L)', v_other, v_post, 'amen'), 'wrong_account');
  perform tests.expect_error(format('select hide_post(%L, %L)', v_other, v_post), 'wrong_account');
  perform tests.expect_error(format('select hide_person(%L, %L)', v_other, v_other), 'wrong_account');
  perform tests.expect_error(format('select unhide_person(%L, %L)', v_other, v_other), 'wrong_account');
  perform tests.expect_error(format('select delete_account(%L)', v_other), 'wrong_account');
  perform tests.expect_error(format('select admin_set_hidden(%L, %L, true)', v_other, v_post), 'wrong_account');
  perform tests.expect_error(format('select admin_delete_post(%L, %L)', v_other, v_post), 'wrong_account');
  perform tests.expect_error(format('select admin_reset_name(%L, %L, false)', v_other, v_other), 'wrong_account');
  perform tests.expect_error(format('select delete_account(%L)', null), 'wrong_account');

  perform tests.as_owner();
  v_after := array[
    (select count(*) from auth.users), (select count(*) from profiles),
    (select count(*) from posts), (select count(*) from reactions),
    (select count(*) from post_hides), (select count(*) from person_hides),
    (select count(*) from posts where hidden_by_admin)];
  if v_after is distinct from v_before then
    raise exception 'a wrong-account call changed rows: % -> %', v_before, v_after;
  end if;
  raise notice 'PASS every change refuses a request started for another account';
end $$;
