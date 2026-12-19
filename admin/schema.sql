-- Arthiq admin console: run this once in Supabase -> SQL Editor (safe to run again).
--
-- The app can only (1) report an install/update through record_install and
-- (2) read the newest release through latest_release. Only people listed in
-- public.admins can read the tables or publish a release. The anon key can
-- never read the tables.

create table if not exists public.installs (
  device_id       text primary key,              -- random id made by the app, not a hardware id
  first_seen      timestamptz not null default now(),
  last_seen       timestamptz not null default now(),   -- last install/update report
  first_version   text,
  app_version     text,                          -- version in use at the last report
  updates         integer not null default 0,    -- how many updates were reported after install
  os_version      text,
  device_model    text,
  full_name       text,
  age             integer check (age is null or (age between 3 and 120)),
  city            text,
  region          text,
  country         text
);

-- one row per install / update report
create table if not exists public.install_events (
  id         bigint generated always as identity primary key,
  device_id  text not null,
  event      text not null check (event in ('install', 'update')),
  version    text,
  at         timestamptz not null default now()
);
create unique index if not exists install_events_once
  on public.install_events (device_id, event, version);
create index if not exists install_events_at on public.install_events (at desc);

create table if not exists public.admins (
  email text primary key
);

alter table public.installs        enable row level security;
alter table public.install_events  enable row level security;
alter table public.admins          enable row level security;

grant usage on schema public to anon, authenticated;
grant select on public.installs, public.install_events, public.admins to authenticated;

drop policy if exists "admins read installs" on public.installs;
create policy "admins read installs" on public.installs
  for select to authenticated
  using (exists (select 1 from public.admins a where a.email = (auth.jwt() ->> 'email')));

drop policy if exists "admins read events" on public.install_events;
create policy "admins read events" on public.install_events
  for select to authenticated
  using (exists (select 1 from public.admins a where a.email = (auth.jwt() ->> 'email')));

drop policy if exists "admins read admins" on public.admins;
create policy "admins read admins" on public.admins
  for select to authenticated
  using (email = (auth.jwt() ->> 'email'));

-- The one door the app uses to report. Called once after install and once after each update.
create or replace function public.record_install(
  p_device_id text, p_event text, p_version text, p_os_version text, p_device_model text,
  p_name text default null, p_age integer default null,
  p_city text default null, p_region text default null, p_country text default null
) returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  ev text := case when p_event = 'update' then 'update' else 'install' end;
  ver text := left(coalesce(p_version, ''), 20);
  n integer;
begin
  if p_device_id is null or length(p_device_id) < 16 or length(p_device_id) > 80 then
    raise exception 'bad device id';
  end if;

  -- the same device reporting the same version twice is ignored (no double counting)
  insert into public.install_events (device_id, event, version)
  values (p_device_id, ev, ver)
  on conflict do nothing;
  get diagnostics n = row_count;
  if n = 0 then
    return;
  end if;

  insert into public.installs as i (device_id, first_version, app_version, os_version, device_model,
                                    full_name, age, city, region, country)
  values (p_device_id, ver, ver, left(p_os_version, 40), left(p_device_model, 80),
          nullif(left(trim(coalesce(p_name, '')), 80), ''),
          case when p_age between 3 and 120 then p_age end,
          nullif(left(trim(coalesce(p_city, '')), 80), ''),
          nullif(left(trim(coalesce(p_region, '')), 80), ''),
          nullif(left(trim(coalesce(p_country, '')), 80), ''))
  on conflict (device_id) do update set
    last_seen    = now(),
    app_version  = excluded.app_version,
    updates      = i.updates + case when ev = 'update' then 1 else 0 end,
    os_version   = excluded.os_version,
    device_model = excluded.device_model,
    full_name    = coalesce(excluded.full_name, i.full_name),
    age          = coalesce(excluded.age, i.age),
    city         = coalesce(excluded.city, i.city),
    region       = coalesce(excluded.region, i.region),
    country      = coalesce(excluded.country, i.country);
end;
$$;

revoke all on function public.record_install from public;
grant execute on function public.record_install to anon, authenticated;

-- Removes one person's record when they ask (run in the SQL editor with their install id).
create or replace function public.delete_install(p_device_id text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from public.admins m where m.email = (auth.jwt() ->> 'email')) then
    raise exception 'not allowed';
  end if;
  delete from public.install_events where device_id = p_device_id;
  delete from public.installs where device_id = p_device_id;
end;
$$;
revoke all on function public.delete_install from public;
grant execute on function public.delete_install to authenticated;

