-- The admin console. Every read and write is an RPC; an admin never touches the tables.
create function public.admin_posts(
  p_sort text default 'newest',
  p_offset int default 0,
  p_limit int default 50
)
returns table(id uuid, author uuid, author_name text, code text, created_at timestamptz,
  hidden_by_admin bool, hidden_by int, author_name_locked bool)
language plpgsql stable security definer set search_path = public as $$
begin
  if not exists (select 1 from profiles p where p.id = auth.uid() and p.is_admin) then
    raise exception 'not_allowed';
  end if;

  if p_sort is null or p_sort not in ('newest', 'most_hidden') then
    raise exception 'bad_sort';
  end if;

  -- An admin sees admin-hidden posts too. hidden_by counts a person once whether they hid
  -- this post, its author, or both.
  return query
  select p.id, p.author, pr.name, p.code, p.created_at, p.hidden_by_admin, h.n::int,
    pr.name_locked
  from posts p
  join profiles pr on pr.id = p.author
  cross join lateral (
    select count(*) as n
    from (
      select hh.member from post_hides hh where hh.post = p.id
      union
      select ph.member from person_hides ph where ph.hidden = p.author
    ) hiders
  ) h
  order by case p_sort when 'most_hidden' then h.n end desc nulls last,
    p.created_at desc, p.id desc
  offset p_offset
  limit p_limit;
end;
$$;

create function public.admin_set_hidden(p_as uuid, p_post uuid, p_hidden bool) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.caller_is(p_as);
  if not exists (select 1 from profiles p where p.id = auth.uid() and p.is_admin) then
    raise exception 'not_allowed';
  end if;

  update posts p set hidden_by_admin = p_hidden where p.id = p_post;
end;
$$;

create function public.admin_delete_post(p_as uuid, p_post uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.caller_is(p_as);
  if not exists (select 1 from profiles p where p.id = auth.uid() and p.is_admin) then
    raise exception 'not_allowed';
  end if;

  -- Reactions and hides follow by cascade.
  delete from posts p where p.id = p_post;
end;
$$;

create function public.admin_reset_name(p_as uuid, p_user uuid, p_lock bool) returns text
language plpgsql security definer set search_path = public as $$
declare
  v_name text := 'Reader ' || lpad((floor(random() * 10000))::int::text, 4, '0');
begin
  perform public.caller_is(p_as);
  if not exists (select 1 from profiles p where p.id = auth.uid() and p.is_admin) then
    raise exception 'not_allowed';
  end if;

  -- Lock first: a set_profile that arrives during the reset must wait, and must then read
  -- the lock or the cleared cooldown this transaction wrote.
  perform 1 from profiles p where p.id = p_user for update;

  if p_lock then
    update profiles p set name = v_name, name_locked = true where p.id = p_user;
  else
    update profiles p set name = v_name, name_changed_at = null where p.id = p_user;
  end if;

  return v_name;
end;
$$;

revoke execute on function public.admin_posts(text, int, int) from public, anon, authenticated;
revoke execute on function public.admin_set_hidden(uuid, uuid, bool) from public, anon, authenticated;
revoke execute on function public.admin_delete_post(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.admin_reset_name(uuid, uuid, bool) from public, anon, authenticated;

grant execute on function public.admin_posts(text, int, int) to authenticated;
grant execute on function public.admin_set_hidden(uuid, uuid, bool) to authenticated;
grant execute on function public.admin_delete_post(uuid, uuid) to authenticated;
grant execute on function public.admin_reset_name(uuid, uuid, bool) to authenticated;
