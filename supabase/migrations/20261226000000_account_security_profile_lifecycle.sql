-- GEN Z VID account security, profile privacy and lifecycle
-- Requires the baseline schema and gen_private.owns(text)/visible(text) helpers.

create table if not exists public.genzvid_profile_birthdays (
  channel_id text primary key check (channel_id ~ '^[A-Za-z0-9_@.-]{1,210}$'),
  owner_uid uuid not null references auth.users(id) on delete cascade,
  birth_month smallint not null check (birth_month between 1 and 12),
  birth_day smallint not null,
  visibility text not null default 'private' check (visibility in ('private','channel_viewers')),
  updated_at timestamptz not null default now(),
  constraint genzvid_profile_birthdays_valid_day check (
    (birth_month = 2 and birth_day between 1 and 29) or
    (birth_month in (4,6,9,11) and birth_day between 1 and 30) or
    (birth_month in (1,3,5,7,8,10,12) and birth_day between 1 and 31)
  )
);
create table if not exists public.genzvid_profile_relationships (
  channel_id text primary key check (channel_id ~ '^[A-Za-z0-9_@.-]{1,210}$'),
  owner_uid uuid not null references auth.users(id) on delete cascade,
  relationship_status text not null check (relationship_status in ('single','in_relationship','married','complicated')),
  visibility text not null default 'private' check (visibility in ('private','channel_viewers')),
  updated_at timestamptz not null default now()
);
alter table public.genzvid_profile_birthdays enable row level security;
alter table public.genzvid_profile_relationships enable row level security;
revoke all on public.genzvid_profile_birthdays from public, anon, authenticated;
revoke all on public.genzvid_profile_relationships from public, anon, authenticated;
grant select (channel_id,birth_month,birth_day,visibility,updated_at) on public.genzvid_profile_birthdays to anon, authenticated;
grant insert (channel_id,owner_uid,birth_month,birth_day,visibility,updated_at) on public.genzvid_profile_birthdays to authenticated;
grant update (birth_month,birth_day,visibility,updated_at) on public.genzvid_profile_birthdays to authenticated;
grant delete on public.genzvid_profile_birthdays to authenticated;
grant select (channel_id,relationship_status,visibility,updated_at) on public.genzvid_profile_relationships to anon, authenticated;
grant insert (channel_id,owner_uid,relationship_status,visibility,updated_at) on public.genzvid_profile_relationships to authenticated;
grant update (relationship_status,visibility,updated_at) on public.genzvid_profile_relationships to authenticated;
grant delete on public.genzvid_profile_relationships to authenticated;

create or replace function gen_private.mfa_ok()
returns boolean language sql stable security definer set search_path = ''
as $function$
  select auth.uid() is not null and (
    auth.jwt()->>'aal' = 'aal2'
    or not exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status::text = 'verified')
  )
$function$;
revoke all on function gen_private.mfa_ok() from public, anon;
grant execute on function gen_private.mfa_ok() to authenticated;

drop policy if exists genzvid_profile_birthdays_read on public.genzvid_profile_birthdays;
create policy genzvid_profile_birthdays_read on public.genzvid_profile_birthdays for select to anon, authenticated
using (owner_uid = (select auth.uid()) or (visibility = 'channel_viewers' and gen_private.visible(channel_id)));
drop policy if exists genzvid_profile_birthdays_insert on public.genzvid_profile_birthdays;
create policy genzvid_profile_birthdays_insert on public.genzvid_profile_birthdays for insert to authenticated
with check (owner_uid = (select auth.uid()) and gen_private.owns(channel_id) and gen_private.mfa_ok());
drop policy if exists genzvid_profile_birthdays_update on public.genzvid_profile_birthdays;
create policy genzvid_profile_birthdays_update on public.genzvid_profile_birthdays for update to authenticated
using (owner_uid = (select auth.uid()) and gen_private.owns(channel_id) and gen_private.mfa_ok())
with check (owner_uid = (select auth.uid()) and gen_private.owns(channel_id) and gen_private.mfa_ok());
drop policy if exists genzvid_profile_birthdays_delete on public.genzvid_profile_birthdays;
create policy genzvid_profile_birthdays_delete on public.genzvid_profile_birthdays for delete to authenticated
using (owner_uid = (select auth.uid()) and gen_private.owns(channel_id) and gen_private.mfa_ok());

