-- This import helper is private and has no client/API grants.
create index if not exists gen_docs_channel_youtube on public.gen_documents((data->>'channel_id'),(data->>'youtube_id')) where collection_path='content';
create table if not exists gen_private.youtube_import_baseline(path text primary key,payload_hash text not null);
alter table gen_private.youtube_import_baseline enable row level security;
revoke all on gen_private.youtube_import_baseline from public,anon,authenticated;
create policy youtube_baseline_server_only on gen_private.youtube_import_baseline for all to public using(false) with check(false);
insert into gen_private.youtube_import_baseline
 select d.path,md5(d.data::text) from public.gen_documents d join public.gen_documents c on c.collection_path='channels' and c.data->>'handle'='tseries' and d.data->>'channel_id'=c.document_id where d.collection_path='content' on conflict do nothing;
create or replace function gen_private.import_youtube_batch(payload jsonb) returns jsonb language plpgsql security invoker set search_path='' as $$
declare target record;v jsonb;d jsonb;key text;existing text;added integer:=0;skipped integer:=0;stamp bigint:=floor(extract(epoch from now())*1000);begin
 perform pg_advisory_xact_lock(704836209);
 if jsonb_typeof(payload)<>'array' or jsonb_array_length(payload)>1000 then raise exception 'Invalid import batch';end if;
 if pg_database_size(current_database())>420*1024*1024 then raise exception 'Storage safety limit reached';end if;
 select document_id,data into strict target from public.gen_documents where collection_path='channels' and data->>'handle'='tseries';
 if not exists(select 1 from gen_private.firebase_identities f where f.claimed_by::text=target.data->>'owner_uid' and f.enabled) then raise exception 'Destination ownership changed; review required';end if;
 for v in select value from jsonb_array_elements(payload) loop
  d:=v->'data';
  if d->>'youtube_id' !~ '^[A-Za-z0-9_-]{11}$' or d->>'kind' not in ('video','short') or d->>'visibility'<>'public' or d->>'imported_youtube'<>'true' or d->>'media_url'<>'https://www.youtube.com/watch?v='||(d->>'youtube_id') or length(d->>'title')=0 then raise exception 'Invalid video metadata';end if;
  key:='yt_'||substr(encode(extensions.digest(target.document_id,'sha256'),'hex'),1,12)||'_'||(d->>'youtube_id');
  select document_id into existing from public.gen_documents where collection_path='content' and data->>'channel_id'=target.document_id and data->>'youtube_id'=d->>'youtube_id' limit 1;
  if existing is not null then skipped:=skipped+1;continue;end if;
  if exists(select 1 from public.gen_documents where path='content/'||key) then raise exception 'Deterministic ID collision: nothing overwritten';end if;
  d:=d||jsonb_build_object('owner_uid',target.data->>'owner_uid','channel_id',target.document_id,'channel_name',target.data->>'name');
  insert into public.gen_documents(path,collection_path,document_id,data) values
   ('content/'||key,'content',key,d),
   ('channels/'||target.document_id||'/feed/'||key,'channels/'||target.document_id||'/feed',key,jsonb_build_object('channel_id',target.document_id,'kind',d->>'kind','created',d->'created')),
   ('catalog/'||key,'catalog',key,jsonb_build_object('channel_id',target.document_id,'kind',d->>'kind','listed_at',stamp));
  added:=added+1;
 end loop;
 if pg_database_size(current_database())>450*1024*1024 then raise exception 'Storage safety limit reached; batch rolled back';end if;
 return jsonb_build_object('new_videos',added,'skipped',skipped,'database_bytes',pg_database_size(current_database()));
end $$;
revoke all on function gen_private.import_youtube_batch(jsonb) from public,anon,authenticated;
