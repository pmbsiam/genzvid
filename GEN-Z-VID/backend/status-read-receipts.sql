-- Additive per-account receipts; does not change existing content/chat authorization.
begin;
create or replace function gen_private.status_receipt_context(sid text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare d jsonb; expires numeric; created numeric;
begin
 if auth.uid() is null or sid !~ '^[A-Za-z0-9_@.-]{1,210}$' then return null;end if;
 select data into d from public.gen_documents where path='status_refs/'||sid;
 if d is not null then
  if not coalesce(gen_private.can_read('status_refs/'||sid,d),false) then return null;end if;
  expires:=gen_private.ts(d->'expires_at');created:=gen_private.ts(d->'created_at');
 else
  select data into d from public.gen_documents where path='content/'||sid;
  if d is null or d->>'kind'<>'status' or not coalesce(gen_private.can_read('content/'||sid,d),false) or coalesce((d->>'draft')::boolean,false) then return null;end if;
  expires:=gen_private.num(d,'expires');created:=gen_private.num(d,'created');
  if gen_private.num(d,'publish_at')>gen_private.ms() then return null;end if;
 end if;
 if expires<=gen_private.ms() or created>gen_private.ms() or created<gen_private.ms()-86400000 then return null;end if;
 return jsonb_build_object('owner_uid',d->>'owner_uid','channel_id',d->>'channel_id','expires',expires);
end $$;
revoke all on function gen_private.status_receipt_context(text) from public,anon;
grant execute on function gen_private.status_receipt_context(text) to authenticated;
create table public.status_read_receipts(
 status_id text not null check(status_id ~ '^[A-Za-z0-9_@.-]{1,210}$'),
 viewer_uid uuid not null default auth.uid() references auth.users(id) on delete cascade,
 viewer_channel text not null check(viewer_channel ~ '^[A-Za-z0-9_@.-]{1,210}$'),
 seen_at timestamptz not null default now(),expires_at timestamptz not null,
 primary key(status_id,viewer_uid)
);
alter table public.status_read_receipts enable row level security;
revoke all on public.status_read_receipts from public,anon,authenticated;
grant select on public.status_read_receipts to authenticated;
grant insert(status_id,viewer_channel) on public.status_read_receipts to authenticated;
create index status_receipts_viewer on public.status_read_receipts(viewer_uid,expires_at);
create index status_receipts_expiry on public.status_read_receipts(expires_at);
create or replace function gen_private.prepare_status_receipt() returns trigger
language plpgsql security definer set search_path='' as $$
declare ctx jsonb;
begin
 if auth.uid() is null or new.viewer_uid<>auth.uid() or not gen_private.owns(new.viewer_channel) then raise exception 'Receipt not permitted' using errcode='42501';end if;
 ctx:=gen_private.status_receipt_context(new.status_id);
 if ctx is null or ctx->>'owner_uid'=auth.uid()::text then raise exception 'Receipt not permitted' using errcode='42501';end if;
 perform pg_advisory_xact_lock(hashtextextended('status-receipts:'||auth.uid()::text,0));
 delete from public.status_read_receipts where expires_at<=now();
 if (select count(*) from public.status_read_receipts where viewer_uid=auth.uid() and seen_at>now()-interval '1 day')>=3000 then raise exception 'Receipt limit' using errcode='54000';end if;
 new.seen_at:=now();new.expires_at:=to_timestamp((ctx->>'expires')::numeric/1000);
 return new;
end $$;
revoke all on function gen_private.prepare_status_receipt() from public,anon,authenticated;
create trigger prepare_status_receipt before insert on public.status_read_receipts for each row execute function gen_private.prepare_status_receipt();
create policy receipt_read on public.status_read_receipts for select to authenticated using(
 expires_at>now() and (viewer_uid=(select auth.uid()) or gen_private.status_receipt_context(status_id)->>'owner_uid'=(select auth.uid())::text)
);
create or replace function gen_private.can_create_status_receipt(sid text,cid text) returns boolean
language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and gen_private.owns(cid)
 and gen_private.status_receipt_context(sid) is not null
 and gen_private.status_receipt_context(sid)->>'owner_uid'<>auth.uid()::text
$$;
revoke all on function gen_private.can_create_status_receipt(text,text) from public,anon;
grant execute on function gen_private.can_create_status_receipt(text,text) to authenticated;
create policy receipt_create on public.status_read_receipts for insert to authenticated with check(
 viewer_uid=(select auth.uid()) and gen_private.can_create_status_receipt(status_id,viewer_channel)
);
commit;