drop policy if exists genzvid_profile_relationships_read on public.genzvid_profile_relationships;
create policy genzvid_profile_relationships_read on public.genzvid_profile_relationships for select to anon, authenticated
using (owner_uid = (select auth.uid()) or (visibility = 'channel_viewers' and gen_private.visible(channel_id)));
drop policy if exists genzvid_profile_relationships_insert on public.genzvid_profile_relationships;
create policy genzvid_profile_relationships_insert on public.genzvid_profile_relationships for insert to authenticated
with check (owner_uid = (select auth.uid()) and gen_private.owns(channel_id) and gen_private.mfa_ok());
drop policy if exists genzvid_profile_relationships_update on public.genzvid_profile_relationships;
create policy genzvid_profile_relationships_update on public.genzvid_profile_relationships for update to authenticated
using (owner_uid = (select auth.uid()) and gen_private.owns(channel_id) and gen_private.mfa_ok())
with check (owner_uid = (select auth.uid()) and gen_private.owns(channel_id) and gen_private.mfa_ok());
drop policy if exists genzvid_profile_relationships_delete on public.genzvid_profile_relationships;
create policy genzvid_profile_relationships_delete on public.genzvid_profile_relationships for delete to authenticated
using (owner_uid = (select auth.uid()) and gen_private.owns(channel_id) and gen_private.mfa_ok());

create table if not exists public.genzvid_recovery_codes (
  user_id uuid not null references auth.users(id) on delete cascade,
  code_hash text not null check (code_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now(),
  primary key (user_id, code_hash)
);
alter table public.genzvid_recovery_codes enable row level security;
revoke all on public.genzvid_recovery_codes from public, anon, authenticated;
grant insert, delete on public.genzvid_recovery_codes to authenticated;
drop policy if exists genzvid_recovery_codes_insert_aal2 on public.genzvid_recovery_codes;
create policy genzvid_recovery_codes_insert_aal2 on public.genzvid_recovery_codes for insert to authenticated
with check (user_id = (select auth.uid()) and coalesce(auth.jwt()->>'aal','') = 'aal2');
drop policy if exists genzvid_recovery_codes_delete_aal2 on public.genzvid_recovery_codes;
create policy genzvid_recovery_codes_delete_aal2 on public.genzvid_recovery_codes for delete to authenticated
using (user_id = (select auth.uid()) and coalesce(auth.jwt()->>'aal','') = 'aal2');

create table if not exists public.genzvid_account_lifecycle (
  user_id uuid primary key references auth.users(id) on delete cascade,
  status text not null check (status in ('active','deactivation_requested','deactivated','deletion_requested')),
  requested_at timestamptz,
  scheduled_deletion_at timestamptz,
  updated_at timestamptz not null default now()
);
alter table public.genzvid_account_lifecycle enable row level security;
revoke all on public.genzvid_account_lifecycle from public, anon, authenticated;
grant select on public.genzvid_account_lifecycle to authenticated;
drop policy if exists genzvid_account_lifecycle_read_own on public.genzvid_account_lifecycle;
create policy genzvid_account_lifecycle_read_own on public.genzvid_account_lifecycle for select to authenticated
using (user_id = (select auth.uid()));

create or replace function gen_private.mfa_ok()
returns boolean language sql stable security definer set search_path = ''
as $function$
  select auth.uid() is not null and (
    auth.jwt()->>'aal' = 'aal2'
    or not exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status::text = 'verified')
  )
$function$;
revoke all on function gen_private.mfa_ok() from public, anon;
grant execute on function gen_private.mfa_ok() to authenticated;

create or replace function gen_private.account_active()
returns boolean language sql stable security definer set search_path = ''
as $function$
  select auth.uid() is not null and not exists (
    select 1 from public.genzvid_account_lifecycle a
    where a.user_id = auth.uid() and a.status = 'deactivated'
  )
$function$;
revoke all on function gen_private.account_active() from public, anon;
grant execute on function gen_private.account_active() to authenticated;