-- Add yourself as the admin (change the email, then run this line):
-- insert into public.admins (email) values ('you@example.com');

-- ---------------------------------------------------------------------------------------------
-- Updates: one row holding the newest release. The app reads it (nothing personal is sent).
-- Only a listed admin can change it, from "Publish update" in the admin console.
-- ---------------------------------------------------------------------------------------------
create table if not exists public.app_release (
  id          int primary key default 1 check (id = 1),
  version     text not null default '',
  notes       text not null default '',
  url         text not null default '',   -- 64-bit APK (almost every phone)
  sha256      text not null default '',
  url32       text not null default '',   -- optional APK for very old 32-bit phones
  sha256_32   text not null default '',
  updated_at  timestamptz not null default now()
);
alter table public.app_release enable row level security;
insert into public.app_release (id) values (1) on conflict do nothing;

create or replace function public.latest_release() returns json
language sql security definer set search_path = public as $$
  select json_build_object('version', version, 'notes', notes, 'url', url, 'sha256', sha256,
                           'url32', url32, 'sha256_32', sha256_32, 'updated_at', updated_at)
  from public.app_release where id = 1;
$$;
revoke all on function public.latest_release from public;
grant execute on function public.latest_release to anon, authenticated;

create or replace function public.set_release(
  p_version text, p_notes text, p_url text, p_sha256 text,
  p_url32 text default '', p_sha256_32 text default ''
) returns void
language plpgsql security definer set search_path = public as $$
declare
  base text := '^https://[a-z0-9-]+\.supabase\.co/storage/v1/object/public/releases/';
begin
  if not exists (select 1 from public.admins m where m.email = (auth.jwt() ->> 'email')) then
    raise exception 'not allowed';
  end if;
  if coalesce(p_version, '') !~ '^[0-9]+\.[0-9]+\.[0-9]+$' then
    raise exception 'the version must look like 1.0.1';
  end if;
  if coalesce(p_url, '') !~ base then
    raise exception 'the APK must be uploaded to the releases storage bucket';
  end if;
  if coalesce(p_sha256, '') !~ '^[0-9a-f]{64}$' then
    raise exception 'bad checksum';
  end if;
  if coalesce(p_url32, '') <> '' and (p_url32 !~ base or coalesce(p_sha256_32, '') !~ '^[0-9a-f]{64}$') then
    raise exception 'bad 32-bit file or checksum';
  end if;
  update public.app_release
     set version = p_version,
         notes = left(coalesce(p_notes, ''), 1000),
         url = p_url, sha256 = p_sha256,
         url32 = coalesce(p_url32, ''), sha256_32 = case when coalesce(p_url32, '') = '' then '' else p_sha256_32 end,
         updated_at = now()
   where id = 1;
end;
$$;
revoke all on function public.set_release from public;
grant execute on function public.set_release to authenticated;

-- ---------------------------------------------------------------------------------------------
-- Storage for the APK files. Anyone can download (the app needs to); only admins can upload.
-- Supabase's free plan allows files up to 50 MB, which is plenty for one APK (about 22 MB).
-- ---------------------------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('releases', 'releases', true, 52428800,
        array['application/vnd.android.package-archive', 'application/octet-stream'])
on conflict (id) do update
  set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "arthiq admins upload releases" on storage.objects;
create policy "arthiq admins upload releases" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'releases'
              and exists (select 1 from public.admins a where lower(a.email) = lower(auth.jwt() ->> 'email')));

drop policy if exists "arthiq admins read releases" on storage.objects;
create policy "arthiq admins read releases" on storage.objects
  for select to authenticated
  using (bucket_id = 'releases'
         and exists (select 1 from public.admins a where lower(a.email) = lower(auth.jwt() ->> 'email')));

drop policy if exists "arthiq admins replace releases" on storage.objects;
create policy "arthiq admins replace releases" on storage.objects
  for update to authenticated
  using (bucket_id = 'releases'
         and exists (select 1 from public.admins a where lower(a.email) = lower(auth.jwt() ->> 'email')))
  with check (bucket_id = 'releases'
              and exists (select 1 from public.admins a where lower(a.email) = lower(auth.jwt() ->> 'email')));

drop policy if exists "arthiq admins delete releases" on storage.objects;
create policy "arthiq admins delete releases" on storage.objects
  for delete to authenticated
  using (bucket_id = 'releases'
         and exists (select 1 from public.admins a where lower(a.email) = lower(auth.jwt() ->> 'email')));
