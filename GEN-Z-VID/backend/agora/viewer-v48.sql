-- v48: public audience-only watching, explicit speaker grants and ephemeral live state.
begin;
create table gen_private.rtc_speaker_grants(room_id uuid not null references gen_private.rtc_rooms(id) on delete cascade,channel_id text not null,created_at timestamptz not null default now(),primary key(room_id,channel_id));
alter table gen_private.rtc_speaker_grants enable row level security;revoke all on gen_private.rtc_speaker_grants from public,anon,authenticated,service_role;
create table gen_private.rtc_viewer_requests(room_id uuid references gen_private.rtc_rooms(id) on delete cascade,viewer_hash text not null,bucket timestamptz not null,requests integer not null default 1,primary key(room_id,viewer_hash,bucket));
alter table gen_private.rtc_viewer_requests enable row level security;revoke all on gen_private.rtc_viewer_requests from public,anon,authenticated,service_role;
create function gen_private.rtc_watch(rid uuid,fingerprint text) returns jsonb language plpgsql security definer set search_path='' as $$declare requests integer;r gen_private.rtc_rooms;c jsonb;begin
 select * into r from gen_private.rtc_rooms where id=rid and state='live' and mode like 'live_%';
 select data into c from public.gen_documents where path='channels/'||r.channel_id;
 if r.id is null or c is null or coalesce(c->>'visibility','public')<>'public' or not exists(select 1 from gen_private.rtc_members where room_id=rid and channel_id=r.channel_id and not blocked and touched_at>now()-interval '90 seconds') then raise exception 'Live unavailable' using errcode='42501';end if;
 if fingerprint !~ '^[a-f0-9]{64}$' then raise exception 'Invalid viewer identity' using errcode='22023';end if;
 delete from gen_private.rtc_viewer_requests where bucket<now()-interval '2 minutes';
 insert into gen_private.rtc_viewer_requests(room_id,viewer_hash,bucket) values(rid,fingerprint,date_trunc('minute',now())) on conflict(room_id,viewer_hash,bucket) do update set requests=rtc_viewer_requests.requests+1 returning rtc_viewer_requests.requests into requests;
 if requests>240 then raise exception 'Viewer request quota' using errcode='54000';end if;
 return jsonb_build_object('id',r.id,'title',r.title,'mode',r.mode,'host',r.channel_id,'name',c->>'name','handle',c->>'handle','logo',c->>'logo','channelName','gz_'||replace(r.id::text,'-',''));
end $$;
create function public.gen_rtc_watch(rid uuid,viewer_hash text) returns jsonb language sql security invoker set search_path='' as $$select gen_private.rtc_watch(rid,viewer_hash)$$;
revoke all on function gen_private.rtc_watch(uuid,text),public.gen_rtc_watch(uuid,text) from public,anon,authenticated;grant execute on function gen_private.rtc_watch(uuid,text),public.gen_rtc_watch(uuid,text) to service_role;
create function gen_private.rtc_v48_command(action_name text,args jsonb) returns jsonb language plpgsql security definer set search_path='' as $$declare r gen_private.rtc_rooms;m gen_private.rtc_members;target_id text;result jsonb;begin
 if action_name in ('speaker_access','allow_speaker','revoke_speaker','join_speaker') then
 select * into r from gen_private.rtc_rooms where id=(args->>'id')::uuid for update;
 if r.id is null or r.state<>'live' or r.mode not like 'live_%' or not exists(select 1 from public.gen_documents where path='channels/'||(args->>'channel') and data->>'owner_uid'=args->>'uid') then raise exception 'Not authorized' using errcode='42501';end if;
 if action_name='speaker_access' then return jsonb_build_object('allowed',r.channel_id=args->>'channel' or exists(select 1 from gen_private.rtc_speaker_grants where room_id=r.id and channel_id=args->>'channel'));end if;
 if action_name in ('allow_speaker','revoke_speaker') thenaq
 if r.owner_uid::text is distinct from args->>'uid' or r.channel_id is distinct from args->>'channel' or not exists(select 1 from gen_private.rtc_members where room_id=r.id and channel_id=r.channel_id and client_session=(args->>'session')::uuid and touched_at>now()-interval '90 seconds') then raise exception 'Host required' using errcode='42501';end if;
 select data->>'channel_id' into target_id from public.gen_documents where path='handles/'||lower(regexp_replace(args->>'handle','^@',''));
 if target_id is null or target_id=r.channel_id then raise exception 'Choose another existing channel handle' using errcode='22023';end if;
 if action_name='allow_speaker' then if (select count(*) from gen_private.rtc_speaker_grants where room_id=r.id)>=20 and not exists(select 1 from gen_private.rtc_speaker_grants where room_id=r.id and channel_id=target_id) then raise exception 'Permission list full' using errcode='54000';end if;insert into gen_private.rtc_speaker_grants values(r.id,target_id,now()) on conflict do nothing;
 else delete from gen_private.rtc_speaker_grants where room_id=r.id and channel_id=target_id;update gen_private.rtc_members set role='audience',requested=false where room_id=r.id and channel_id=target_id;end if;
 return jsonb_build_object('saved',true,'allowed',action_name='allow_speaker');end if;
 if not (r.channel_id=args->>'channel' or exists(select 1 from gen_private.rtc_speaker_grants where room_id=r.id and channel_id=args->>'channel')) then raise exception 'Speaker permission required' using errcode='42501';end if;
 result:=gen_private.rtc_command('join',args);select * into m from gen_private.rtc_members where room_id=r.id and channel_id=args->>'channel';
 if m.role<>'publisher' and (select count(*) from gen_private.rtc_members where room_id=r.id and role='publisher' and not blocked and touched_at>now()-interval '90 seconds')>=6 then raise exception 'Stage full' using errcode='54000';end if;
 update gen_private.rtc_members set role='publisher',requested=false where room_id=r.id and channel_id=args->>'channel';return gen_private.rtc_command('token',args);
 end if;
 result:=gen_private.rtc_command(action_name,args);
 if action_name='end' and result->>'mode' like 'live_%' then delete from gen_private.rtc_rooms where id=(result->>'id')::uuid;end if;
 return result;
end $$;
revoke all on function gen_private.rtc_v48_command(text,jsonb) from public,anon,authenticated;grant execute on function gen_private.rtc_v48_command(text,jsonb) to service_role;
create or replace function public.gen_rtc_room(action_name text,args jsonb) returns jsonb language sql security invoker set search_path='' as $$select gen_private.rtc_v48_command(action_name,args)$$;
commit;
