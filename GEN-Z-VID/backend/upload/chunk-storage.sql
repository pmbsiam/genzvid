begin;
create table gen_private.telegram_uploads(
 id uuid primary key default gen_random_uuid(),owner_uid uuid not null references auth.users(id) on delete cascade,
 channel_id text not null,name text not null,mime text not null,kind text not null,
 bytes bigint not null check(bytes between 1 and 2147483648),fingerprint text not null check(fingerprint ~ '^[a-f0-9]{64}$'),
 chunk_size integer not null default 19922944,total_chunks integer not null check(total_chunks between 1 and 108),
 state text not null default 'uploading' check(state in ('uploading','complete','aborted')),
 manifest_file_id text,manifest_hash text,created_at timestamptz not null default now(),expires_at timestamptz not null default now()+interval '24 hours'
);
create table gen_private.telegram_upload_parts(
 upload_id uuid not null references gen_private.telegram_uploads(id) on delete cascade,part_index integer not null,
 bytes integer not null,sha256 text not null check(sha256 ~ '^[a-f0-9]{64}$'),lease uuid not null default gen_random_uuid(),
 claimed_at timestamptz not null default now(),file_id text,message_id bigint,state text not null default 'pending' check(state in ('pending','complete')),
 primary key(upload_id,part_index)
);
alter table gen_private.telegram_uploads enable row level security;
alter table gen_private.telegram_upload_parts enable row level security;
revoke all on gen_private.telegram_uploads,gen_private.telegram_upload_parts from public,anon,authenticated,service_role;
create index telegram_upload_owner on gen_private.telegram_uploads(owner_uid,created_at);
create or replace function gen_private.telegram_upload_command(action_name text,args jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u gen_private.telegram_uploads; p gen_private.telegram_upload_parts; actor uuid; idx integer; expected integer; result jsonb;
begin
 if action_name='begin' then
  actor:=(args->>'uid')::uuid;
  if not exists(select 1 from public.gen_documents where path='channels/'||(args->>'channel') and data->>'owner_uid'=actor::text) then raise exception 'Not authorized' using errcode='42501';end if;
  if length(args->>'name') not between 1 and 120 or args->>'mime' not in ('video/mp4','video/webm','video/quicktime','audio/mpeg','audio/mp4','audio/ogg','audio/wav','audio/webm') or (args->>'bytes')::bigint not between 1 and 2147483648 or args->>'fingerprint' !~ '^[a-f0-9]{64}$' then raise exception 'Invalid upload' using errcode='22023';end if;
  perform pg_advisory_xact_lock(hashtextextended('telegram-upload:'||actor::text,0));
  update gen_private.telegram_uploads set state='aborted' where owner_uid=actor and state='uploading' and expires_at<=now();
  select * into u from gen_private.telegram_uploads where owner_uid=actor and channel_id=args->>'channel' and fingerprint=args->>'fingerprint' and bytes=(args->>'bytes')::bigint and state<>'aborted' order by created_at desc limit 1;
  if u.id is null then
   if (select count(*) from gen_private.telegram_uploads where owner_uid=actor and state='uploading')>=3 or (select count(*) from gen_private.telegram_uploads where owner_uid=actor and created_at>now()-interval '1 day')>=20 then raise exception 'Upload quota' using errcode='54000';end if;
   insert into gen_private.telegram_uploads(owner_uid,channel_id,name,mime,kind,bytes,fingerprint,total_chunks)
    values(actor,args->>'channel',args->>'name',args->>'mime',case when args->>'mime' like 'video/%' then 'video' else 'audio' end,(args->>'bytes')::bigint,args->>'fingerprint',ceil((args->>'bytes')::numeric/19922944)::integer) returning * into u;
  end if;
 else
  select * into u from gen_private.telegram_uploads where id=(args->>'id')::uuid for update;
  if u.id is null then raise exception 'Upload unavailable' using errcode='42501';end if;
  if action_name='asset' then
   if u.state<>'complete' then raise exception 'Incomplete upload' using errcode='42501';end if;
  else
   if u.owner_uid::text is distinct from args->>'uid' or u.channel_id is distinct from args->>'channel' or not exists(select 1 from public.gen_documents where path='channels/'||u.channel_id and data->>'owner_uid'=u.owner_uid::text) then raise exception 'Not authorized' using errcode='42501';end if;
   if u.state='aborted' or (u.state='uploading' and u.expires_at<=now()) then raise exception 'Upload expired' using errcode='42501';end if;
  end if;
 end if;
 if action_name='claim' then
  if u.state<>'uploading' then raise exception 'Already complete' using errcode='22023';end if;
  idx:=(args->>'index')::integer;expected:=least(u.chunk_size,u.bytes-idx::bigint*u.chunk_size)::integer;
  if idx<0 or idx>=u.total_chunks or (args->>'bytes')::integer<>expected or args->>'sha256' !~ '^[a-f0-9]{64}$' then raise exception 'Invalid part' using errcode='22023';end if;
  select * into p from gen_private.telegram_upload_parts where upload_id=u.id and part_index=idx for update;
  if p.upload_id is not null then
   if p.sha256<>args->>'sha256' then raise exception 'Different file part' using errcode='23505';end if;
   if p.state='complete' then return jsonb_build_object('done',true,'index',idx);end if;
   if p.claimed_at>now()-interval '180 seconds' then return jsonb_build_object('busy',true);end if;
   update gen_private.telegram_upload_parts set lease=gen_random_uuid(),claimed_at=now() where upload_id=u.id and part_index=idx returning * into p;
  else
   insert into gen_private.telegram_upload_parts(upload_id,part_index,bytes,sha256) values(u.id,idx,expected,args->>'sha256') returning * into p;
  end if;
  return jsonb_build_object('lease',p.lease,'index',idx);
 elsif action_name='part' then
  update gen_private.telegram_upload_parts set state='complete',file_id=args->>'file_id',message_id=(args->>'message_id')::bigint
   where upload_id=u.id and part_index=(args->>'index')::integer and lease=(args->>'lease')::uuid and state='pending' and length(args->>'file_id') between 1 and 2000 and (args->>'message_id')::bigint>0 returning * into p;
  if p.upload_id is null then raise exception 'Part lease expired' using errcode='42501';end if;
 elsif action_name in ('prepare','finalize') then
  if (select count(*) from gen_private.telegram_upload_parts where upload_id=u.id and state='complete')<>u.total_chunks or (select coalesce(sum(bytes),0) from gen_private.telegram_upload_parts where upload_id=u.id and state='complete')<>u.bytes then raise exception 'Upload incomplete' using errcode='22023';end if;
  if action_name='finalize' and u.state='uploading' then
   if length(args->>'manifest_file_id') not between 1 and 2000 or args->>'manifest_hash' !~ '^[a-f0-9]{64}$' then raise exception 'Invalid manifest' using errcode='22023';end if;
   update gen_private.telegram_uploads set state='complete',manifest_file_id=args->>'manifest_file_id',manifest_hash=args->>'manifest_hash' where id=u.id returning * into u;
  end if;
 elsif action_name not in ('begin','load','asset','claim','part') then raise exception 'Unknown action' using errcode='22023';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('index',part_index,'bytes',bytes,'sha256',sha256,'file_id',file_id,'state',state) order by part_index),'[]') into result from gen_private.telegram_upload_parts where upload_id=u.id;
 return to_jsonb(u)||jsonb_build_object('parts',result);
end $$;
revoke all on function gen_private.telegram_upload_command(text,jsonb) from public,anon,authenticated;
grant usage on schema gen_private to service_role;
grant execute on function gen_private.telegram_upload_command(text,jsonb) to service_role;
create function public.gen_telegram_upload(action_name text,args jsonb) returns jsonb language sql security invoker set search_path='' as $$select gen_private.telegram_upload_command(action_name,args)$$;
revoke all on function public.gen_telegram_upload(text,jsonb) from public,anon,authenticated;
grant execute on function public.gen_telegram_upload(text,jsonb) to service_role;
commit;
