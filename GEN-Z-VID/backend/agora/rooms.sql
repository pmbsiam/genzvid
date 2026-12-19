begin;
create table gen_private.rtc_rooms(id uuid primary key default gen_random_uuid(),owner_uid uuid not null references auth.users(id) on delete cascade,channel_id text not null,chat_id text,title text not null check(length(title) between 1 and 140),mode text not null check(mode in ('group_audio','group_video','live_audio','live_video')),state text not null default 'live' check(state in ('live','ended')),created_at timestamptz not null default now(),ended_at timestamptz);
create table gen_private.rtc_members(room_id uuid not null references gen_private.rtc_rooms(id) on delete cascade,channel_id text not null,owner_uid uuid not null references auth.users(id) on delete cascade,agora_uid integer generated always as identity,client_session uuid not null,role text not null check(role in ('publisher','audience')),requested boolean not null default false,blocked boolean not null default false,muted boolean not null default false,touched_at timestamptz not null default now(),primary key(room_id,channel_id),unique(agora_uid));
create table gen_private.rtc_declines(room_id uuid not null references gen_private.rtc_rooms(id) on delete cascade,channel_id text not null,primary key(room_id,channel_id));
create table gen_private.rtc_requests(owner_uid uuid not null,created_at timestamptz not null default now());
alter table gen_private.rtc_rooms enable row level security;alter table gen_private.rtc_members enable row level security;alter table gen_private.rtc_requests enable row level security;alter table gen_private.rtc_declines enable row level security;
revoke all on gen_private.rtc_rooms,gen_private.rtc_members,gen_private.rtc_requests,gen_private.rtc_declines from public,anon,authenticated,service_role;
create index rtc_room_owner on gen_private.rtc_rooms(owner_uid,created_at);create index rtc_room_members_uid on gen_private.rtc_members(owner_uid,room_id);create index rtc_request_uid on gen_private.rtc_requests(owner_uid,created_at);
create function gen_private.rtc_chat_member(cid text,chat text,uid uuid) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.gen_documents c where c.path='channels/'||cid and c.data->>'owner_uid'=uid::text) and exists(select 1 from public.gen_documents d where d.path='chats/'||chat and d.data->>'mode'='group' and (d.data->>'owner'=cid or exists(select 1 from public.gen_documents m where m.path='room_members/'||chat||'__'||cid and m.data->>'room'=chat and m.data->>'channel'=cid)))
$$;
revoke all on function gen_private.rtc_chat_member(text,text,uuid) from public,anon,authenticated;
create function gen_private.rtc_command(action_name text,args jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=(args->>'uid')::uuid;cid text:=args->>'channel';r gen_private.rtc_rooms;m gen_private.rtc_members;target gen_private.rtc_members;list jsonb;wanted text;
begin
 if actor is null or not exists(select 1 from public.gen_documents where path='channels/'||cid and data->>'owner_uid'=actor::text) then raise exception 'Not authorized' using errcode='42501';end if;
 perform pg_advisory_xact_lock(hashtextextended('rtc-requests:'||actor::text,0));
 delete from gen_private.rtc_requests where created_at<now()-interval '2 minutes';
 if (select count(*) from gen_private.rtc_requests where owner_uid=actor and created_at>now()-interval '1 minute')>=40 then raise exception 'Request quota' using errcode='54000';end if;
 insert into gen_private.rtc_requests(owner_uid) values(actor);
 if action_name not in ('groups','list','incoming') and (args->>'session' is null or args->>'session' !~ '^[0-9a-fA-F-]{36}$') then raise exception 'Session required' using errcode='22023';end if;
 if action_name='incoming' then select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'mode',x.mode)),'[]') into list from gen_private.rtc_rooms x where x.state='live' and x.mode like 'group_%' and x.owner_uid<>actor and x.created_at>now()-interval '65 seconds' and gen_private.rtc_chat_member(cid,x.chat_id,actor) and not exists(select 1 from gen_private.rtc_declines d where d.room_id=x.id and d.channel_id=cid) and not exists(select 1 from gen_private.rtc_members invited_member where invited_member.room_id=x.id and invited_member.channel_id=cid and (invited_member.blocked or invited_member.touched_at>now()-interval '90 seconds'));return list;
 elsif action_name='groups' then select coalesce(jsonb_agg(jsonb_build_object('id',d.document_id,'name',d.data->>'name')),'[]') into list from public.gen_documents d where d.collection_path='chats' and gen_private.rtc_chat_member(cid,d.document_id,actor);return list;
 elsif action_name='list' then
  select coalesce(jsonb_agg(to_jsonb(q)),'[]') into list from (select x.id,x.title,x.mode,x.channel_id,x.created_at from gen_private.rtc_rooms x where x.state='live' and (x.mode like 'live_%' or gen_private.rtc_chat_member(cid,x.chat_id,actor)) order by x.created_at desc limit 100) q;return list;
 elsif action_name='create' then
  wanted:=args->>'mode';
  if wanted not in ('group_audio','group_video','live_audio','live_video') or length(args->>'title') not between 1 and 140 then raise exception 'Invalid room' using errcode='22023';end if;
  if wanted like 'group_%' and not gen_private.rtc_chat_member(cid,args->>'chat',actor) then raise exception 'Group membership required' using errcode='42501';end if;
  if wanted like 'group_%' then perform pg_advisory_xact_lock(hashtextextended('rtc-chat:'||(args->>'chat'),0));select * into r from gen_private.rtc_rooms x where x.chat_id=args->>'chat' and x.state='live' and exists(select 1 from gen_private.rtc_members z where z.room_id=x.id and z.touched_at>now()-interval '90 seconds') limit 1;if r.id is not null then return gen_private.rtc_command('join',args||jsonb_build_object('id',r.id))||jsonb_build_object('existing',true);end if;update gen_private.rtc_rooms x set state='ended',ended_at=now() where x.chat_id=args->>'chat' and x.state='live';end if;
  if (select count(*) from gen_private.rtc_rooms where owner_uid=actor and state='live')>=2 or (select count(*) from gen_private.rtc_rooms where owner_uid=actor and created_at>now()-interval '1 day')>=20 then raise exception 'Room quota' using errcode='54000';end if;
  insert into gen_private.rtc_rooms(owner_uid,channel_id,chat_id,title,mode) values(actor,cid,case when wanted like 'group_%' then args->>'chat' else null end,args->>'title',wanted) returning * into r;
  insert into gen_private.rtc_members(room_id,channel_id,owner_uid,client_session,role) values(r.id,cid,actor,(args->>'session')::uuid,'publisher') returning * into m;
 else
  select * into r from gen_private.rtc_rooms where id=(args->>'id')::uuid for update;
  if r.id is null or r.state<>'live' then raise exception 'Room ended' using errcode='42501';end if;
  if r.mode like 'group_%' and not gen_private.rtc_chat_member(cid,r.chat_id,actor) then raise exception 'Group membership required' using errcode='42501';end if;
  select * into m from gen_private.rtc_members where room_id=r.id and channel_id=cid;
  if m.blocked then raise exception 'Removed from room' using errcode='42501';end if;
  if action_name='decline' then insert into gen_private.rtc_declines values(r.id,cid) on conflict do nothing;return jsonb_build_object('declined',true);end if;
  if m.room_id is not null and m.client_session is distinct from (args->>'session')::uuid and (action_name<>'join' or m.touched_at>now()-interval '90 seconds') then raise exception 'Already joined on another device' using errcode='55006';end if;
  if action_name='join' then
   if m.room_id is null then
    if (select count(*) from gen_private.rtc_members where room_id=r.id and not blocked and touched_at>now()-interval '90 seconds')>=100 then raise exception 'Room full' using errcode='54000';end if;
    if r.mode like 'group_%' and (select count(*) from gen_private.rtc_members where room_id=r.id and touched_at>now()-interval '90 seconds')>=6 then raise exception 'Group call full' using errcode='54000';end if;
    insert into gen_private.rtc_members(room_id,channel_id,owner_uid,client_session,role) values(r.id,cid,actor,(args->>'session')::uuid,case when r.mode like 'group_%' or r.owner_uid=actor then 'publisher' else 'audience' end) returning * into m;
   elsif r.mode like 'group_%' and m.touched_at<=now()-interval '90 seconds' and (select count(*) from gen_private.rtc_members where room_id=r.id and channel_id<>cid and touched_at>now()-interval '90 seconds')>=6 then raise exception 'Group call full' using errcode='54000';end if;
  elsif m.room_id is null then raise exception 'Join required' using errcode='42501';end if;
  if action_name='join' then update gen_private.rtc_members set client_session=(args->>'session')::uuid where room_id=r.id and channel_id=cid returning * into m;insert into gen_private.rtc_declines values(r.id,cid) on conflict do nothing;end if;
  if r.mode like 'group_%' and m.touched_at<=now()-interval '90 seconds' and (select count(*) from gen_private.rtc_members where room_id=r.id and channel_id<>cid and touched_at>now()-interval '90 seconds')>=6 then raise exception 'Group call full' using errcode='54000';end if;
  if r.mode like 'live_%' and m.role='publisher' and m.touched_at<=now()-interval '90 seconds' and (select count(*) from gen_private.rtc_members where room_id=r.id and role='publisher' and channel_id<>cid and not blocked and touched_at>now()-interval '90 seconds')>=6 then update gen_private.rtc_members set role='audience' where room_id=r.id and channel_id=cid returning * into m;end if;
  if action_name='request' and r.mode like 'live_%' and m.role='audience' then update gen_private.rtc_members set requested=true where room_id=r.id and channel_id=cid returning * into m;
  elsif action_name in ('promote','demote','kick','mute','unmute') then
   if r.owner_uid<>actor or r.mode not like 'live_%' or args->>'target'=r.channel_id then raise exception 'Host required' using errcode='42501';end if;
   select * into target from gen_private.rtc_members where room_id=r.id and channel_id=args->>'target';if target.room_id is null then raise exception 'Member unavailable' using errcode='22023';end if;
   if action_name='promote' and target.role<>'publisher' and (select count(*) from gen_private.rtc_members where room_id=r.id and role='publisher' and not blocked and touched_at>now()-interval '90 seconds')>=6 then raise exception 'Stage full' using errcode='54000';end if;
   update gen_private.rtc_members set role=case when action_name='promote' then 'publisher' when action_name='demote' then 'audience' else role end,requested=case when action_name in ('promote','demote') then false else requested end,blocked=case when action_name='kick' then true else blocked end,muted=case when action_name='mute' then true when action_name='unmute' then false else muted end where room_id=r.id and channel_id=args->>'target';
  elsif action_name='end' then
   if r.owner_uid<>actor or r.mode not like 'live_%' then raise exception 'Live host required' using errcode='42501';end if;
   update gen_private.rtc_rooms set state='ended',ended_at=now() where id=r.id returning * into r;
  elsif action_name='leave' then update gen_private.rtc_members set touched_at=now()-interval '91 seconds' where room_id=r.id and channel_id=cid;if r.mode like 'group_%' and not exists(select 1 from gen_private.rtc_members where room_id=r.id and touched_at>now()-interval '90 seconds') then update gen_private.rtc_rooms set state='ended',ended_at=now() where id=r.id returning * into r;end if;
  elsif action_name not in ('join','state','token','request','promote','demote','kick','mute','unmute','end','leave') then raise exception 'Unknown action' using errcode='22023';end if;
 end if;
 if action_name<>'leave' then update gen_private.rtc_members set touched_at=now() where room_id=r.id and channel_id=cid returning * into m;end if;
 select coalesce(jsonb_agg(jsonb_build_object('channel',x.channel_id,'name',coalesce(d.data->>'name','Channel'),'agoraUid',x.agora_uid,'role',x.role,'requested',x.requested,'muted',x.muted,'blocked',x.blocked)),'[]') into list from gen_private.rtc_members x left join public.gen_documents d on d.path='channels/'||x.channel_id where x.room_id=r.id and x.touched_at>now()-interval '90 seconds';
 return jsonb_build_object('id',r.id,'title',r.title,'mode',r.mode,'state',r.state,'host',r.channel_id,'channelName','gz_'||replace(r.id::text,'-',''),'owner',r.owner_uid=actor,'member',jsonb_build_object('agoraUid',m.agora_uid,'role',m.role,'muted',m.muted),'members',list);
