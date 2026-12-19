-- v46 additive upgrade: invitations, public channel live discovery, owner-only RTMP leases.
begin;
create table gen_private.rtc_invites(room_id uuid not null references gen_private.rtc_rooms(id) on delete cascade,channel_id text not null,inviter text not null,created_at timestamptz not null default now(),primary key(room_id,channel_id));
alter table gen_private.rtc_invites enable row level security;
revoke all on gen_private.rtc_invites from public,anon,authenticated,service_role;
create index rtc_invites_channel_time on gen_private.rtc_invites(channel_id,created_at);
create function gen_private.rtc_mutual(cid text,peer text) returns boolean language sql stable security definer set search_path='' as $$select cid<>peer and exists(select 1 from public.gen_documents where path='channels/'||peer) and exists(select 1 from public.gen_documents where path='links/'||cid||'__'||peer) and exists(select 1 from public.gen_documents where path='links/'||peer||'__'||cid)$$;
create function gen_private.rtc_access(cid text,rid uuid,actor uuid) returns boolean language sql stable security definer set search_path='' as $$select exists(select 1 from public.gen_documents where path='channels/'||cid and data->>'owner_uid'=actor::text) and exists(select 1 from gen_private.rtc_rooms r where r.id=rid and (gen_private.rtc_chat_member(cid,r.chat_id,actor) or (r.chat_id is null and (r.channel_id=cid or exists(select 1 from gen_private.rtc_invites i where i.room_id=rid and i.channel_id=cid)))))$$;
revoke all on function gen_private.rtc_mutual(text,text),gen_private.rtc_access(text,uuid,uuid) from public,anon,authenticated;
create or replace function gen_private.rtc_command(action_name text,args jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=(args->>'uid')::uuid;cid text:=args->>'channel';r gen_private.rtc_rooms;m gen_private.rtc_members;target gen_private.rtc_members;list jsonb;wanted text;invite text;
begin
 if actor is null or not exists(select 1 from public.gen_documents where path='channels/'||cid and data->>'owner_uid'=actor::text) then raise exception 'Not authorized' using errcode='42501';end if;
 perform pg_advisory_xact_lock(hashtextextended('rtc-requests:'||actor::text,0));
 delete from gen_private.rtc_requests where created_at<now()-interval '2 minutes';
 if (select count(*) from gen_private.rtc_requests where owner_uid=actor and created_at>now()-interval '1 minute')>=40 then raise exception 'Request quota' using errcode='54000';end if;
 insert into gen_private.rtc_requests(owner_uid) values(actor);
 if action_name not in ('groups','list','incoming') and (args->>'session' is null or args->>'session' !~ '^[0-9a-fA-F-]{36}$') then raise exception 'Session required' using errcode='22023';end if;
 if action_name='incoming' then select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'mode',x.mode)),'[]') into list from gen_private.rtc_rooms x where x.state='live' and (x.mode like 'group_%' or exists(select 1 from gen_private.rtc_invites live_invite where live_invite.room_id=x.id and live_invite.channel_id=cid)) and x.owner_uid<>actor and (x.created_at>now()-interval '65 seconds' or exists(select 1 from gen_private.rtc_invites i where i.room_id=x.id and i.channel_id=cid and i.created_at>now()-interval '65 seconds')) and gen_private.rtc_access(cid,x.id,actor) and not exists(select 1 from gen_private.rtc_declines d where d.room_id=x.id and d.channel_id=cid) and not exists(select 1 from gen_private.rtc_members invited_member where invited_member.room_id=x.id and invited_member.channel_id=cid and (invited_member.blocked or invited_member.touched_at>now()-interval '90 seconds'));return list;
 elsif action_name='groups' then select coalesce(jsonb_agg(jsonb_build_object('id',d.document_id,'name',d.data->>'name')),'[]') into list from public.gen_documents d where d.collection_path='chats' and gen_private.rtc_chat_member(cid,d.document_id,actor);return list;
 elsif action_name='list' then
  select coalesce(jsonb_agg(to_jsonb(q)),'[]') into list from (select x.id,x.title,x.mode,x.channel_id,x.created_at from gen_private.rtc_rooms x where x.state='live' and ((x.mode like 'live_%' and (x.owner_uid=actor or exists(select 1 from public.gen_documents visible_channel where visible_channel.path='channels/'||x.channel_id and coalesce(visible_channel.data->>'visibility','public')='public'))) or gen_private.rtc_access(cid,x.id,actor)) order by x.created_at desc limit 100) q;return list;
 elsif action_name='create' then
  wanted:=args->>'mode';
  if wanted not in ('group_audio','group_video','live_audio','live_video') or length(args->>'title') not between 1 and 140 then raise exception 'Invalid room' using errcode='22023';end if;
  if wanted like 'group_%' and coalesce(args->>'chat','')<>'' and not gen_private.rtc_chat_member(cid,args->>'chat',actor) then raise exception 'Group membership required' using errcode='42501';end if;
  if wanted like 'group_%' and coalesce(args->>'chat','')<>'' then perform pg_advisory_xact_lock(hashtextextended('rtc-chat:'||(args->>'chat'),0));select * into r from gen_private.rtc_rooms x where x.chat_id=args->>'chat' and x.state='live' and exists(select 1 from gen_private.rtc_members z where z.room_id=x.id and z.touched_at>now()-interval '90 seconds') limit 1;if r.id is not null then return gen_private.rtc_command('join',args||jsonb_build_object('id',r.id))||jsonb_build_object('existing',true);end if;update gen_private.rtc_rooms x set state='ended',ended_at=now() where x.chat_id=args->>'chat' and x.state='live';end if;
  if (select count(*) from gen_private.rtc_rooms where owner_uid=actor and state='live')>=2 or (select count(*) from gen_private.rtc_rooms where owner_uid=actor and created_at>now()-interval '1 day')>=20 then raise exception 'Room quota' using errcode='54000';end if;
  insert into gen_private.rtc_rooms(owner_uid,channel_id,chat_id,title,mode) values(actor,cid,case when wanted like 'group_%' then args->>'chat' else null end,args->>'title',wanted) returning * into r;
  insert into gen_private.rtc_members(room_id,channel_id,owner_uid,client_session,role) values(r.id,cid,actor,(args->>'session')::uuid,'publisher') returning * into m;
  if wanted like 'group_%' and coalesce(args->>'chat','')='' then
   if jsonb_typeof(args->'inviteChannels') is distinct from 'array' or jsonb_array_length(args->'inviteChannels') not between 1 and 5 then raise exception 'Choose up to five mutual channels' using errcode='22023';end if;
   for invite in select distinct jsonb_array_elements_text(args->'inviteChannels') loop
    if not gen_private.rtc_mutual(cid,invite) then raise exception 'Mutual member required' using errcode='42501';end if;
    insert into gen_private.rtc_invites(room_id,channel_id,inviter) values(r.id,invite,cid);
   end loop;
  end if;

 else
  select * into r from gen_private.rtc_rooms where id=(args->>'id')::uuid for update;
  if r.id is null or r.state<>'live' then raise exception 'Room ended' using errcode='42501';end if;
  if r.mode like 'live_%' and r.owner_uid<>actor and not exists(select 1 from public.gen_documents visible_channel where visible_channel.path='channels/'||r.channel_id and coalesce(visible_channel.data->>'visibility','public')='public') and not exists(select 1 from gen_private.rtc_invites i where i.room_id=r.id and i.channel_id=cid) then raise exception 'Private live invitation required' using errcode='42501';end if;
  if r.mode like 'group_%' and not gen_private.rtc_access(cid,r.id,actor) then raise exception 'Group membership required' using errcode='42501';end if;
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
  if action_name='invite' then
   if m.role<>'publisher' then raise exception 'Publisher required' using errcode='42501';end if;
   if jsonb_typeof(args->'inviteChannels') is distinct from 'array' or jsonb_array_length(args->'inviteChannels') not between 1 and 5 then raise exception 'Choose up to five mutual channels' using errcode='22023';end if;
   for invite in select distinct jsonb_array_elements_text(args->'inviteChannels') loop
    if not gen_private.rtc_mutual(cid,invite) then raise exception 'Mutual member required' using errcode='42501';end if;
    if r.chat_id is not null and not exists(select 1 from public.gen_documents d where d.path='channels/'||invite and gen_private.rtc_chat_member(invite,r.chat_id,(d.data->>'owner_uid')::uuid)) then raise exception 'Invite a group member' using errcode='42501';end if;
    if r.chat_id is null and r.mode like 'group_%' and not exists(select 1 from gen_private.rtc_invites i where i.room_id=r.id and i.channel_id=invite) and (select count(*) from gen_private.rtc_invites i where i.room_id=r.id)>=5 then raise exception 'Group invitation limit' using errcode='54000';end if;
    insert into gen_private.rtc_invites(room_id,channel_id,inviter) values(r.id,invite,cid) on conflict(room_id,channel_id) do update set created_at=now(),inviter=excluded.inviter;
    delete from gen_private.rtc_declines d where d.room_id=r.id and d.channel_id=invite;
   end loop;
  elsif action_name='request' and r.mode like 'live_%' and m.role='audience' then update gen_private.rtc_members set requested=true where room_id=r.id and channel_id=cid returning * into m;
  elsif action_name in ('promote','demote','kick','mute','unmute') then
   if r.owner_uid<>actor or r.mode not like 'live_%' or args->>'target'=r.channel_id then raise exception 'Host required' using errcode='42501';end if;
   select * into target from gen_private.rtc_members where room_id=r.id and channel_id=args->>'target';if target.room_id is null then raise exception 'Member unavailable' using errcode='22023';end if;
   if action_name='promote' and target.role<>'publisher' and (select count(*) from gen_private.rtc_members where room_id=r.id and role='publisher' and not blocked and touched_at>now()-interval '90 seconds')>=6 then raise exception 'Stage full' using errcode='54000';end if;
   update gen_private.rtc_members set role=case when action_name='promote' then 'publisher' when action_name='demote' then 'audience' else role end,requested=case when action_name in ('promote','demote') then false else requested end,blocked=case when action_name='kick' then true else blocked end,muted=case when action_name='mute' then true when action_name='unmute' then false else muted end where room_id=r.id and channel_id=args->>'target';
  elsif action_name='end' then
   if r.owner_uid<>actor or r.mode not like 'live_%' then raise exception 'Live host required' using errcode='42501';end if;
   update gen_private.rtc_rooms set state='ended',ended_at=now() where id=r.id returning * into r;
  elsif action_name='leave' then update gen_private.rtc_members set touched_at=now()-interval '91 seconds' where room_id=r.id and channel_id=cid;if r.mode like 'group_%' and not exists(select 1 from gen_private.rtc_members where room_id=r.id and touched_at>now()-interval '90 seconds') then update gen_private.rtc_rooms set state='ended',ended_at=now() where id=r.id returning * into r;end if;
  elsif action_name not in ('join','state','token','request','promote','demote','kick','mute','unmute','invite','end','leave') then raise exception 'Unknown action' using errcode='22023';end if;
 end if;
 if action_name<>'leave' then update gen_private.rtc_members set touched_at=now() where room_id=r.id and channel_id=cid returning * into m;end if;
 select coalesce(jsonb_agg(jsonb_build_object('channel',x.channel_id,'name',coalesce(d.data->>'name','Channel'),'logo',d.data->>'logo','agoraUid',x.agora_uid,'role',x.role,'requested',x.requested,'muted',x.muted,'blocked',x.blocked)),'[]') into list from gen_private.rtc_members x left join public.gen_documents d on d.path='channels/'||x.channel_id where x.room_id=r.id and x.touched_at>now()-interval '90 seconds';
 return jsonb_build_object('id',r.id,'title',r.title,'mode',r.mode,'state',r.state,'host',r.channel_id,'channelName','gz_'||replace(r.id::text,'-',''),'owner',r.owner_uid=actor,'chatId',r.chat_id,'member',jsonb_build_object('agoraUid',m.agora_uid,'role',m.role,'muted',m.muted),'members',list);
