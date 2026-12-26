-- Permanent account deletion queue and Telegram asset revocation.
create table if not exists gen_private.genzvid_account_deletion_jobs (
 user_id uuid primary key,
 state text not null default 'pending' check (state in ('pending','processing','retry','completed','completed_partial','cancelled')),
 attempts integer not null default 0,
 last_error text,
 result jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
create index if not exists genzvid_account_deletion_jobs_state_idx on gen_private.genzvid_account_deletion_jobs(state,updated_at);
create table if not exists gen_private.genzvid_telegram_asset_ledger (
 id uuid primary key default gen_random_uuid(), owner_uid uuid not null, channel_id text not null,
 message_id bigint not null, file_id text not null,
 source text not null check(source in ('single_upload','content_archive','chunk_part','chunk_manifest')),
 created_at timestamptz not null default now(), revoked_at timestamptz, deleted_at timestamptz,
 unique(channel_id,message_id)
);
create index if not exists genzvid_telegram_asset_ledger_owner_idx on gen_private.genzvid_telegram_asset_ledger(owner_uid,created_at);
create table if not exists gen_private.genzvid_account_deletion_audit (
 id uuid primary key default gen_random_uuid(), user_hash text not null,
 state text not null check(state in ('completed','completed_partial')),
 completed_at timestamptz not null default now(), result jsonb not null default '{}'::jsonb
);
revoke all on gen_private.genzvid_account_deletion_jobs,gen_private.genzvid_telegram_asset_ledger,gen_private.genzvid_account_deletion_audit from public,anon,authenticated;
grant all on gen_private.genzvid_account_deletion_jobs,gen_private.genzvid_telegram_asset_ledger,gen_private.genzvid_account_deletion_audit to service_role;

create or replace function gen_private.enqueue_account_deletion()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin
 if new.status='deletion_requested' and new.scheduled_deletion_at is not null then
  insert into gen_private.genzvid_account_deletion_jobs(user_id,state,attempts,last_error,result,updated_at)
  values(new.user_id,'pending',0,null,'{}'::jsonb,now())
  on conflict(user_id) do update set state='pending',attempts=0,last_error=null,result='{}'::jsonb,updated_at=now()
   where gen_private.genzvid_account_deletion_jobs.state not in ('completed','completed_partial');
 elsif new.status='active' then
  update gen_private.genzvid_account_deletion_jobs set state='cancelled',updated_at=now()
  where user_id=new.user_id and state in ('pending','retry');
 end if;
 return new;
end $function$;
drop trigger if exists genzvid_enqueue_account_deletion on public.genzvid_account_lifecycle;
create trigger genzvid_enqueue_account_deletion after insert or update of status,scheduled_deletion_at
on public.genzvid_account_lifecycle for each row execute function gen_private.enqueue_account_deletion();

create or replace function public.genzvid_claim_account_deletions(p_limit integer default 5)
returns table(user_id uuid,attempts integer) language plpgsql security definer set search_path=''
as $function$
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 return query
 with candidates as (
  select j.user_id from gen_private.genzvid_account_deletion_jobs j
  join public.genzvid_account_lifecycle l on l.user_id=j.user_id
  where j.state in ('pending','retry') and l.status='deletion_requested'
   and l.scheduled_deletion_at is not null and l.scheduled_deletion_at<=now()
  order by l.scheduled_deletion_at for update of j skip locked
  limit greatest(1,least(coalesce(p_limit,5),20))
 ), claimed as (
  update gen_private.genzvid_account_deletion_jobs j set state='processing',attempts=j.attempts+1,last_error=null,updated_at=now()
  from candidates c where c.user_id=j.user_id returning j.user_id,j.attempts
 ) select claimed.user_id,claimed.attempts from claimed;
end $function$;

create or replace function public.genzvid_set_account_deletion_state(p_user_id uuid,p_state text,p_error text default null,p_result jsonb default '{}'::jsonb)
returns void language plpgsql security definer set search_path=''
as $function$
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 if p_state not in ('pending','processing','retry','completed','completed_partial','cancelled') then raise exception 'Invalid deletion state'; end if;
 update gen_private.genzvid_account_deletion_jobs set state=p_state,last_error=left(coalesce(p_error,''),1000),
  result=coalesce(p_result,'{}'::jsonb),updated_at=now() where user_id=p_user_id;
 if p_state in ('completed','completed_partial') then
  insert into gen_private.genzvid_account_deletion_audit(user_hash,state,result)
  values(encode(extensions.digest(p_user_id::text,'sha256'),'hex'),p_state,coalesce(p_result,'{}'::jsonb));
 end if;
end $function$;

create or replace function public.genzvid_record_telegram_asset(p_owner_uid uuid,p_channel_id text,p_message_id bigint,p_file_id text,p_source text)
returns boolean language plpgsql security definer set search_path=''
as $function$
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 if p_owner_uid is null or p_channel_id !~ '^[A-Za-z0-9_-]{1,100}$' or p_message_id is null or p_message_id<=0
  or length(p_file_id) not between 1 and 2000 or p_source not in ('single_upload','content_archive','chunk_part','chunk_manifest') then
  raise exception 'Invalid Telegram asset ledger record' using errcode='22023';
 end if;
 insert into gen_private.genzvid_telegram_asset_ledger(owner_uid,channel_id,message_id,file_id,source)
 values(p_owner_uid,p_channel_id,p_message_id,p_file_id,p_source)
 on conflict(channel_id,message_id) do update set owner_uid=excluded.owner_uid,file_id=excluded.file_id,source=excluded.source;
 return true;
end $function$;

create or replace function public.genzvid_telegram_asset_active(p_file_id text)
returns boolean language sql stable security definer set search_path=''
as $function$
 select not exists(select 1 from gen_private.genzvid_telegram_asset_ledger where file_id=p_file_id and revoked_at is not null)
$function$;

create or replace function public.genzvid_deletion_revoke_telegram_assets(p_user_id uuid)
returns integer language plpgsql security definer set search_path=''
as $function$
declare n integer;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 update gen_private.genzvid_telegram_asset_ledger set revoked_at=coalesce(revoked_at,now()) where owner_uid=p_user_id and revoked_at is null;
 get diagnostics n=row_count;
 update gen_private.telegram_uploads set state='aborted' where owner_uid=p_user_id and state<>'aborted';
 return n;
end $function$;

create or replace function public.genzvid_deletion_list_telegram_messages(p_user_id uuid)
returns table(message_id bigint,created_at timestamptz,source text,file_id text)
language plpgsql stable security definer set search_path=''
as $function$
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 return query select distinct on(q.message_id) q.message_id,q.created_at,q.source,q.file_id from (
  select l.message_id,l.created_at,l.source,l.file_id from gen_private.genzvid_telegram_asset_ledger l where l.owner_uid=p_user_id
  union all
  select p.message_id,coalesce(p.claimed_at,u.created_at),'chunk_part',p.file_id
   from gen_private.telegram_uploads u join gen_private.telegram_upload_parts p on p.upload_id=u.id
   where u.owner_uid=p_user_id and p.message_id is not null
 ) q where q.message_id is not null order by q.message_id,q.created_at;
end $function$;

create or replace function public.genzvid_deletion_list_storage_objects(p_user_id uuid,p_after_id uuid default null,p_limit integer default 500)
returns table(object_id uuid,bucket_id text,name text)
language plpgsql stable security definer set search_path=''
as $function$
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 return query select o.id,o.bucket_id,o.name from storage.objects o
 where o.owner_id::text=p_user_id::text and (p_after_id is null or o.id>p_after_id)
 order by o.id limit greatest(1,least(coalesce(p_limit,500),1000));
end $function$;

create or replace function public.genzvid_delete_user_documents(p_user_id uuid)
returns integer language plpgsql security definer set search_path=''
as $function$
declare n integer; channel_ids text[]; content_ids text[];
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 select coalesce(array_agg(document_id),'{}') into channel_ids from public.gen_documents
  where collection_path='channels' and data->>'owner_uid'=p_user_id::text;
 select coalesce(array_agg(document_id),'{}') into content_ids from public.gen_documents
  where collection_path='content' and data->>'owner_uid'=p_user_id::text;
 delete from public.gen_documents d
 where d.data->>'owner_uid'=p_user_id::text or d.data->>'user_id'=p_user_id::text
  or d.data->>'author_uid'=p_user_id::text or d.data->>'sender_uid'=p_user_id::text
  or d.data->>'created_by'=p_user_id::text
  or left(d.path,length('users/'||p_user_id::text||'/'))='users/'||p_user_id::text||'/'
  or exists(select 1 from unnest(channel_ids) c where left(d.path,length('channels/'||c))='channels/'||c)
  or exists(select 1 from unnest(content_ids) c where left(d.path,length('content/'||c))='content/'||c);
 get diagnostics n=row_count; return n;
end $function$;

revoke all on function public.genzvid_claim_account_deletions(integer) from public,anon,authenticated;
revoke all on function public.genzvid_set_account_deletion_state(uuid,text,text,jsonb) from public,anon,authenticated;
revoke all on function public.genzvid_record_telegram_asset(uuid,text,bigint,text,text) from public,anon,authenticated;
revoke all on function public.genzvid_deletion_revoke_telegram_assets(uuid) from public,anon,authenticated;
revoke all on function public.genzvid_deletion_list_telegram_messages(uuid) from public,anon,authenticated;
revoke all on function public.genzvid_deletion_list_storage_objects(uuid,uuid,integer) from public,anon,authenticated;
revoke all on function public.genzvid_delete_user_documents(uuid) from public,anon,authenticated;
grant execute on function public.genzvid_claim_account_deletions(integer) to service_role;
grant execute on function public.genzvid_set_account_deletion_state(uuid,text,text,jsonb) to service_role;
grant execute on function public.genzvid_record_telegram_asset(uuid,text,bigint,text,text) to service_role;
grant execute on function public.genzvid_deletion_revoke_telegram_assets(uuid) to service_role;
grant execute on function public.genzvid_deletion_list_telegram_messages(uuid) to service_role;
grant execute on function public.genzvid_deletion_list_storage_objects(uuid,uuid,integer) to service_role;
grant execute on function public.genzvid_delete_user_documents(uuid) to service_role;
grant execute on function public.genzvid_telegram_asset_active(text) to anon,authenticated;
