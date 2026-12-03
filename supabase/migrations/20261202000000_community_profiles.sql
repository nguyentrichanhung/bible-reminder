-- Community profiles. Clients never touch the tables; every write goes through set_profile.
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null,
  avatar smallint not null check (avatar between 0 and 7),
  is_admin boolean not null default false,
  name_changed_at timestamptz,
  name_locked boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.banned_terms (
  term text primary key
);

alter table public.profiles enable row level security;
alter table public.banned_terms enable row level security;

revoke all on public.profiles, public.banned_terms from anon, authenticated;

insert into public.banned_terms (term) values
  ('asshole'), ('bastard'), ('bitch'), ('bitches'), ('blowjob'), ('bollocks'),
  ('bullshit'), ('chink'), ('cunt'), ('cunts'), ('dickhead'), ('dipshit'),
  ('douche'), ('douchebag'), ('dumbass'), ('dyke'), ('fag'), ('faggot'),
  ('faggots'), ('fuck'), ('fucker'), ('fucking'), ('jackass'), ('kike'),
  ('motherfucker'), ('nigga'), ('nigger'), ('niggers'), ('piss'), ('pussy'),
  ('retard'), ('retarded'), ('shit'), ('shitty'), ('skank'), ('slut'),
  ('spic'), ('tranny'), ('twat'), ('wanker'), ('wetback'), ('whore');

create function public.ping() returns int
language sql stable as $$ select 1 $$;

create function public.my_profile()
returns table(id uuid, name text, avatar int, is_admin bool, name_locked bool, name_changed_at timestamptz)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, p.avatar::int, p.is_admin, p.name_locked, p.name_changed_at
  from profiles p
  where p.id = auth.uid()
$$;

create function public.trim_profile_name(p_name text) returns text
language sql immutable as $$
  select regexp_replace(p_name, '^[[:space:]\u0085\u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]+|[[:space:]\u0085\u00a0\u1680\u2000-\u200a\u2028\u2029\u202f\u205f\u3000\ufeff]+$', '', 'g')
$$;

-- Every change names the account the app started it for. A request that
-- reaches the server under another session's token does nothing.
create function public.caller_is(p_as uuid) returns void
language plpgsql stable as $$
begin
  if auth.uid() is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;
  if p_as is distinct from auth.uid() then
    raise exception using errcode = 'P0001', message = 'wrong_account';
  end if;
end;
$$;

create function public.set_profile(p_as uuid, p_name text, p_avatar int)
returns table(id uuid, name text, avatar int, is_admin bool, name_locked bool, name_changed_at timestamptz)
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_name text := public.trim_profile_name(p_name);
  v_norm text;
  v_old profiles;
  v_allowed timestamptz;
begin
  perform public.caller_is(p_as);
  if v_uid is null then
    raise exception using errcode = 'P0001', message = 'not_signed_in';
  end if;

  if p_avatar is null or p_avatar < 0 or p_avatar > 7 then
    raise exception using errcode = 'P0001', message = 'bad_avatar';
  end if;

  if v_name is null or char_length(v_name) < 2 or char_length(v_name) > 24 then
    raise exception using errcode = 'P0001', message = 'name_length';
  end if;

  -- Lock first: the lock flag and the cooldown must come from the committed row.
  select * into v_old from profiles p where p.id = v_uid for update;

  if found and v_old.name = v_name then
    update profiles p set avatar = p_avatar::smallint where p.id = v_uid;
  else
    -- Leet spellings fall out before the a-z filter, so the term check sees only letters.
    v_norm := regexp_replace(translate(lower(v_name), '013457@$', 'oieastas'), '[^a-z]', '', 'g');
    if exists (select 1 from banned_terms t where position(t.term in v_norm) > 0) then
      raise exception using errcode = 'P0001', message = 'name_not_allowed';
    end if;

    if found then
      if v_old.name_locked then
        raise exception using errcode = 'P0001', message = 'name_locked';
      end if;
      v_allowed := v_old.name_changed_at + interval '30 days';
      if v_old.name_changed_at is not null and v_allowed > now() then
        raise exception using errcode = 'P0001',
          message = 'name_too_soon:' || to_char(v_allowed at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"');
      end if;
      update profiles p
      set name = v_name, avatar = p_avatar::smallint, name_changed_at = now()
      where p.id = v_uid;
    else
      insert into profiles (id, name, avatar, name_changed_at)
      values (v_uid, v_name, p_avatar::smallint, now());
    end if;
  end if;

  return query
    select p.id, p.name, p.avatar::int, p.is_admin, p.name_locked, p.name_changed_at
    from profiles p
    where p.id = v_uid;
end;
$$;

revoke execute on function public.trim_profile_name(text) from public, anon, authenticated;
revoke execute on function public.caller_is(uuid) from public, anon, authenticated;
revoke execute on function public.ping() from public;
revoke execute on function public.my_profile() from public;
revoke execute on function public.set_profile(uuid, text, int) from public;
revoke execute on function public.my_profile() from anon;
revoke execute on function public.set_profile(uuid, text, int) from anon;

grant execute on function public.ping() to anon, authenticated;
grant execute on function public.my_profile() to authenticated;
grant execute on function public.set_profile(uuid, text, int) to authenticated;