end $$;

create function gen_private.rtc_discovery(cid text) returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') from (select r.id,r.title,r.mode,r.channel_id,d.data->>'name' as name,d.data->>'logo' as logo from gen_private.rtc_rooms r join public.gen_documents d on d.path='channels/'||r.channel_id where r.state='live' and r.mode like 'live_%' and (cid='' or r.channel_id=cid) and coalesce(d.data->>'visibility','public')='public' and exists(select 1 from gen_private.rtc_members m where m.room_id=r.id and m.channel_id=r.channel_id and not m.blocked and m.touched_at>now()-interval '90 seconds') order by r.created_at desc limit 100) q
$$;
create function public.gen_rtc_discovery(cid text default '') returns jsonb language sql security invoker set search_path='' as $$select gen_private.rtc_discovery(cid)$$;
revoke all on function gen_private.rtc_discovery(text),public.gen_rtc_discovery(text) from public,anon,authenticated;grant execute on function gen_private.rtc_discovery(text),public.gen_rtc_discovery(text) to service_role;
create function gen_private.rtc_people(actor uuid,cid text) returns jsonb language plpgsql stable security definer set search_path='' as $$declare result jsonb;begin
 if actor is null or not exists(select 1 from public.gen_documents where path='channels/'||cid and data->>'owner_uid'=actor::text) then raise exception 'Not authorized' using errcode='42501';end if;
 select coalesce(jsonb_agg(to_jsonb(q)),'[]') into result from (select d.document_id as id,d.data->>'name' as name,d.data->>'handle' as handle from public.gen_documents d where d.collection_path='channels' and gen_private.rtc_mutual(cid,d.document_id) limit 100) q;return result;end $$;
