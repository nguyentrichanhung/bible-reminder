-- Test helpers shared by every *_test.sql file.
create schema tests;
grant usage on schema tests to public;

create function tests.as_owner() returns void
language plpgsql as $$
begin
  perform set_config('role', 'none', true);
  perform set_config('request.jwt.claims', '{}', true);
end $$;

create function tests.as_anon() returns void
language plpgsql as $$
begin
  perform tests.as_owner();
  perform set_config('role', 'anon', true);
end $$;

create function tests.as_user(p_uid uuid) returns void
language plpgsql as $$
begin
  perform tests.as_owner();
  perform set_config('request.jwt.claims', json_build_object('sub', p_uid)::text, true);
  perform set_config('role', 'authenticated', true);
end $$;

create function tests.expect_error_state(p_sql text, p_state text) returns void
language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if sqlstate = p_state then
      return;
    end if;
    raise exception 'expected SQLSTATE %, got % (%)', p_state, sqlstate, sqlerrm;
  end;
  raise exception 'expected SQLSTATE %, but "%" succeeded', p_state, p_sql;
end $$;

create function tests.expect_error(p_sql text, p_code text) returns void
language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if starts_with(sqlerrm, p_code) then
      return;
    end if;
    raise exception 'expected error starting with "%", got "%"', p_code, sqlerrm;
  end;
  raise exception 'expected error starting with "%", but "%" succeeded', p_code, p_sql;
end $$;
