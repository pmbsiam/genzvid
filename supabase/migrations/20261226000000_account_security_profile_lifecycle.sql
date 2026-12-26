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
drop policy if exists genzvid_recovery_codes_insert_aal2 on public.genzvid_recovery_codes;
drop policy if exists genzvid_recovery_codes_delete_aal2 on public.genzvid_recovery_codes;
revoke all on public.genzvid_recovery_codes from public, anon, authenticated;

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

-- gen_commit is SECURITY DEFINER and bypasses gen_documents RLS, so enforce
-- MFA assurance and lifecycle state inside the RPC as well as table policies.
create or replace function gen_private.gen_commit(operations jsonb, preconditions jsonb default '[]'::jsonb)
returns jsonb language plpgsql security definer set search_path = ''
as $function$
declare a jsonb:='{}'; op jsonb; p text; o jsonb; d jsonb; checkrow jsonb; k text; v jsonb; rev uuid; parts text[];
begin
  if gen_private.uid() is null then raise exception 'Sign in required' using errcode='42501'; end if;
  if not gen_private.mfa_ok() then raise exception 'MFA verification required' using errcode='42501'; end if;
  if not gen_private.account_active() then raise exception 'Account is deactivated' using errcode='42501'; end if;
  if jsonb_typeof(operations)<>'array' or jsonb_array_length(operations)>200 or jsonb_typeof(preconditions)<>'array' or jsonb_array_length(preconditions)>200 or octet_length(operations::text)>4194304 then raise exception 'Invalid batch'; end if;
  perform pg_advisory_xact_lock(704836209);
  for checkrow in select value from jsonb_array_elements(preconditions) loop
    select revision into rev from public.gen_documents where path=checkrow->>'path';
    if rev::text is distinct from checkrow->>'revision' then raise exception 'Transaction changed; retry' using errcode='40001'; end if;
  end loop;
  for op in select value from jsonb_array_elements(operations) loop
    p:=op->>'path'; parts:=string_to_array(p,'/');
    if p is null or length(p)>700 or p~'(^/|/$|//)' or cardinality(parts)%2<>0 or cardinality(parts)>4 or exists(select 1 from unnest(parts) part where part !~ '^[A-Za-z0-9_@.-]{1,210}$') then raise exception 'Invalid document path'; end if;
    if a ? p then raise exception 'Duplicate operation path'; end if;
    o:=gen_private.doc(p);
    if op->>'op'='delete' then d:=null;
    elsif op->>'op' in ('set','merge','update') then
      if jsonb_typeof(op->'data')<>'object' then raise exception 'Object data required'; end if;
      if op->>'op'='update' and o is null then raise exception 'Document does not exist'; end if;
      if op->>'op'='set' then d:=gen_private.resolve(op->'data',o);
      else d:=coalesce(o,'{}'); for k,v in select * from jsonb_each(op->'data') loop d:=gen_private.set_deep(d,string_to_array(k,'.'),gen_private.resolve(v,o#>string_to_array(k,'.'))); end loop; end if;
    else raise exception 'Invalid operation'; end if;
    if d is not null and octet_length(d::text)>1048576 then raise exception 'Document too large'; end if;
    a:=a||jsonb_build_object(p,d);
  end loop;
  for p,d in select * from jsonb_each(a) loop
    d:=nullif(d,'null'); o:=gen_private.doc(p);
    if not coalesce(gen_private.can_write(p,o,d,a),false) then raise exception 'Permission denied for %',p using errcode='42501'; end if;
  end loop;
  for p,d in select * from jsonb_each(a) loop
    if d='null' then delete from public.gen_documents where path=p;
    else parts:=string_to_array(p,'/'); insert into public.gen_documents(path,collection_path,document_id,data) values(p,array_to_string(parts[1:cardinality(parts)-1],'/'),parts[cardinality(parts)],d) on conflict(path) do update set data=excluded.data,revision=gen_random_uuid(),updated_at=now(); end if;
  end loop;
  return jsonb_build_object('ok',true,'writes',jsonb_array_length(operations));
end
$function$;