create function public.gen_rtc_people(actor uuid,cid text) returns jsonb language sql security invoker set search_path='' as $$select gen_private.rtc_people(actor,cid)$$;
revoke all on function gen_private.rtc_people(uuid,text),public.gen_rtc_people(uuid,text) from public,anon,authenticated;grant execute on function gen_private.rtc_people(uuid,text),public.gen_rtc_people(uuid,text) to service_role;
create table gen_private.rtc_ingress(room_id uuid primary key references gen_private.rtc_rooms(id) on delete cascade,agora_uid bigint generated always as identity(start with 1000000000),stream_key text,expires_at timestamptz,lease uuid not null default gen_random_uuid(),touched_at timestamptz not null default now());
alter table gen_private.rtc_ingress enable row level security;revoke all on gen_private.rtc_ingress from public,anon,authenticated,service_role;
create function gen_private.rtc_ingress_command(action_name text,args jsonb) returns jsonb language plpgsql security definer set search_path='' as $$declare r gen_private.rtc_rooms;k gen_private.rtc_ingress;begin
 select * into r from gen_private.rtc_rooms where id=(args->>'id')::uuid for update;
 if r.id is null or r.owner_uid::text is distinct from args->>'uid' or r.channel_id is distinct from args->>'channel' or r.mode not like 'live_%' then raise exception 'Host required' using errcode='42501';end if;
 if not exists(select 1 from gen_private.rtc_members m where m.room_id=r.id and m.channel_id=r.channel_id and m.client_session=(args->>'session')::uuid and m.touched_at>now()-interval '90 seconds') then raise exception 'Join as host first' using errcode='42501';end if;
 select * into k from gen_private.rtc_ingress where room_id=r.id;
 if action_name='claim' then
  if r.state<>'live' then raise exception 'Room ended' using errcode='42501';end if;
  if k.stream_key is null then
   if k.room_id is not null and k.touched_at>now()-interval '60 seconds' then raise exception 'Key request in progress' using errcode='55006';end if;
   insert into gen_private.rtc_ingress(room_id) values(r.id) on conflict(room_id) do update set lease=gen_random_uuid(),touched_at=now() returning * into k;
  end if;
 elsif action_name='save' then
  if k.lease::text is distinct from args->>'lease' or length(args->>'key') not between 8 and 2048 then raise exception 'Invalid lease' using errcode='42501';end if;
  update gen_private.rtc_ingress set stream_key=args->>'key',expires_at=now()+interval '1 hour' where room_id=r.id returning * into k;
 elsif action_name='clear' then update gen_private.rtc_ingress set stream_key=null,expires_at=null,touched_at=now()-interval '61 seconds' where room_id=r.id returning * into k;
 elsif action_name<>'get' then raise exception 'Unknown key action' using errcode='22023';end if;
 return jsonb_build_object('id',r.id,'channelName','gz_'||replace(r.id::text,'-',''),'ingressUid',k.agora_uid,'key',k.stream_key,'expiresAt',k.expires_at,'lease',k.lease);
end $$;
create function public.gen_rtc_ingress(action_name text,args jsonb) returns jsonb language sql security invoker set search_path='' as $$select gen_private.rtc_ingress_command(action_name,args)$$;
revoke all on function gen_private.rtc_ingress_command(text,jsonb),public.gen_rtc_ingress(text,jsonb) from public,anon,authenticated;grant execute on function gen_private.rtc_ingress_command(text,jsonb),public.gen_rtc_ingress(text,jsonb) to service_role;
commit;
