-- Trusted export staging is private. Clients can only recover their own verified Google identity.
create table if not exists gen_private.firebase_import (
 path text primary key, data jsonb not null, source_updated timestamptz not null
);
alter table gen_private.firebase_import enable row level security;
revoke all on gen_private.firebase_import from public,anon,authenticated;
create table if not exists gen_private.firebase_identities (
 legacy_uid text primary key, google_sub text unique not null,
 enabled boolean not null, claimed_by uuid references auth.users(id), claimed_at timestamptz
);
alter table gen_private.firebase_identities enable row level security;
revoke all on gen_private.firebase_identities from public,anon,authenticated;
create or replace function gen_private.rekey_firebase_uid(d jsonb,old_uid text,new_uid text)
returns jsonb language plpgsql immutable set search_path='' as $$
declare k text;begin
 foreach k in array array['owner_uid','caller_uid','callee_uid','from_uid','accepted_uid','uid','admin_uid','source_owner_uid'] loop
  if d->>k=old_uid then d:=jsonb_set(d,array[k],to_jsonb(new_uid));end if;
 end loop;
 if jsonb_typeof(d->'editors')='array' and d->'editors' ? old_uid then
  d:=jsonb_set(d,'{editors}',(select jsonb_agg(case when v=to_jsonb(old_uid) then to_jsonb(new_uid) else v end) from jsonb_array_elements(d->'editors') v));
 end if;
 -- Nested signed media receipts stay byte-for-byte intact.
 return d;
end $$;
create or replace function gen_private.claim_firebase_identity() returns jsonb
language plpgsql security definer set search_path='' as $$
declare me uuid:=auth.uid();legacy record;r record;next_data jsonb;parts text[];next_path text;changed integer:=0;begin
 if me is null then raise exception 'Sign in required' using errcode='42501';end if;
 perform pg_advisory_xact_lock(704836209);
 for legacy in
  select f.* from gen_private.firebase_identities f
  join auth.identities i on i.provider='google' and i.provider_id=f.google_sub and i.user_id=me
  join auth.users u on u.id=i.user_id and u.email_confirmed_at is not null
  where f.enabled and f.claimed_by is null and (u.banned_until is null or u.banned_until<now())
  for update of f
 loop
  for r in select path,data from public.gen_documents
    where legacy.legacy_uid=any(string_to_array(path,'/'))
    or data->>'owner_uid'=legacy.legacy_uid or data->>'caller_uid'=legacy.legacy_uid
    or data->>'callee_uid'=legacy.legacy_uid or data->>'from_uid'=legacy.legacy_uid
    or data->>'accepted_uid'=legacy.legacy_uid or data->>'uid'=legacy.legacy_uid
    or data->>'admin_uid'=legacy.legacy_uid or data->>'source_owner_uid'=legacy.legacy_uid
    or coalesce(data->'editors','[]') ? legacy.legacy_uid
  loop
   parts:=array_replace(string_to_array(r.path,'/'),legacy.legacy_uid,me::text);next_path:=array_to_string(parts,'/');
   if next_path<>r.path and exists(select 1 from public.gen_documents where path=next_path) then
    raise exception 'Existing account data needs merge before migration' using errcode='23505';
   end if;
   next_data:=gen_private.rekey_firebase_uid(r.data,legacy.legacy_uid,me::text);
   update public.gen_documents set path=next_path,collection_path=array_to_string(parts[1:cardinality(parts)-1],'/'),document_id=parts[cardinality(parts)],data=next_data,revision=gen_random_uuid(),updated_at=now() where path=r.path;
   changed:=changed+1;
  end loop;
  update gen_private.firebase_identities set claimed_by=me,claimed_at=now() where legacy_uid=legacy.legacy_uid;
 end loop;
 return jsonb_build_object('ok',true,'recovered_documents',changed);
end $$;
create or replace function public.gen_claim_firebase_identity() returns jsonb
language sql security invoker set search_path='' as $$ select gen_private.claim_firebase_identity() $$;
revoke all on function gen_private.rekey_firebase_uid(jsonb,text,text),gen_private.claim_firebase_identity(),public.gen_claim_firebase_identity() from public,anon,authenticated;
grant execute on function gen_private.claim_firebase_identity(),public.gen_claim_firebase_identity() to authenticated;
-- Explicit deny policies document that these tables are server-only.
create policy firebase_import_server_only on gen_private.firebase_import for all to public using (false) with check (false);
create policy firebase_identity_server_only on gen_private.firebase_identities for all to public using (false) with check (false);
create index firebase_identity_claimed_by on gen_private.firebase_identities(claimed_by);
