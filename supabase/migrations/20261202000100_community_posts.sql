-- Community posts, reactions and hides. Clients never touch the tables; every read and write is an RPC.
create table public.posts (
  id uuid primary key default gen_random_uuid(),
  author uuid not null references public.profiles(id) on delete cascade,
  code text not null,
  created_at timestamptz not null default now(),
  hidden_by_admin boolean not null default false,
  unique (author, code)
);

create index posts_created_idx on public.posts (created_at desc, id desc);

create table public.reactions (
  post uuid references public.posts(id) on delete cascade,
  member uuid references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('amen', 'well_done', 'keep_going')),
  primary key (post, member)
);

create table public.post_hides (
  member uuid references public.profiles(id) on delete cascade,
  post uuid references public.posts(id) on delete cascade,
  created_at timestamptz default now(),
  primary key (member, post)
);

create table public.person_hides (
  member uuid references public.profiles(id) on delete cascade,
  hidden uuid references public.profiles(id) on delete cascade,
  created_at timestamptz default now(),
  primary key (member, hidden),
  check (member <> hidden)
);

alter table public.posts enable row level security;
alter table public.reactions enable row level security;
alter table public.post_hides enable row level security;
alter table public.person_hides enable row level security;

revoke all on public.posts, public.reactions, public.post_hides, public.person_hides
  from anon, authenticated;

-- The only codes a post may carry. Later versions edit this list alone.
create function public.allowed_code(p_code text) returns boolean
language sql immutable as $$
  select p_code in (
    'painting:seed', 'painting:sea', 'painting:valley', 'painting:lamp',
    'painting:morning', 'painting:city', 'painting:tree', 'painting:well',
    'painting:vine', 'painting:eagle', 'painting:hills', 'painting:sparrow',
    'set:peace', 'set:light', 'set:rivers', 'set:wings',
    'goal-days:1', 'goal-days:7', 'goal-days:30', 'goal-days:100', 'goal-days:365',
    'hours:10', 'hours:50', 'hours:100'
  )
$$;

create function public.feed(
  p_before_created timestamptz default null,
  p_before_id uuid default null,
  p_limit int default 20
)
returns table(id uuid, author uuid, author_name text, author_avatar int, code text,
  created_at timestamptz, amen int, well_done int, keep_going int, my_reaction text,
  is_mine bool)
language sql stable security definer set search_path = public as $$
  select
    p.id, p.author, pr.name, pr.avatar::int, p.code, p.created_at,
    (select count(*) from reactions r where r.post = p.id and r.kind = 'amen')::int,
    (select count(*) from reactions r where r.post = p.id and r.kind = 'well_done')::int,
    (select count(*) from reactions r where r.post = p.id and r.kind = 'keep_going')::int,
    (select r.kind from reactions r where r.post = p.id and r.member = auth.uid()),
    coalesce(p.author = auth.uid(), false)
  from posts p
  join profiles pr on pr.id = p.author
  where not p.hidden_by_admin
    and not exists (select 1 from post_hides h where h.member = auth.uid() and h.post = p.id)
    and not exists (select 1 from person_hides ph where ph.member = auth.uid() and ph.hidden = p.author)
    and (p_before_created is null or p_before_id is null
         or (p.created_at, p.id) < (p_before_created, p_before_id))
  order by p.created_at desc, p.id desc
  limit least(greatest(coalesce(p_limit, 20), 1), 50)
$$;

create function public.my_post_codes() returns setof text
language sql stable security definer set search_path = public as $$
  select p.code from posts p where p.author = auth.uid()
$$;

create function public.create_post(p_as uuid, p_code text) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
begin
  perform public.caller_is(p_as);
  if v_uid is null then
    raise exception 'not_signed_in';
  end if;

  if not exists (select 1 from profiles p where p.id = v_uid) then
    raise exception 'no_profile';
  end if;

  if p_code is null or not public.allowed_code(p_code) then
    raise exception 'unknown_code';
  end if;

  -- unique (author, code) is the only guard, so a repeat post can never surface a raw 23505.
  insert into posts (author, code) values (v_uid, p_code)
  on conflict (author, code) do nothing
  returning id into v_id;

  if v_id is null then
    raise exception 'already_posted';
  end if;
  return v_id;
end;
$$;