end $$;
revoke all on function gen_private.rtc_command(text,jsonb) from public,anon,authenticated;
grant usage on schema gen_private to service_role;grant execute on function gen_private.rtc_command(text,jsonb) to service_role;
create function public.gen_rtc_room(action_name text,args jsonb) returns jsonb language sql security invoker set search_path='' as $$select gen_private.rtc_command(action_name,args)$$;
revoke all on function public.gen_rtc_room(text,jsonb) from public,anon,authenticated;grant execute on function public.gen_rtc_room(text,jsonb) to service_role;
commit;

begin;
create function gen_private.rtc_personal(call_id text,cid text,actor uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare c jsonb;a jsonb;b jsonb;
begin
 if actor is null or not exists(select 1 from public.gen_documents where path='channels/'||cid and data->>'owner_uid'=actor::text) then raise exception 'Not authorized' using errcode='42501';end if;
 select data into c from public.gen_documents where path='calls/'||call_id;
 if c is null or c->>'status'<>'accepted' or cid not in (c->>'caller_channel',c->>'callee_channel') or actor::text not in (c->>'caller_uid',c->>'callee_uid') or c->>'room'<>'zc_'||call_id then raise exception 'Call inactive' using errcode='42501';end if;
 if not exists(select 1 from public.gen_documents where path='links/'||(c->>'caller_channel')||'__'||(c->>'callee_channel')) or not exists(select 1 from public.gen_documents where path='links/'||(c->>'callee_channel')||'__'||(c->>'caller_channel')) then raise exception 'Mutual membership required' using errcode='42501';end if;
 select data into a from public.gen_documents where path='call_locks/'||(c->>'caller_channel');select data into b from public.gen_documents where path='call_locks/'||(c->>'callee_channel');
 if a->>'call_id' is distinct from call_id or b->>'call_id' is distinct from call_id or gen_private.ts(a->'touched_at')<gen_private.ms()-90000 or gen_private.ts(b->'touched_at')<gen_private.ms()-90000 then raise exception 'Call expired' using errcode='42501';end if;
 perform pg_advisory_xact_lock(hashtextextended('rtc-requests:'||actor::text,0));
 if (select count(*) from gen_private.rtc_requests where owner_uid=actor and created_at>now()-interval '1 minute')>=40 then raise exception 'Request quota' using errcode='54000';end if;
 insert into gen_private.rtc_requests(owner_uid) values(actor);
 return jsonb_build_object('roomId',c->>'room','userId',cid,'streamId',(c->>'room')||'_'||cid,'kind',c->>'kind');
end $$;
revoke all on function gen_private.rtc_personal(text,text,uuid) from public,anon,authenticated;grant execute on function gen_private.rtc_personal(text,text,uuid) to service_role;
create function public.gen_rtc_personal(call_id text,cid text,actor uuid) returns jsonb language sql security invoker set search_path='' as $$select gen_private.rtc_personal(call_id,cid,actor)$$;
revoke all on function public.gen_rtc_personal(text,text,uuid) from public,anon,authenticated;grant execute on function public.gen_rtc_personal(text,text,uuid) to service_role;
commit;

begin;
create table gen_private.rtc_call_archives(call_id text primary key,caller_uid text,callee_uid text,lease uuid not null default gen_random_uuid(),touched_at timestamptz not null default now(),message_id bigint);
alter table gen_private.rtc_call_archives enable row level security;revoke all on gen_private.rtc_call_archives from public,anon,authenticated,service_role;
create function gen_private.rtc_archive(action_name text,call_id text,cid text,actor uuid,lease_value uuid default null,message_value bigint default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare c jsonb;r gen_private.rtc_call_archives;
begin
 if actor is null or call_id !~ '^[A-Za-z0-9_-]{1,100}$' or not exists(select 1 from public.gen_documents where path='channels/'||cid and data->>'owner_uid'=actor::text) then raise exception 'Not authorized' using errcode='42501';end if;
 select data into c from public.gen_documents where path='calls/'||call_id;
 if c is null or c->>'status' not in ('ended','cancelled','rejected','busy','missed','failed') or cid not in (c->>'caller_channel',c->>'callee_channel') or actor::text not in (c->>'caller_uid',c->>'callee_uid') then raise exception 'Not authorized' using errcode='42501';end if;
 perform pg_advisory_xact_lock(hashtextextended('call-archive:'||call_id,0));select * into r from gen_private.rtc_call_archives x where x.call_id=rtc_archive.call_id for update;
 if action_name='claim' then
  if r.message_id is not null then return jsonb_build_object('done',true);end if;
  if r.call_id is not null and r.touched_at>now()-interval '180 seconds' then return jsonb_build_object('busy',true);end if;
  insert into gen_private.rtc_call_archives(call_id,caller_uid,callee_uid) values(call_id,c->>'caller_uid',c->>'callee_uid') on conflict on constraint rtc_call_archives_pkey do update set lease=gen_random_uuid(),touched_at=now() returning * into r;
  return jsonb_build_object('lease',r.lease,'record',jsonb_build_object('schema','genzvid-call-history-v1','id',call_id,'from',c->>'caller_channel','to',c->>'callee_channel','type',c->>'kind','status',c->>'status','timestamp',c->'ended_at','durationSeconds',case when gen_private.ts(c->'accepted_at')>0 then greatest(0,floor((gen_private.ts(c->'ended_at')-gen_private.ts(c->'accepted_at'))/1000)) else 0 end));
 elsif action_name='complete' and r.lease=lease_value and message_value>0 then update gen_private.rtc_call_archives x set message_id=message_value where x.call_id=rtc_archive.call_id;return jsonb_build_object('done',true);end if;
 raise exception 'Archive claim invalid' using errcode='42501';
end $$;
revoke all on function gen_private.rtc_archive(text,text,text,uuid,uuid,bigint) from public,anon,authenticated;grant execute on function gen_private.rtc_archive(text,text,text,uuid,uuid,bigint) to service_role;
create function public.gen_rtc_archive(action_name text,call_id text,cid text,actor uuid,lease_value uuid default null,message_value bigint default null) returns jsonb language sql security invoker set search_path='' as $$select gen_private.rtc_archive(action_name,call_id,cid,actor,lease_value,message_value)$$;
revoke all on function public.gen_rtc_archive(text,text,text,uuid,uuid,bigint) from public,anon,authenticated;grant execute on function public.gen_rtc_archive(text,text,text,uuid,uuid,bigint) to service_role;
commit;

begin;
create index rtc_archive_caller_pending on gen_private.rtc_call_archives(caller_uid) where message_id is null;
create index rtc_archive_callee_pending on gen_private.rtc_call_archives(callee_uid) where message_id is null;
create function gen_private.queue_rtc_archive() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.collection_path='calls' and new.data->>'status' in ('ended','cancelled','rejected','busy','missed','failed') then
 insert into gen_private.rtc_call_archives(call_id,caller_uid,callee_uid,touched_at) values(new.document_id,new.data->>'caller_uid',new.data->>'callee_uid',now()-interval '181 seconds') on conflict do nothing;
 end if;return new;
end $$;
revoke all on function gen_private.queue_rtc_archive() from public,anon,authenticated;
create trigger queue_rtc_archive after insert or update on public.gen_documents for each row execute function gen_private.queue_rtc_archive();
create function gen_private.rtc_pending(actor uuid,cid text) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare result jsonb;
begin
 if actor is null or not exists(select 1 from public.gen_documents where path='channels/'||cid and data->>'owner_uid'=actor::text) then raise exception 'Not authorized' using errcode='42501';end if;
 select coalesce(jsonb_agg(q.call_id),'[]') into result from (select a.call_id from gen_private.rtc_call_archives a join public.gen_documents d on d.path='calls/'||a.call_id where a.message_id is null and actor::text in (a.caller_uid,a.callee_uid) and cid in (d.data->>'caller_channel',d.data->>'callee_channel') limit 5) q;return result;
end $$;
revoke all on function gen_private.rtc_pending(uuid,text) from public,anon,authenticated;grant execute on function gen_private.rtc_pending(uuid,text) to service_role;
create function public.gen_rtc_pending(actor uuid,cid text) returns jsonb language sql security invoker set search_path='' as $$select gen_private.rtc_pending(actor,cid)$$;
revoke all on function public.gen_rtc_pending(uuid,text) from public,anon,authenticated;grant execute on function public.gen_rtc_pending(uuid,text) to service_role;
commit;
