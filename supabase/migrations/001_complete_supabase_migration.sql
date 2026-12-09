-- =====================================================================
-- OMC DAY CLOSING MANAGER / FORECOURT PRO
-- Complete Idempotent Production Supabase Migration
-- Safe to execute on new or existing projects (preserves existing data).
-- =====================================================================

-- 1. PROFILES TABLE
create table if not exists public.profiles (
  id uuid references auth.users on delete cascade primary key,
  email text not null,
  full_name text not null default '',
  station_name text not null default '',
  role text not null default 'owner',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles
  add column if not exists station_name text not null default '',
  add column if not exists updated_at timestamptz not null default now();

-- 2. WORKSPACES TABLE
create table if not exists public.workspaces (
  id uuid default gen_random_uuid() primary key,
  owner_user_id uuid references auth.users on delete cascade not null,
  station_name text not null,
  station_location text not null default '',
  omc_brand text not null default 'Onyxma Energy',
  manager_name text not null default '',
  currency_symbol text not null default '¢',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists workspaces_owner_user_idx
  on public.workspaces (owner_user_id, created_at asc);

-- 3. WORKSPACE MEMBERS TABLE (RBAC & Authorized Workspace Membership)
create table if not exists public.workspace_members (
  id uuid default gen_random_uuid() primary key,
  workspace_id uuid references public.workspaces on delete cascade not null,
  user_id uuid references auth.users on delete cascade not null,
  role text not null default 'owner' check (role in ('owner', 'admin', 'manager', 'staff')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint workspace_members_workspace_user_uidx unique (workspace_id, user_id)
);

create index if not exists workspace_members_user_id_idx
  on public.workspace_members (user_id);

create index if not exists workspace_members_workspace_id_idx
  on public.workspace_members (workspace_id);

-- Backfill owner membership for any existing workspaces without deleting data
insert into public.workspace_members (workspace_id, user_id, role)
select w.id, w.owner_user_id, 'owner'
from public.workspaces w
on conflict (workspace_id, user_id) do nothing;

-- 4. PRODUCTS TABLE
create table if not exists public.products (
  id uuid default gen_random_uuid() primary key,
  workspace_id uuid references public.workspaces on delete cascade not null,
  code text not null,
  name text not null,
  full_name text not null,
  color text not null default '#10b981',
  badge_bg text not null default 'bg-emerald-500/15',
  badge_text text not null default 'text-emerald-400',
  border_col text not null default 'border-emerald-500/30',
  display_order integer not null default 1,
  is_active boolean not null default true,
  unit_price numeric not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.products
  add column if not exists unit_price numeric not null default 0,
  add column if not exists updated_at timestamptz not null default now();

create unique index if not exists products_workspace_code_uidx
  on public.products (workspace_id, code);

create index if not exists products_workspace_order_idx
  on public.products (workspace_id, display_order asc);

-- 5. PUMPS TABLE
create table if not exists public.pumps (
  id uuid default gen_random_uuid() primary key,
  workspace_id uuid references public.workspaces on delete cascade not null,
  product_id uuid references public.products on delete cascade not null,
  product_code text not null,
  label text not null,
  display_order integer not null default 1,
  is_active boolean not null default true,
  default_capacity numeric not null default 100000,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.pumps
  add column if not exists updated_at timestamptz not null default now();

create index if not exists pumps_workspace_order_idx
  on public.pumps (workspace_id, display_order asc);

create index if not exists pumps_product_id_idx
  on public.pumps (product_id);

-- 6. REPORTS TABLE (Daily Station Reports)
create table if not exists public.reports (
  id uuid default gen_random_uuid() primary key,
  workspace_id uuid references public.workspaces on delete cascade not null,
  report_date date not null,
  station_name_snapshot text not null,
  status text not null default 'Draft',
  notes text,
  sent_at timestamptz,
  sent_by text,
  sent_via text,
  shift_type text not null default 'Evening Report',
  product_prices jsonb not null default '{}'::jsonb,
  hubtel_account text not null default '',
  hubtel_dashboard_amount numeric,
  hubtel_banking_with_hubtel numeric,
  total_sales_ghs numeric not null default 0,
  total_expenses_ghs numeric not null default 0,
  cash_to_bank_or_till numeric not null default 0,
  warnings jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (workspace_id, report_date)
);

alter table public.reports
  add column if not exists shift_type text not null default '',
  add column if not exists product_prices jsonb not null default '{}'::jsonb,
  add column if not exists hubtel_account text not null default '',
  add column if not exists hubtel_dashboard_amount numeric,
  add column if not exists hubtel_banking_with_hubtel numeric,
  add column if not exists total_sales_ghs numeric not null default 0,
  add column if not exists total_expenses_ghs numeric not null default 0,
  add column if not exists cash_to_bank_or_till numeric not null default 0,
  add column if not exists warnings jsonb not null default '[]'::jsonb;

create index if not exists reports_workspace_date_desc_idx
  on public.reports (workspace_id, report_date desc);

-- 7. REPORT PUMP READINGS TABLE
create table if not exists public.report_pump_readings (
  id uuid default gen_random_uuid() primary key,
  report_id uuid references public.reports on delete cascade not null,
  pump_id uuid references public.pumps on delete set null,
  pump_label_snapshot text not null,
  product_code_snapshot text not null,
  product_id_snapshot uuid,
  opening_meter numeric,
  closing_meter numeric,
  litres_sold numeric,
  unit_price_snapshot numeric,
  amount_ghs numeric,
  analogue_meter text,
  candidate_ocr_reading numeric,
  ocr_confidence integer,
  ocr_status text default 'idle',
  ocr_error text,
  ai_vision_reading numeric,
  ai_vision_confidence integer,
  ai_vision_clear boolean,
  ai_vision_meter_type text,
  ai_vision_raw_digits text,
  ai_vision_unclear_reason text,
  is_confirmed boolean default false,
  is_rollover boolean default false,
  rollover_capacity numeric default 100000,
  photo_storage_path text,
  notes text,
  warning text,
  is_idle_or_optional boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.report_pump_readings
  add column if not exists unit_price_snapshot numeric,
  add column if not exists amount_ghs numeric,
  add column if not exists analogue_meter text,
  add column if not exists ocr_error text,
  add column if not exists ai_vision_reading numeric,
  add column if not exists ai_vision_confidence integer,
  add column if not exists ai_vision_clear boolean,
  add column if not exists ai_vision_meter_type text,
  add column if not exists ai_vision_raw_digits text,
  add column if not exists ai_vision_unclear_reason text,
  add column if not exists is_idle_or_optional boolean not null default false;

create index if not exists report_pump_readings_report_id_idx
  on public.report_pump_readings (report_id);

create index if not exists report_pump_readings_pump_id_idx
  on public.report_pump_readings (pump_id);

-- 8. REPORT STOCK ENTRIES TABLE
create table if not exists public.report_stock_entries (
  id uuid default gen_random_uuid() primary key,
  report_id uuid references public.reports on delete cascade not null,
  product_id uuid,
  product_code_snapshot text not null,
  product_name_snapshot text not null,
  tank_label text not null default 'Tank 1',
  opening_stock numeric,
  receipts numeric default 0,
  day_sales numeric default 0,
  physical_closing_stock numeric,
  theoretical_closing_stock numeric,
  variance numeric,
  dip_reading_mm numeric,
  unit_price_snapshot numeric,
  product_sales_ghs numeric,
  photo_storage_path text,
  warning text,
  created_at timestamptz not null default now()
);

alter table public.report_stock_entries
  add column if not exists unit_price_snapshot numeric,
  add column if not exists product_sales_ghs numeric,
  add column if not exists photo_storage_path text;

create index if not exists report_stock_entries_report_id_idx
  on public.report_stock_entries (report_id);

-- 9. REPORT EXPENSES TABLE
create table if not exists public.report_expenses (
  id uuid default gen_random_uuid() primary key,
  report_id uuid references public.reports on delete cascade not null,
  description text not null,
  amount_ghs numeric not null default 0,
  category text not null default 'Other',
  note text,
  created_at timestamptz not null default now()
);

create index if not exists report_expenses_report_id_idx
  on public.report_expenses (report_id);

-- 10. DISCHARGE REPORTS TABLE
create table if not exists public.discharge_reports (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces on delete cascade,
  record_id text not null,
  report_date text not null,
  data jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint discharge_reports_workspace_record_uidx unique (workspace_id, record_id)
);

create index if not exists discharge_reports_workspace_date_idx
  on public.discharge_reports (workspace_id, report_date);

-- 11. PRICE CHANGE REPORTS TABLE
create table if not exists public.price_change_reports (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces on delete cascade,
  record_id text not null,
  report_date text not null,
  data jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint price_change_reports_workspace_record_uidx unique (workspace_id, record_id)
);

create index if not exists price_change_reports_workspace_date_idx
  on public.price_change_reports (workspace_id, report_date);

-- 12. APPLICATION / REPORT FORMAT SETTINGS TABLE
create table if not exists public.report_format_settings (
  workspace_id uuid primary key references public.workspaces on delete cascade,
  settings jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 13. AUDIT EVENTS TABLE
create table if not exists public.audit_events (
  id uuid default gen_random_uuid() primary key,
  workspace_id uuid references public.workspaces on delete cascade not null,
  user_id uuid references auth.users on delete cascade not null,
  record_type text not null,
  record_id uuid,
  action text not null,
  metadata jsonb,
  created_at timestamptz not null default now()
);

create index if not exists audit_events_workspace_created_idx
  on public.audit_events (workspace_id, created_at desc);

-- =====================================================================
-- HELPER FUNCTIONS FOR MEMBERSHIP & UPDATED_AT TIMESTAMPS
-- =====================================================================

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

do $$
declare
  target_table text;
  trigger_name text;
begin
  foreach target_table in array array[
    'profiles',
    'workspaces',
    'workspace_members',
    'products',
    'pumps',
    'reports',
    'discharge_reports',
    'price_change_reports',
    'report_format_settings'
  ] loop
    trigger_name := target_table || '_set_updated_at';
    if not exists (
      select 1
      from pg_trigger t
      join pg_class c on c.oid = t.tgrelid
      join pg_namespace n on n.oid = c.relnamespace
      where n.nspname = 'public' and c.relname = target_table
        and t.tgname = trigger_name and not t.tgisinternal
    ) then
      execute format(
        'create trigger %I before update on public.%I for each row execute function public.set_updated_at()',
        trigger_name,
        target_table
      );
    end if;
  end loop;
end;
$$;

create or replace function public.is_workspace_member(p_workspace_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select auth.uid() is not null and exists (
    select 1
    from public.workspaces w
    where w.id = p_workspace_id
      and (
        w.owner_user_id = auth.uid()
        or exists (
          select 1
          from public.workspace_members wm
          where wm.workspace_id = w.id
            and wm.user_id = auth.uid()
        )
      )
  );
$$;

create or replace function public.is_workspace_admin(p_workspace_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select auth.uid() is not null and exists (
    select 1
    from public.workspaces w
    where w.id = p_workspace_id
      and (
        w.owner_user_id = auth.uid()
        or exists (
          select 1
          from public.workspace_members wm
          where wm.workspace_id = w.id
            and wm.user_id = auth.uid()
            and wm.role in ('owner', 'admin')
        )
      )
  );
$$;

revoke all on function public.is_workspace_member(uuid) from public;
grant execute on function public.is_workspace_member(uuid) to authenticated;
revoke all on function public.is_workspace_admin(uuid) from public;
grant execute on function public.is_workspace_admin(uuid) to authenticated;

-- =====================================================================
-- ROW LEVEL SECURITY (RLS) POLICIES
-- =====================================================================

alter table public.profiles enable row level security;
alter table public.workspaces enable row level security;
alter table public.workspace_members enable row level security;
alter table public.products enable row level security;
alter table public.pumps enable row level security;
alter table public.reports enable row level security;
alter table public.report_pump_readings enable row level security;
alter table public.report_stock_entries enable row level security;
alter table public.report_expenses enable row level security;
alter table public.discharge_reports enable row level security;
alter table public.price_change_reports enable row level security;
alter table public.report_format_settings enable row level security;
alter table public.audit_events enable row level security;

-- Profiles
drop policy if exists "Users can view own profile" on public.profiles;
create policy "Users can view own profile"
  on public.profiles for select
  using (auth.uid() = id);

drop policy if exists "Users can update own profile" on public.profiles;
create policy "Users can update own profile"
  on public.profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id);

drop policy if exists "Users can insert own profile" on public.profiles;
create policy "Users can insert own profile"
  on public.profiles for insert
  with check (auth.uid() = id);

-- Workspaces
drop policy if exists "Users can view own workspaces" on public.workspaces;
create policy "Users can view own workspaces"
  on public.workspaces for select
  using (public.is_workspace_member(id));

drop policy if exists "Users can insert own workspaces" on public.workspaces;
create policy "Users can insert own workspaces"
  on public.workspaces for insert
  with check (auth.uid() = owner_user_id);

drop policy if exists "Users can update own workspaces" on public.workspaces;
create policy "Users can update own workspaces"
  on public.workspaces for update
  using (public.is_workspace_admin(id))
  with check (public.is_workspace_admin(id));

drop policy if exists "Users can delete own workspaces" on public.workspaces;
create policy "Users can delete own workspaces"
  on public.workspaces for delete
  using (auth.uid() = owner_user_id);

-- Workspace Members
drop policy if exists "Members can view workspace memberships" on public.workspace_members;
create policy "Members can view workspace memberships"
  on public.workspace_members for select
  using (user_id = auth.uid() or public.is_workspace_member(workspace_id));

drop policy if exists "Owners can insert workspace memberships" on public.workspace_members;
create policy "Owners can insert workspace memberships"
  on public.workspace_members for insert
  with check (
    public.is_workspace_admin(workspace_id)
    or exists (
      select 1 from public.workspaces w
      where w.id = workspace_id and w.owner_user_id = auth.uid()
    )
  );

drop policy if exists "Owners can update workspace memberships" on public.workspace_members;
create policy "Owners can update workspace memberships"
  on public.workspace_members for update
  using (public.is_workspace_admin(workspace_id))
  with check (public.is_workspace_admin(workspace_id));

drop policy if exists "Owners or members can delete workspace memberships" on public.workspace_members;
create policy "Owners or members can delete workspace memberships"
  on public.workspace_members for delete
  using (user_id = auth.uid() or public.is_workspace_admin(workspace_id));

-- Products
drop policy if exists "Users can manage products in own workspace" on public.products;
create policy "Users can manage products in own workspace"
  on public.products for all
  using (public.is_workspace_member(workspace_id))
  with check (public.is_workspace_member(workspace_id));

-- Pumps
drop policy if exists "Users can manage pumps in own workspace" on public.pumps;
create policy "Users can manage pumps in own workspace"
  on public.pumps for all
  using (public.is_workspace_member(workspace_id))
  with check (public.is_workspace_member(workspace_id));

-- Reports
drop policy if exists "Users can manage reports in own workspace" on public.reports;
create policy "Users can manage reports in own workspace"
  on public.reports for all
  using (public.is_workspace_member(workspace_id))
  with check (public.is_workspace_member(workspace_id));

-- Report Pump Readings
drop policy if exists "Users can manage pump readings in own reports" on public.report_pump_readings;
create policy "Users can manage pump readings in own reports"
  on public.report_pump_readings for all
  using (
    exists (
      select 1 from public.reports r
      where r.id = report_pump_readings.report_id
        and public.is_workspace_member(r.workspace_id)
    )
  )
  with check (
    exists (
      select 1 from public.reports r
      where r.id = report_pump_readings.report_id
        and public.is_workspace_member(r.workspace_id)
    )
  );

-- Report Stock Entries
drop policy if exists "Users can manage stock entries in own reports" on public.report_stock_entries;
create policy "Users can manage stock entries in own reports"
  on public.report_stock_entries for all
  using (
    exists (
      select 1 from public.reports r
      where r.id = report_stock_entries.report_id
        and public.is_workspace_member(r.workspace_id)
    )
  )
  with check (
    exists (
      select 1 from public.reports r
      where r.id = report_stock_entries.report_id
        and public.is_workspace_member(r.workspace_id)
    )
  );

-- Report Expenses
drop policy if exists "Users can manage expenses in own reports" on public.report_expenses;
create policy "Users can manage expenses in own reports"
  on public.report_expenses for all
  using (
    exists (
      select 1 from public.reports r
      where r.id = report_expenses.report_id
        and public.is_workspace_member(r.workspace_id)
    )
  )
  with check (
    exists (
      select 1 from public.reports r
      where r.id = report_expenses.report_id
        and public.is_workspace_member(r.workspace_id)
    )
  );

-- Discharge Reports
drop policy if exists "Users manage discharge reports in own workspace" on public.discharge_reports;
create policy "Users manage discharge reports in own workspace"
  on public.discharge_reports for all
  using (public.is_workspace_member(workspace_id))
  with check (public.is_workspace_member(workspace_id));

-- Price Change Reports
drop policy if exists "Users manage price changes in own workspace" on public.price_change_reports;
create policy "Users manage price changes in own workspace"
  on public.price_change_reports for all
  using (public.is_workspace_member(workspace_id))
  with check (public.is_workspace_member(workspace_id));

-- Report Format Settings
drop policy if exists "Users manage format settings in own workspace" on public.report_format_settings;
create policy "Users manage format settings in own workspace"
  on public.report_format_settings for all
  using (public.is_workspace_member(workspace_id))
  with check (public.is_workspace_member(workspace_id));

-- Audit Events
drop policy if exists "Users can view own audit events" on public.audit_events;
create policy "Users can view own audit events"
  on public.audit_events for select
  using (public.is_workspace_member(workspace_id));

drop policy if exists "Users can insert audit events in own workspace" on public.audit_events;
create policy "Users can insert audit events in own workspace"
  on public.audit_events for insert
  with check (auth.uid() = user_id and public.is_workspace_member(workspace_id));

-- =====================================================================
-- AUTH TRIGGER & ATOMIC WORKSPACE INITIALIZATION RPC
-- =====================================================================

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

create or replace function public.ensure_user_workspace(
  p_station_name text default null,
  p_manager_name text default null
)
returns public.workspaces
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  v_user_id uuid := auth.uid();
  v_user_email text := '';
  v_meta jsonb := '{}'::jsonb;
  v_station_name text;
  v_manager_name text;
  v_workspace public.workspaces;
begin
  if v_user_id is null then
    raise exception 'Authentication required before initializing workspace.';
  end if;

  perform pg_advisory_xact_lock(hashtext('workspace:' || v_user_id::text));

  select u.email, coalesce(u.raw_user_meta_data, '{}'::jsonb)
  into v_user_email, v_meta
  from auth.users u
  where u.id = v_user_id;

  v_manager_name := coalesce(
    nullif(btrim(p_manager_name), ''),
    nullif(btrim(v_meta ->> 'full_name'), ''),
    ''
  );
  v_station_name := coalesce(
    nullif(btrim(p_station_name), ''),
    nullif(btrim(v_meta ->> 'station_name'), ''),
    'My Station'
  );

  insert into public.profiles (id, email, full_name, station_name, role)
  values (v_user_id, coalesce(v_user_email, ''), v_manager_name, v_station_name, 'owner')
  on conflict (id) do update
    set email = case when excluded.email <> '' then excluded.email else public.profiles.email end,
        full_name = case when excluded.full_name <> '' then excluded.full_name else public.profiles.full_name end,
        station_name = case when excluded.station_name <> '' then excluded.station_name else public.profiles.station_name end;

  select w.* into v_workspace
  from public.workspaces w
  left join public.workspace_members wm
    on wm.workspace_id = w.id and wm.user_id = v_user_id
  where w.owner_user_id = v_user_id or wm.user_id = v_user_id
  order by (w.owner_user_id = v_user_id) desc, w.created_at asc
  limit 1;

  if v_workspace.id is null then
    insert into public.workspaces (
      owner_user_id,
      station_name,
      station_location,
      omc_brand,
      manager_name,
      currency_symbol
    )
    values (
      v_user_id,
      v_station_name,
      '',
      'Onyxma Energy',
      v_manager_name,
      '¢'
    )
    returning * into v_workspace;
  end if;

  insert into public.workspace_members (workspace_id, user_id, role)
  values (
    v_workspace.id,
    v_user_id,
    case when v_workspace.owner_user_id = v_user_id then 'owner' else 'manager' end
  )
  on conflict (workspace_id, user_id) do nothing;

  insert into public.report_format_settings (workspace_id, settings)
  values (v_workspace.id, '{}'::jsonb)
  on conflict (workspace_id) do nothing;

  return v_workspace;
end;
$$;

revoke all on function public.ensure_user_workspace(text, text) from public;
grant execute on function public.ensure_user_workspace(text, text) to authenticated;

-- =====================================================================
-- ATOMIC DAILY REPORT SAVE RPC
-- =====================================================================

create or replace function public.save_daily_report(p_report jsonb)
returns uuid
language plpgsql
security invoker
set search_path = public, pg_temp
as $$
declare
  report_uuid uuid;
  report_workspace_id uuid := (p_report ->> 'workspaceId')::uuid;
  report_day date := (p_report ->> 'reportDate')::date;
  pump_item jsonb;
  stock_item jsonb;
  expense_item jsonb;
begin
  if auth.uid() is null or not public.is_workspace_member(report_workspace_id) then
    raise exception 'Workspace not found or access denied';
  end if;

  insert into public.reports (
    workspace_id,
    report_date,
    station_name_snapshot,
    status,
    notes,
    sent_at,
    sent_by,
    sent_via,
    shift_type,
    product_prices,
    hubtel_account,
    hubtel_dashboard_amount,
    hubtel_banking_with_hubtel,
    total_sales_ghs,
    total_expenses_ghs,
    cash_to_bank_or_till,
    warnings,
    updated_at
  )
  values (
    report_workspace_id,
    report_day,
    coalesce(p_report ->> 'stationNameSnapshot', ''),
    coalesce(p_report ->> 'status', 'Draft'),
    p_report ->> 'notes',
    nullif(p_report ->> 'sentAt', '')::timestamptz,
    p_report ->> 'sentBy',
    p_report ->> 'sentVia',
    coalesce(p_report ->> 'shiftType', ''),
    coalesce(p_report -> 'productPrices', '{}'::jsonb),
    coalesce(p_report #>> '{hubtel,hubtelAccount}', ''),
    nullif(p_report #>> '{hubtel,dashboardAmount}', '')::numeric,
    nullif(p_report #>> '{hubtel,bankingWithHubtel}', '')::numeric,
    coalesce(nullif(p_report ->> 'totalSalesGhs', '')::numeric, 0),
    coalesce(nullif(p_report ->> 'totalExpensesGhs', '')::numeric, 0),
    coalesce(nullif(p_report ->> 'cashToBankOrTill', '')::numeric, 0),
    coalesce(p_report -> 'warnings', '[]'::jsonb),
    now()
  )
  on conflict (workspace_id, report_date) do update set
    station_name_snapshot = excluded.station_name_snapshot,
    status = excluded.status,
    notes = excluded.notes,
    sent_at = excluded.sent_at,
    sent_by = excluded.sent_by,
    sent_via = excluded.sent_via,
    shift_type = excluded.shift_type,
    product_prices = excluded.product_prices,
    hubtel_account = excluded.hubtel_account,
    hubtel_dashboard_amount = excluded.hubtel_dashboard_amount,
    hubtel_banking_with_hubtel = excluded.hubtel_banking_with_hubtel,
    total_sales_ghs = excluded.total_sales_ghs,
    total_expenses_ghs = excluded.total_expenses_ghs,
    cash_to_bank_or_till = excluded.cash_to_bank_or_till,
    warnings = excluded.warnings,
    updated_at = now()
  returning id into report_uuid;

  delete from public.report_pump_readings where report_id = report_uuid;
  delete from public.report_stock_entries where report_id = report_uuid;
  delete from public.report_expenses where report_id = report_uuid;

  for pump_item in select value from jsonb_array_elements(coalesce(p_report -> 'pumps', '[]'::jsonb))
  loop
    insert into public.report_pump_readings (
      report_id, pump_id, pump_label_snapshot, product_code_snapshot,
      product_id_snapshot, opening_meter, closing_meter, litres_sold,
      unit_price_snapshot, amount_ghs, analogue_meter, candidate_ocr_reading,
      ocr_confidence, ocr_status, ocr_error, ai_vision_reading, ai_vision_confidence,
      ai_vision_clear, ai_vision_meter_type, ai_vision_raw_digits, ai_vision_unclear_reason,
      is_confirmed, is_rollover,
      rollover_capacity, photo_storage_path, notes, warning, is_idle_or_optional
    )
    values (
      report_uuid,
      nullif(pump_item ->> 'pumpId', '')::uuid,
      coalesce(pump_item ->> 'pumpLabelSnapshot', ''),
      coalesce(pump_item ->> 'productCodeSnapshot', ''),
      nullif(pump_item ->> 'productIdSnapshot', '')::uuid,
      nullif(pump_item ->> 'openingMeter', '')::numeric,
      nullif(pump_item ->> 'closingMeter', '')::numeric,
      nullif(pump_item ->> 'litresSold', '')::numeric,
      nullif(pump_item ->> 'unitPriceSnapshot', '')::numeric,
      nullif(pump_item ->> 'amountGhs', '')::numeric,
      pump_item ->> 'analogueMeter',
      nullif(pump_item ->> 'candidateOcrReading', '')::numeric,
      nullif(pump_item ->> 'ocrConfidence', '')::integer,
      coalesce(pump_item ->> 'ocrStatus', 'idle'),
      pump_item ->> 'ocrError',
      nullif(pump_item ->> 'aiVisionReading', '')::numeric,
      nullif(pump_item ->> 'aiVisionConfidence', '')::integer,
      nullif(pump_item ->> 'aiVisionClear', '')::boolean,
      pump_item ->> 'aiVisionMeterType',
      pump_item ->> 'aiVisionRawDigits',
      pump_item ->> 'aiVisionUnclearReason',
      coalesce((pump_item ->> 'isConfirmed')::boolean, false),
      coalesce((pump_item ->> 'isRollover')::boolean, false),
      coalesce(nullif(pump_item ->> 'rolloverCapacity', '')::numeric, 100000),
      pump_item ->> 'photoStoragePath',
      pump_item ->> 'notes',
      pump_item ->> 'warning',
      coalesce((pump_item ->> 'isIdleOrOptional')::boolean, false)
    );
  end loop;

  for stock_item in select value from jsonb_array_elements(coalesce(p_report -> 'stocks', '[]'::jsonb))
  loop
    insert into public.report_stock_entries (
      report_id, product_id, product_code_snapshot, product_name_snapshot,
      tank_label, opening_stock, receipts, day_sales, physical_closing_stock,
      theoretical_closing_stock, variance, dip_reading_mm, unit_price_snapshot,
      product_sales_ghs, photo_storage_path, warning
    )
    values (
      report_uuid,
      nullif(stock_item ->> 'productId', '')::uuid,
      coalesce(stock_item ->> 'productCodeSnapshot', ''),
      coalesce(stock_item ->> 'productNameSnapshot', ''),
      coalesce(stock_item ->> 'tankLabel', 'Tank 1'),
      nullif(stock_item ->> 'openingStock', '')::numeric,
      coalesce(nullif(stock_item ->> 'receipts', '')::numeric, 0),
      coalesce(nullif(stock_item ->> 'daySales', '')::numeric, 0),
      nullif(stock_item ->> 'physicalClosingStock', '')::numeric,
      nullif(stock_item ->> 'theoreticalClosingStock', '')::numeric,
      nullif(stock_item ->> 'variance', '')::numeric,
      nullif(stock_item ->> 'dipReadingMm', '')::numeric,
      nullif(stock_item ->> 'unitPriceSnapshot', '')::numeric,
      nullif(stock_item ->> 'productSalesGhs', '')::numeric,
      stock_item ->> 'photoStoragePath',
      stock_item ->> 'warning'
    );
  end loop;

  for expense_item in select value from jsonb_array_elements(coalesce(p_report -> 'expenses', '[]'::jsonb))
  loop
    insert into public.report_expenses (report_id, description, amount_ghs, category, note)
    values (
      report_uuid,
      coalesce(expense_item ->> 'description', ''),
      coalesce(nullif(expense_item ->> 'amountGhs', '')::numeric, 0),
      coalesce(expense_item ->> 'category', 'Other'),
      expense_item ->> 'note'
    );
  end loop;

  return report_uuid;
end;
$$;

revoke all on function public.save_daily_report(jsonb) from public;
grant execute on function public.save_daily_report(jsonb) to authenticated;