create function public.delete_post(p_as uuid, p_post uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
begin
  perform public.caller_is(p_as);
  if v_uid is null then
    raise exception 'not_signed_in';
  end if;

  delete from posts p where p.id = p_post and p.author = v_uid;
  if not found then
    raise exception 'not_allowed';
  end if;
end;
$$;

create function public.react(p_as uuid, p_post uuid, p_kind text) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
begin
  perform public.caller_is(p_as);
  if v_uid is null then
    raise exception 'not_signed_in';
  end if;

  if not exists (select 1 from profiles p where p.id = v_uid) then
    raise exception 'no_profile';
  end if;

  if p_kind is not null and p_kind not in ('amen', 'well_done', 'keep_going') then
    raise exception 'bad_kind';
  end if;

  -- A post deleted a moment ago is not an error. FOR KEY SHARE makes a concurrent delete
  -- wait for this transaction, so the write below cannot lose its parent row.
  perform 1 from posts p where p.id = p_post for key share;
  if not found then
    return;
  end if;

  begin
    if p_kind is null then
      delete from reactions r where r.post = p_post and r.member = v_uid;
    else
      insert into reactions (post, member, kind) values (p_post, v_uid, p_kind)
      on conflict (post, member) do update set kind = excluded.kind;
    end if;
  exception when foreign_key_violation then
    -- A parent row was deleted concurrently; the account or post is gone either way.
    return;
  end;
end;
$$;

create function public.hide_post(p_as uuid, p_post uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
begin
  perform public.caller_is(p_as);
  if v_uid is null then
    raise exception 'not_signed_in';
  end if;

  -- A caller with no profile cannot hide anything. The code is the SQLSTATE
  -- the app maps to signedOut, so a vanished profile ends the session rather
  -- than pretending the hide worked (R33). The lock waits for a concurrent
  -- deletion of the caller, so the hide cannot outlive its member (R33a).
  perform 1 from profiles p where p.id = v_uid for key share;
  if not found then
    raise exception 'profile_required' using errcode = 'insufficient_privilege';
  end if;

  perform 1 from posts p where p.id = p_post for key share;
  if not found then
    return;
  end if;

  begin
    insert into post_hides (member, post) values (v_uid, p_post)
    on conflict (member, post) do nothing;
  exception when foreign_key_violation then
    return;
  end;
end;
$$;

create function public.hide_person(p_as uuid, p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
begin
  perform public.caller_is(p_as);
  if v_uid is null then
    raise exception 'not_signed_in';
  end if;

  -- The caller's own profile is locked as well, like the target below (R33a).
  perform 1 from profiles p where p.id = v_uid for key share;
  if not found then
    raise exception 'profile_required' using errcode = 'insufficient_privilege';
  end if;

  if p_user = v_uid then
    raise exception 'not_allowed';
  end if;

  -- A target that is already gone returns silently; only the caller's own
  -- missing profile is an error (R33).
  perform 1 from profiles p where p.id = p_user for key share;
  if not found then
    return;
  end if;

  begin
    insert into person_hides (member, hidden) values (v_uid, p_user)
    on conflict (member, hidden) do nothing;
  exception when foreign_key_violation then
    return;
  end;
end;
$$;

create function public.unhide_person(p_as uuid, p_user uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
begin
  perform public.caller_is(p_as);
  if v_uid is null then
    raise exception 'not_signed_in';
  end if;

  delete from person_hides ph where ph.member = v_uid and ph.hidden = p_user;
end;
$$;

create function public.hidden_people()
returns table(id uuid, name text, avatar int)
language sql stable security definer set search_path = public as $$
  select ph.hidden, p.name, p.avatar::int
  from person_hides ph
  join profiles p on p.id = ph.hidden
  where ph.member = auth.uid()
  order by ph.created_at desc
$$;

create function public.delete_account(p_as uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
begin
  perform public.caller_is(p_as);
  if v_uid is null then
    raise exception 'not_signed_in';
  end if;

  -- The profile, posts, reactions and hides follow this row by cascade.
  delete from auth.users u where u.id = v_uid;
end;
$$;

revoke execute on function public.allowed_code(text) from public, anon, authenticated;
revoke execute on function public.feed(timestamptz, uuid, int) from public, anon, authenticated;
revoke execute on function public.my_post_codes() from public, anon, authenticated;
revoke execute on function public.create_post(uuid, text) from public, anon, authenticated;
revoke execute on function public.delete_post(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.react(uuid, uuid, text) from public, anon, authenticated;
revoke execute on function public.hide_post(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.hide_person(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.unhide_person(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.hidden_people() from public, anon, authenticated;
revoke execute on function public.delete_account(uuid) from public, anon, authenticated;

grant execute on function public.feed(timestamptz, uuid, int) to anon, authenticated;
grant execute on function public.my_post_codes() to authenticated;
grant execute on function public.create_post(uuid, text) to authenticated;
grant execute on function public.delete_post(uuid, uuid) to authenticated;
grant execute on function public.react(uuid, uuid, text) to authenticated;
grant execute on function public.hide_post(uuid, uuid) to authenticated;
grant execute on function public.hide_person(uuid, uuid) to authenticated;
grant execute on function public.unhide_person(uuid, uuid) to authenticated;
grant execute on function public.hidden_people() to authenticated;
grant execute on function public.delete_account(uuid) to authenticated;