-- AAL2 is enforced across every RLS-enabled public app table. Lifecycle status
-- remains readable at AAL1 so a deactivated owner can sign in and reactivate.
do $policy$
declare t text;
begin
  for t in
    select c.relname from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relkind in ('r','p') and c.relrowsecurity
      and c.relname not in ('genzvid_account_lifecycle','genzvid_recovery_codes')
  loop
    execute format('drop policy if exists %I on public.%I','genzvid_mfa_optin_guard',t);
    execute format('create policy %I on public.%I as restrictive for all to authenticated using (gen_private.mfa_ok() and gen_private.account_active()) with check (gen_private.mfa_ok() and gen_private.account_active())','genzvid_mfa_optin_guard',t);
  end loop;
end
$policy$;
drop policy if exists genzvid_mfa_optin_guard on public.genzvid_account_lifecycle;
create policy genzvid_mfa_optin_guard on public.genzvid_account_lifecycle as restrictive for all to authenticated
using (gen_private.mfa_ok()) with check (gen_private.mfa_ok());
drop policy if exists genzvid_mfa_optin_guard on storage.objects;
create policy genzvid_mfa_optin_guard on storage.objects as restrictive for all to authenticated
using (gen_private.mfa_ok() and gen_private.account_active())
with check (gen_private.mfa_ok() and gen_private.account_active());

-- Private implementation; public PostgREST wrappers run as SECURITY INVOKER.
create or replace function gen_private.replace_recovery_codes(p_hashes text[])
returns integer language plpgsql security definer set search_path = ''
as $function$
declare v_uid uuid := auth.uid(); v_count integer;
begin
  if v_uid is null or coalesce(auth.jwt()->>'aal','') <> 'aal2' then
    raise exception 'AAL2 assurance is required to replace recovery codes' using errcode = '42501';
  end if;
  if p_hashes is null or cardinality(p_hashes) <> 10
     or exists (select 1 from unnest(p_hashes) h where h !~ '^[0-9a-f]{64}$')
     or (select count(distinct h) from unnest(p_hashes) h) <> 10 then
    raise exception 'Exactly ten unique SHA-256 recovery-code hashes are required' using errcode = '22023';
  end if;
  delete from public.genzvid_recovery_codes where user_id = v_uid;
  insert into public.genzvid_recovery_codes(user_id,code_hash) select v_uid,h from unnest(p_hashes) h;
  get diagnostics v_count = row_count;
  return v_count;
end;
$function$;
create or replace function gen_private.consume_recovery_code(p_code_hash text)
returns boolean language plpgsql security definer set search_path = ''
as $function$
declare v_uid uuid := auth.uid(); v_count integer;
begin
  if v_uid is null or p_code_hash !~ '^[0-9a-f]{64}$' then return false; end if;
  delete from public.genzvid_recovery_codes where user_id=v_uid and code_hash=p_code_hash;
  get diagnostics v_count = row_count;
  return v_count = 1;
end;
$function$;
revoke all on function gen_private.replace_recovery_codes(text[]) from public, anon;
revoke all on function gen_private.consume_recovery_code(text) from public, anon;
grant usage on schema gen_private to authenticated;
grant execute on function gen_private.replace_recovery_codes(text[]) to authenticated;
grant execute on function gen_private.consume_recovery_code(text) to authenticated;

create or replace function public.genzvid_replace_recovery_codes(p_hashes text[])
returns integer language sql security invoker set search_path = ''
as $function$ select gen_private.replace_recovery_codes(p_hashes) $function$;
create or replace function public.genzvid_consume_recovery_code(p_code_hash text)
returns boolean language sql security invoker set search_path = ''
as $function$ select gen_private.consume_recovery_code(p_code_hash) $function$;
revoke all on function public.genzvid_replace_recovery_codes(text[]) from public, anon;
revoke all on function public.genzvid_consume_recovery_code(text) from public, anon;
grant execute on function public.genzvid_replace_recovery_codes(text[]) to authenticated;
grant execute on function public.genzvid_consume_recovery_code(text) to authenticated;

-- Owner-check helpers are used by the profile RLS policies.
revoke all on function gen_private.owns(text) from public;
revoke all on function gen_private.visible(text) from public;
grant execute on function gen_private.owns(text) to anon, authenticated;
grant execute on function gen_private.visible(text) to anon, authenticated;

-- These private recipient RPCs are not callable anonymously.
revoke all on function public.socializor_additional_recipients(uuid) from public, anon;
grant execute on function public.socializor_additional_recipients(uuid) to authenticated;
revoke all on function public.socializor_my_recipients(uuid) from public, anon;
grant execute on function public.socializor_my_recipients(uuid) to authenticated;
