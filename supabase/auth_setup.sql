create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  user_full_name text := coalesce(nullif(btrim(new.raw_user_meta_data ->> 'full_name'), ''), '');
  user_station_name text := coalesce(nullif(btrim(new.raw_user_meta_data ->> 'station_name'), ''), 'My Station');
  v_workspace_id uuid;
begin
  perform pg_advisory_xact_lock(hashtext('workspace:' || new.id::text));

  insert into public.profiles (id, email, full_name, station_name, role)
  values (new.id, coalesce(new.email, ''), user_full_name, user_station_name, 'owner')
  on conflict (id) do update
    set email = excluded.email,
        full_name = case when excluded.full_name <> '' then excluded.full_name else public.profiles.full_name end,
        station_name = case when excluded.station_name <> '' then excluded.station_name else public.profiles.station_name end;

  select w.id into v_workspace_id
  from public.workspaces w
  where w.owner_user_id = new.id
  order by w.created_at asc
  limit 1;

  if v_workspace_id is null then
    insert into public.workspaces (
      owner_user_id,
      station_name,
      station_location,
      omc_brand,
      manager_name,
      currency_symbol
    )
    values (
      new.id,
      user_station_name,
      '',
      'Onyxma Energy',
      user_full_name,
      '¢'
    )
    returning id into v_workspace_id;
  end if;

  insert into public.workspace_members (workspace_id, user_id, role)
  values (v_workspace_id, new.id, 'owner')
  on conflict (workspace_id, user_id) do nothing;

  insert into public.report_format_settings (workspace_id, settings)
  values (v_workspace_id, '{}'::jsonb)
  on conflict (workspace_id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_auth_user();
