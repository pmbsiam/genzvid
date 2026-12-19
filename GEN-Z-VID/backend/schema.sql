-- GEN Z VID: original document shapes retained, PostgreSQL authorization and atomic writes.
create schema if not exists gen_private;
revoke all on schema gen_private from public;
create table if not exists public.gen_documents (
 path text primary key check(length(path) between 3 and 700 and path !~ '(^/|/$|//)' and cardinality(string_to_array(path,'/'))%2=0),
 collection_path text not null,
 document_id text not null,
 data jsonb not null check(jsonb_typeof(data)='object'),
 revision uuid not null default gen_random_uuid(),
 updated_at timestamptz not null default now()
);
alter table public.gen_documents enable row level security;
revoke all on public.gen_documents from anon,authenticated;
grant select on public.gen_documents to anon,authenticated;
create index if not exists gen_docs_collection_id on public.gen_documents(collection_path,document_id);
create index if not exists gen_docs_collection_owner on public.gen_documents(collection_path,(data->>'owner_uid'));
create index if not exists gen_docs_collection_channel on public.gen_documents(collection_path,(data->>'channel_id'));
create index if not exists gen_docs_collection_created on public.gen_documents(collection_path,(data->'created') desc,document_id);
create index if not exists gen_docs_collection_listed on public.gen_documents(collection_path,(data->'listed_at') desc,document_id);
create index if not exists gen_docs_json on public.gen_documents using gin(data jsonb_path_ops);
create or replace function gen_private.doc(p text) returns jsonb language sql stable security definer set search_path='' as $$ select data from public.gen_documents where path=p $$;
create or replace function gen_private.uid() returns text language sql stable set search_path='' as $$ select auth.uid()::text $$;
create or replace function gen_private.ms() returns numeric language sql stable set search_path='' as $$ select floor(extract(epoch from transaction_timestamp())*1000) $$;
create or replace function gen_private.num(d jsonb,k text,f numeric default 0) returns numeric language plpgsql immutable set search_path='' as $$ begin return coalesce((d->>k)::numeric,f);exception when others then return f;end $$;
create or replace function gen_private.ts(d jsonb) returns numeric language sql immutable set search_path='' as $$ select gen_private.num(d,'__timestamp',0) $$;
create or replace function gen_private.keys(d jsonb,allowed text[]) returns boolean language sql immutable set search_path='' as $$ select jsonb_typeof(d)='object' and not exists(select 1 from jsonb_object_keys(d) k where not(k=any(allowed))) $$;
create or replace function gen_private.changed(a jsonb,b jsonb,allowed text[]) returns boolean language sql immutable set search_path='' as $$ select not exists(select 1 from (select jsonb_object_keys(coalesce(a,'{}')) k union select jsonb_object_keys(coalesce(b,'{}'))) x where a->k is distinct from b->k and not(k=any(allowed))) $$;
create or replace function gen_private.str(d jsonb,k text,lo integer,hi integer) returns boolean language sql immutable set search_path='' as $$ select jsonb_typeof(d->k)='string' and length(d->>k) between lo and hi $$;
create or replace function gen_private.arr(d jsonb,k text,lo integer,hi integer) returns boolean language plpgsql immutable set search_path='' as $$ begin return jsonb_typeof(d->k)='array' and jsonb_array_length(d->k) between lo and hi;exception when others then return false;end $$;
create or replace function gen_private.owns(cid text) returns boolean language sql stable security definer set search_path='' as $$ select gen_private.uid() is not null and gen_private.doc('channel_takedowns/'||cid) is null and gen_private.doc('channels/'||cid)->>'owner_uid'=gen_private.uid() $$;
create or replace function gen_private.edit(cid text) returns boolean language sql stable security definer set search_path='' as $$ select gen_private.owns(cid) or (gen_private.uid() is not null and coalesce(gen_private.doc('channels/'||cid)->'editors','[]') ? gen_private.uid()) $$;
create or replace function gen_private.active() returns text language sql stable security definer set search_path='' as $$ select gen_private.doc('users/'||gen_private.uid())->>'active_channel' $$;
create or replace function gen_private.mutual(a text,b text) returns boolean language sql stable security definer set search_path='' as $$ select a<>b and gen_private.doc('links/'||a||'__'||b) is not null and gen_private.doc('links/'||b||'__'||a) is not null $$;
create or replace function gen_private.follows(cid text) returns boolean language sql stable security definer set search_path='' as $$ select gen_private.owns(gen_private.active()) and gen_private.doc('links/'||gen_private.active()||'__'||cid) is not null $$;
create or replace function gen_private.visible(cid text) returns boolean language sql stable security definer set search_path='' as $$ select gen_private.doc('channels/'||cid) is not null and (gen_private.edit(cid) or coalesce(gen_private.doc('channels/'||cid)->>'visibility','public')='public' or (gen_private.doc('channels/'||cid)->>'visibility'='friends' and gen_private.follows(cid)) or (gen_private.doc('channels/'||cid)->>'visibility'='members' and gen_private.follows(cid) and gen_private.mutual(gen_private.active(),cid))) $$;
create or replace function gen_private.read_content(d jsonb) returns boolean language sql stable security definer set search_path='' as $$ select d is not null and gen_private.visible(d->>'channel_id') and (gen_private.edit(d->>'channel_id') or (not coalesce((d->>'draft')::boolean,false) and gen_private.num(d,'publish_at',1e30)<=gen_private.ms() and (gen_private.num(d,'expires')=0 or gen_private.num(d,'expires')>gen_private.ms()) and (d->>'visibility' in ('public','unlisted') or (gen_private.follows(d->>'channel_id') and (d->>'visibility'='friends' or (d->>'visibility'='members' and gen_private.mutual(gen_private.active(),d->>'channel_id'))))))) $$;
create or replace function gen_private.public_source(d jsonb) returns boolean language sql stable security definer set search_path='' as $$ select d is not null and gen_private.visible(d->>'channel_id') and d->>'visibility'='public' and d->>'kind' in ('video','short') and not coalesce((d->>'draft')::boolean,false) and gen_private.num(d,'publish_at',1e30)<=gen_private.ms() and (gen_private.num(d,'expires')=0 or gen_private.num(d,'expires')>gen_private.ms()) $$;
create or replace function gen_private.verified_email(email text) returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from auth.users u where u.id=auth.uid() and u.email_confirmed_at is not null and lower(u.email)=lower(email)) $$;
create or replace function gen_private.admin() returns boolean language sql stable security definer set search_path='' as $$ select gen_private.uid() is not null and gen_private.verified_email(auth.jwt()->>'email') and auth.jwt()->'app_metadata'->>'provider'='google' and lower(auth.jwt()->>'email')=any(array['mirpurentertainmentnetwork@gmail.com','peepllc25@gmail.com','deshbanglaofficial916@gmail.com','deshbanglatelevision1@gmail.com','off.peep.ban@gmail.com','abulhossainbhuiya22@gmail.com','hossainbhuiyamdabul@gmail.com','official.deshbanglatelevision@gmail.com','pmbsiam@outlook.com','tuniversedeveloper@gmail.com','techuniversedeveloper@gmail.com']) $$;
create or replace function gen_private.room_owner(chat text) returns boolean language sql stable security definer set search_path='' as $$ select gen_private.owns(gen_private.doc('chats/'||chat)->>'owner') $$;
create or replace function gen_private.room_member(chat text) returns boolean language sql stable security definer set search_path='' as $$ select gen_private.owns(gen_private.active()) and (gen_private.doc('chats/'||chat)->>'owner'=gen_private.active() or gen_private.doc('room_members/'||chat||'__'||gen_private.active()) is not null) $$;
create or replace function gen_private.chat_access(chat text,posting boolean default false) returns boolean language plpgsql stable security definer set search_path='' as $$ declare r jsonb:=gen_private.doc('chats/'||chat);p jsonb:=r->'participants';begin if gen_private.uid() is null or r is null then return false;end if;if coalesce(r->>'mode','direct')='direct' then return jsonb_typeof(p)='array' and jsonb_array_length(p)=2 and (gen_private.owns(p->>0) or gen_private.owns(p->>1)) and gen_private.mutual(p->>0,p->>1);end if;return gen_private.room_member(chat) and (not posting or r->>'mode'<>'channel' or gen_private.room_owner(chat));end $$;
create or replace function gen_private.artist(cid text) returns boolean language sql stable security definer set search_path='' as $$ select gen_private.doc('verification_badges/'||cid)->>'enabled'='true' and gen_private.doc('verification_badges/'||cid)->>'designation'='official_artist' and gen_private.doc('verification_badges/'||cid)->>'category'='music' and gen_private.doc('verification_badges/'||cid)->>'stage' in ('official','transferred') and gen_private.doc('verification_badges/'||cid)->>'owner_uid'=gen_private.doc('channels/'||cid)->>'owner_uid' $$;
create or replace function gen_private.can_read(p text,d jsonb) returns boolean language plpgsql stable security definer set search_path='' as $$
declare s text[]:=string_to_array(p,'/');r text:=s[1];n integer:=cardinality(s);parent jsonb;begin
 if n=2 then
 case r
 when 'users' then return s[2]=gen_private.uid();
 when 'channels' then return gen_private.visible(s[2]) or gen_private.admin();
 when 'handles','catalog','links','verification_badges' then return true;
 when 'content' then return gen_private.read_content(d);
 when 'remixes' then return gen_private.edit(d->>'channel_id') or (gen_private.visible(d->>'channel_id') and gen_private.public_source(gen_private.doc('content/'||(d->>'source_id'))));
 when 'status_refs' then return gen_private.edit(d->>'channel_id') or (gen_private.visible(d->>'channel_id') and gen_private.ts(d->'expires_at')>gen_private.ms() and gen_private.public_source(gen_private.doc('content/'||(d->>'source_id'))));
 when 'collections' then return gen_private.visible(d->>'channel_id');
 when 'chats' then return gen_private.chat_access(s[2]);
 when 'room_members' then return gen_private.owns(d->>'channel') or gen_private.room_member(d->>'room');
 when 'room_invites' then return gen_private.owns(d->>'owner') or gen_private.room_owner(d->>'room');
 when 'calls' then return gen_private.uid() in (d->>'caller_uid',d->>'callee_uid');
 when 'call_locks' then parent:=gen_private.doc('calls/'||(d->>'call_id'));return gen_private.owns(s[2]) or (gen_private.owns(gen_private.active()) and gen_private.mutual(gen_private.active(),s[2])) or gen_private.uid() in (parent->>'caller_uid',parent->>'callee_uid');
 when 'channel_call_tunes' then return gen_private.owns(s[2]) or (gen_private.owns(gen_private.active()) and gen_private.mutual(gen_private.active(),s[2]));
 when 'channel_invitations' then return d->>'from_uid'=gen_private.uid() or gen_private.verified_email(d->>'email') or gen_private.edit(d->>'channel_id');
 when 'engagement_sessions' then return d->>'uid'=gen_private.uid() or gen_private.edit(d->>'channel_id');
 when 'subscription_attributions' then return gen_private.edit(d->>'channel_id');
 when 'channel_analytics','channel_subscription_totals' then return gen_private.edit(s[2]);
 when 'verification_requests' then return gen_private.admin() or gen_private.owns(s[2]);
 when 'verification_audit','channel_admin_actions','channel_takedowns' then return gen_private.admin();
 else return false;end case;
 elsif n=4 then
 case r
 when 'users' then return s[2]=gen_private.uid() and (s[3]='library' or (s[3]='broadcast_lists' and gen_private.owns(d->>'channel')) or (s[3]='media_settings' and gen_private.owns(s[4])));
 when 'channels' then return (s[3]='feed' and gen_private.visible(s[2])) or (s[3] in ('video_analytics','video_subscriptions') and gen_private.edit(s[2]));
 when 'content' then parent:=gen_private.doc('content/'||s[2]);if s[3]='playback_sessions' then return d->>'owner_uid'=gen_private.uid() or gen_private.edit(parent->>'channel_id');elsif s[3]='views' then return s[4]=gen_private.uid() and gen_private.read_content(parent);else return s[3] in ('watch_totals','metrics','comments','reactions','votes') and gen_private.read_content(parent);end if;
 when 'collections' then parent:=gen_private.doc('collections/'||s[2]);return (s[3]='pages' and gen_private.visible(parent->>'channel_id')) or (s[3] in ('analytics','subscriptions') and gen_private.edit(parent->>'channel_id'));
 when 'chats' then return s[3]='messages' and gen_private.chat_access(s[2]);
 when 'presence' then return s[3]='sessions' and (gen_private.owns(s[2]) or (gen_private.owns(gen_private.active()) and gen_private.mutual(gen_private.active(),s[2])));
 when 'call_signals' then return s[3]='incoming' and gen_private.owns(s[2]);
 when 'verification_requests' then return s[3]='documents' and (gen_private.admin() or (gen_private.owns(s[2]) and d->>'owner_uid'=gen_private.uid()));
 when 'artist_catalog' then return s[3]='items' and gen_private.artist(s[2]) and gen_private.visible(s[2]);
 else return false;end case;
 end if;return false;
 exception when others then return false;
end $$;
create policy gen_document_read on public.gen_documents for select to anon,authenticated using ((select gen_private.can_read(path,data)));
grant usage on schema gen_private to anon,authenticated;
grant execute on function gen_private.can_read(text,jsonb) to anon,authenticated;
-- All other helpers are private; only the policies and narrow RPC entrypoints may execute them.
create or replace function gen_private.after_doc(p text,a jsonb) returns jsonb language plpgsql stable security definer set search_path='' as $$ begin if a ? p then return nullif(a->p,'null');end if;return gen_private.doc(p);end $$;
create or replace function gen_private.stamped(d jsonb,k text) returns boolean language sql stable set search_path='' as $$ select gen_private.ts(d->k)=gen_private.ms() $$;
create or replace function gen_private.channel_meta(d jsonb) returns boolean language sql immutable set search_path='' as $$ select coalesce(d->>'visibility','public') in ('public','friends','members','only_you') and gen_private.arr(jsonb_build_object('v',coalesce(d->'editors','[]')),'v',0,20) $$;
create or replace function gen_private.content_valid(d jsonb) returns boolean language sql stable security definer set search_path='' as $$ select gen_private.edit(d->>'channel_id') and gen_private.str(d,'owner_uid',1,128) and d->>'kind' in ('video','short','status','community') and d->>'visibility' in ('public','unlisted','friends','members','only_you') and gen_private.str(d,'title',0,300) and gen_private.str(d,'description',0,20000) and jsonb_typeof(d->'publish_at')='number' and gen_private.num(d,'publish_at')>=0 and jsonb_typeof(d->'expires')='number' and gen_private.num(d,'expires')>=0 and jsonb_typeof(coalesce(d->'draft','false'))='boolean' and jsonb_typeof(coalesce(d->'chapter_search','true'))='boolean' and jsonb_typeof(coalesce(d->'remix_allowed','true'))='boolean' and not d ?| array['source_id','source_channel','source_channel_name','source_owner_uid','remix_created'] and coalesce(d->>'category','other') in ('other','music','entertainment','education','news','gaming','sports','technology','travel','lifestyle','comedy','film','science','howto','people') and gen_private.arr(d,'poll',0,10) and (d->>'media_url'='' or d->>'visibility' in ('public','unlisted')) $$;
create or replace function gen_private.accept_invite(cid text,o jsonb,d jsonb,a jsonb) returns boolean language plpgsql stable security definer set search_path='' as $$ declare i jsonb:=gen_private.doc('channel_invitations/'||(d->>'accepted_invite'));j jsonb:=gen_private.after_doc('channel_invitations/'||(d->>'accepted_invite'),a);begin return gen_private.uid() is not null and i->>'channel_id'=cid and i->>'from_uid'=o->>'owner_uid' and i->>'status'='pending' and gen_private.ts(i->'expires_at')>gen_private.ms() and gen_private.verified_email(i->>'email') and j->>'status'='accepted' and j->>'accepted_uid'=gen_private.uid() and gen_private.stamped(j,'accepted_at') and ((i->>'role'='owner' and o->>'pending_transfer'=d->>'accepted_invite' and d->>'owner_uid'=gen_private.uid() and d->'editors'='[]' and d->>'pending_transfer'='' and gen_private.changed(o,d,array['owner_uid','editors','pending_transfer','accepted_invite'])) or (i->>'role'='editor' and d->>'owner_uid'=o->>'owner_uid' and d->'editors' @> jsonb_build_array(gen_private.uid()) and d->'editors' @> coalesce(o->'editors','[]') and coalesce(o->'editors','[]')||jsonb_build_array(gen_private.uid()) @> d->'editors' and gen_private.changed(o,d,array['editors','accepted_invite'])));exception when others then return false;end $$;
create or replace function gen_private.total_valid(o jsonb,d jsonb,cid text,scope text,k text,a jsonb,subscriptions boolean default false) returns boolean language plpgsql stable security definer set search_path='' as $$ declare p text;s jsonb;b jsonb;plays numeric;seconds numeric;begin
 if gen_private.uid() is null then return false;end if;
 if subscriptions then
 p:='subscription_attributions/'||(d->>'last_event');s:=gen_private.after_doc(p,a);
 return gen_private.keys(d,array['count','last_event']) and gen_private.doc(p) is null and s->>'uid'=gen_private.uid() and gen_private.stamped(s,'created_at') and gen_private.num(d,'count')=gen_private.num(o,'count')+1 and ((scope='channel' and s->>'channel_id'=cid) or (scope='video' and s->>'channel_id'=cid and s->>'watch_id'=k) or (scope='collection' and s->>'collection_id'=k));
 end if;
 p:='engagement_sessions/'||(d->>'last_session');s:=gen_private.after_doc(p,a);b:=gen_private.doc(p);plays:=case when b is null then 1 else 0 end;seconds:=gen_private.num(s,'seconds')-gen_private.num(b,'seconds');
 return gen_private.keys(d,array['plays','seconds','last_session']) and s->>'uid'=gen_private.uid() and gen_private.stamped(s,'updated_at') and (plays=1 or seconds>0) and gen_private.num(d,'plays')=gen_private.num(o,'plays')+plays and gen_private.num(d,'seconds')=gen_private.num(o,'seconds')+seconds and ((scope='channel' and s->>'channel_id'=cid) or (scope='video' and s->>'channel_id'=cid and s->>'watch_id'=k) or (scope='collection' and s->>'collection_id'=k));
end $$;
create table if not exists gen_private.action_limits(uid uuid not null,action text not null,window_id bigint not null,used integer not null,primary key(uid,action,window_id));
alter table gen_private.action_limits enable row level security;
revoke all on gen_private.action_limits from public,anon,authenticated;
create table if not exists gen_private.playback_leases(uid uuid not null,kind text not null,session_path text not null,primary key(uid,kind));
alter table gen_private.playback_leases enable row level security;
revoke all on gen_private.playback_leases from public,anon,authenticated;
create index if not exists gen_engagement_identity_created on public.gen_documents((data->>'uid'),(gen_private.ts(data->'created_at'))) where collection_path='engagement_sessions';
create index if not exists gen_playback_identity_created on public.gen_documents((data->>'owner_uid'),(gen_private.ts(data->'created_at'))) where collection_path like 'content/%/playback_sessions';
create or replace function gen_private.consume_action(action_name text,max_count integer,window_seconds integer) returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare actor uuid:=auth.uid();bucket bigint:=floor(extract(epoch from clock_timestamp())/window_seconds);n integer;begin
 if actor is null then raise exception 'Sign in required' using errcode='42501';end if;
 insert into gen_private.action_limits values(actor,action_name,bucket,1) on conflict(uid,action,window_id) do update set used=least(gen_private.action_limits.used+1,max_count+1) returning used into n;
 delete from gen_private.action_limits where uid=actor and action=action_name and window_id<bucket-2;
 return jsonb_build_object('allowed',n<=max_count,'remaining',greatest(0,max_count-n),'retry_after',window_seconds);
end $$;
create or replace function gen_private.session_allowed(p text,o jsonb,d jsonb,a jsonb) returns boolean language plpgsql stable security definer set search_path='' as $$
declare who text:=gen_private.uid();eng boolean:=p like 'engagement_sessions/%';lease_kind text:=case when eng then 'engagement' else 'playback' end;source jsonb;cap numeric;starts integer;in_batch integer;begin
 source:=gen_private.doc('content/'||case when eng then d->>'content_id' else split_part(p,'/',2) end);
 cap:=coalesce(nullif(gen_private.num(source,'duration_seconds'),0),nullif(gen_private.num(source,'duration'),0),21600);
 if gen_private.num(d,'seconds',-1)<0 or gen_private.num(d,'seconds')>least(21600,greatest(1,cap)) then return false;end if;
 if o is not null then return exists(select 1 from gen_private.playback_leases l where l.uid=auth.uid() and l.kind=lease_kind and l.session_path=p);end if;
 select count(*) into starts from public.gen_documents x where (case when eng then x.collection_path='engagement_sessions' and x.data->>'uid'=who and x.data->>'content_id'=d->>'content_id' else x.collection_path like 'content/%/playback_sessions' and x.data->>'owner_uid'=who and split_part(x.path,'/',2)=split_part(p,'/',2) end) and gen_private.ts(x.data->'created_at')>gen_private.ms()-3600000;
 select count(*) into in_batch from jsonb_each(a) e where (case when eng then e.key like 'engagement_sessions/%' else e.key like 'content/%/playback_sessions/%' end) and e.value<>'null' and gen_private.doc(e.key) is null;
 return starts<30 and in_batch=1;
end $$;
create or replace function gen_private.unique_feedback(video text,kind text,channel text,a jsonb) returns boolean language plpgsql stable security definer set search_path='' as $$
declare item record;prefix text:='content/'||video||'/'||kind||'/';begin
 for item in select path,data from public.gen_documents where collection_path='content/'||video||'/'||kind loop
 if item.path<>prefix||channel and gen_private.doc('channels/'||split_part(item.path,'/',4))->>'owner_uid'=gen_private.uid() and gen_private.after_doc(item.path,a) is not null then return false;end if;
 end loop;
 for item in select key,value from jsonb_each(a) where key like prefix||'%' and value<>'null' loop
 if item.key<>prefix||channel and gen_private.doc('channels/'||split_part(item.key,'/',4))->>'owner_uid'=gen_private.uid() then return false;end if;
 end loop;return true;
end $$;

create or replace function gen_private.can_write(p text,o jsonb,d jsonb,a jsonb) returns boolean language plpgsql stable security definer set search_path='' as $$
declare s text[]:=string_to_array(p,'/');r text:=s[1];n integer:=cardinality(s);uid text:=gen_private.uid();del boolean:=d is null;new boolean:=o is null;parent jsonb;v jsonb;w jsonb;z jsonb;delta numeric;b numeric;key text;begin
 if uid is null then return false;end if;
 if not del and ((n=2 and r='engagement_sessions') or (n=4 and r='content' and s[3]='playback_sessions')) then
 if not gen_private.session_allowed(p,o,d,a) then return false;end if;
 end if;
 if n=2 then
 case r
 when 'users' then return not del and s[2]=uid and gen_private.keys(d,array['active_channel']) and (d->>'active_channel'='' or gen_private.edit(d->>'active_channel'));
 when 'handles' then
 if del then return false;end if;
 parent:=gen_private.after_doc('channels/'||(d->>'channel_id'),a);
 if gen_private.admin() and gen_private.keys(d,array['channel_id','owner_uid','reserved','updated_at']) and gen_private.stamped(d,'updated_at') and jsonb_typeof(d->'reserved')='boolean' then return (d->>'reserved'='true' and d->>'channel_id'='' and d->>'owner_uid'='') or (d->>'reserved'='false' and parent->>'owner_uid'=d->>'owner_uid' and parent->>'handle'=s[2]);end if;
 return new and d->>'owner_uid'=uid and s[2]~'^[a-z0-9_-]{3,40}$' and gen_private.keys(d,array['channel_id','owner_uid']) and parent->>'owner_uid'=uid and parent->>'handle'=s[2];
 when 'channels' then
 if del then return gen_private.admin() and gen_private.after_doc('channel_takedowns/'||s[2],a)->>'channel_id'=s[2];end if;
 if not gen_private.channel_meta(d) then return false;end if;
 if new then return d->>'owner_uid'=uid and gen_private.doc('channel_takedowns/'||s[2]) is null and gen_private.str(d,'name',1,100) and gen_private.after_doc('handles/'||(d->>'handle'),a)->>'channel_id'=s[2];end if;
 return (gen_private.owns(s[2]) and d->>'owner_uid'=o->>'owner_uid' and gen_private.str(d,'name',1,100) and gen_private.after_doc('handles/'||(d->>'handle'),a)->>'channel_id'=s[2]) or gen_private.accept_invite(s[2],o,d,a) or (gen_private.admin() and gen_private.changed(o,d,array['handle']) and gen_private.after_doc('handles/'||(d->>'handle'),a)->>'channel_id'=s[2]);
 when 'links' then
 if del then return gen_private.owns(o->>'follower');end if;
 return gen_private.owns(d->>'follower') and d->>'follower'<>d->>'target' and gen_private.doc('channels/'||(d->>'target')) is not null and s[2]=(d->>'follower')||'__'||(d->>'target') and gen_private.keys(d,array['follower','target','mode']) and d->>'mode' in ('all','personalized','off','close_friends','for_you') and (new or d->>'follower'=o->>'follower');
 when 'content' then
 if del then return gen_private.owns(o->>'channel_id');end if;
 return gen_private.content_valid(d) and ((new and d->>'owner_uid'=uid) or (not new and d->>'channel_id'=o->>'channel_id' and d->>'owner_uid'=o->>'owner_uid'));
 when 'catalog' then
 if del then return o is null or gen_private.edit(o->>'channel_id');end if;
 if not (gen_private.edit(d->>'channel_id') and gen_private.keys(d,array['channel_id','kind','listed_at','search_terms','search_v']) and (not d ? 'search_terms' or gen_private.arr(d,'search_terms',0,192)) and (not d ? 'search_v' or d->>'search_v' in ('0','1')) and (not d ? 'listed_at' or (gen_private.num(d,'listed_at',-1)>=0 and gen_private.num(d,'listed_at')<=gen_private.ms()+60000))) then return false;end if;
 parent:=gen_private.after_doc('content/'||s[2],a);
 if parent is not null then return parent->>'visibility'='public' and not coalesce((parent->>'draft')::boolean,false) and parent->>'channel_id'=d->>'channel_id' and (not d ? 'search_terms' or d->'search_terms'='[]' or (gen_private.num(parent,'publish_at')<=gen_private.ms() and (gen_private.num(parent,'expires')=0 or gen_private.num(parent,'expires')>gen_private.ms())));end if;
 parent:=gen_private.after_doc('remixes/'||s[2],a);if parent is not null then v:=gen_private.doc('content/'||(parent->>'source_id'));return parent->>'channel_id'=d->>'channel_id' and parent->>'owner_uid'=uid and gen_private.public_source(v) and d->>'kind'=v->>'kind';end if;
 parent:=gen_private.after_doc('status_refs/'||s[2],a);return d->>'kind'='status' and parent->>'channel_id'=d->>'channel_id' and parent->>'owner_uid'=uid and gen_private.ts(parent->'expires_at')>gen_private.ms() and gen_private.public_source(gen_private.doc('content/'||(parent->>'source_id')));
 when 'collections' then
 if del then return gen_private.owns(o->>'channel_id');end if;
 return gen_private.edit(d->>'channel_id') and d->>'kind' in ('playlist','course','show','podcast','broadcast') and gen_private.arr(d,'items',0,100) and ((new and d->>'owner_uid'=uid) or (not new and d->>'owner_uid'=o->>'owner_uid' and d->>'channel_id'=o->>'channel_id'));
 when 'remixes' then
 if del then return gen_private.owns(o->>'channel_id');end if;
 parent:=gen_private.doc('content/'||(d->>'source_id'));
 return new and gen_private.keys(d,array['source_id','channel_id','channel_name','owner_uid','created']) and gen_private.edit(d->>'channel_id') and d->>'owner_uid'=uid and d->>'channel_name'=gen_private.doc('channels/'||(d->>'channel_id'))->>'name' and gen_private.str(d,'source_id',1,100) and s[2]='rx_'||(d->>'channel_id')||'__'||(d->>'source_id') and abs(gen_private.num(d,'created')-gen_private.ms())<=60000 and gen_private.public_source(parent) and parent->>'channel_id'<>d->>'channel_id';
 when 'status_refs' then
 if del then return gen_private.owns(o->>'channel_id');end if;
 if not (gen_private.num(d,'start',-1)>=0 and (d->'end'='null' or gen_private.num(d,'end',-1)>gen_private.num(d,'start')) and gen_private.str(d,'chapter_label',0,300)) then return false;end if;
 if not new then return gen_private.edit(o->>'channel_id') and gen_private.changed(o,d,array['start','end','chapter_label']);end if;
 return s[2]~'^st_[a-zA-Z0-9_-]{20,80}$' and gen_private.keys(d,array['source_id','owner_uid','channel_id','created_at','expires_at','start','end','chapter_label']) and d->>'owner_uid'=uid and gen_private.owns(d->>'channel_id') and gen_private.public_source(gen_private.doc('content/'||(d->>'source_id'))) and abs(gen_private.ts(d->'created_at')-gen_private.ms())<=60000 and gen_private.ts(d->'expires_at')=gen_private.ts(d->'created_at')+86400000;
 when 'channel_invitations' then
 if del then return false;end if;
 if new then return gen_private.owns(d->>'channel_id') and gen_private.keys(d,array['channel_id','from_uid','email','role','status','created_at','expires_at']) and d->>'from_uid'=uid and gen_private.str(d,'email',3,254) and d->>'email'=lower(d->>'email') and d->>'email'~'^[^ /]+@[^ /]+[.][^ /]+$' and d->>'role' in ('owner','editor') and d->>'status'='pending' and gen_private.stamped(d,'created_at') and gen_private.ts(d->'expires_at') between gen_private.ms()+1 and gen_private.ms()+604800000;end if;
 parent:=gen_private.after_doc('channels/'||(o->>'channel_id'),a);
 return (gen_private.owns(o->>'channel_id') and d->>'status'='cancelled' and gen_private.changed(o,d,array['status'])) or (o->>'status'='pending' and gen_private.ts(o->'expires_at')>gen_private.ms() and gen_private.verified_email(o->>'email') and d->>'status'='accepted' and d->>'accepted_uid'=uid and gen_private.stamped(d,'accepted_at') and gen_private.changed(o,d,array['status','accepted_uid','accepted_at']) and ((o->>'role'='owner' and parent->>'owner_uid'=uid) or (o->>'role'='editor' and parent->'editors' ? uid)));
 when 'chats' then
 if del then return false;end if;
 if not new then return gen_private.room_owner(s[2]) and o->>'mode' in ('group','channel') and gen_private.changed(o,d,array['name','description']) and gen_private.str(d,'name',1,80) and gen_private.str(d,'description',0,1000);end if;
 if gen_private.keys(d,array['participants','created_at']) then return gen_private.arr(d,'participants',2,2) and (gen_private.owns(d->'participants'->>0) or gen_private.owns(d->'participants'->>1)) and gen_private.mutual(d->'participants'->>0,d->'participants'->>1) and s[2]=(d->'participants'->>0)||'__'||(d->'participants'->>1) and gen_private.stamped(d,'created_at');end if;
 return gen_private.keys(d,array['mode','owner','name','description','created_at']) and gen_private.owns(d->>'owner') and d->>'mode' in ('group','channel') and s[2]~'^room_[a-zA-Z0-9_-]{20,80}$' and gen_private.str(d,'name',1,80) and gen_private.str(d,'description',0,1000) and gen_private.stamped(d,'created_at');
 when 'room_members' then
 parent:=gen_private.after_doc('chats/'||coalesce(d->>'room',o->>'room'),a);
 if del then return (gen_private.owns(o->>'channel') or gen_private.room_owner(o->>'room')) and o->>'channel'<>parent->>'owner';end if;
 return new and gen_private.keys(d,array['room','channel','joined_at','invite']) and s[2]=(d->>'room')||'__'||(d->>'channel') and gen_private.owns(d->>'channel') and gen_private.stamped(d,'joined_at') and parent->>'mode' in ('group','channel') and (parent->>'owner'=d->>'channel' or (gen_private.doc('room_invites/'||(d->>'invite'))->>'room'=d->>'room' and gen_private.doc('room_invites/'||(d->>'invite'))->>'owner'=parent->>'owner' and gen_private.ts(gen_private.doc('room_invites/'||(d->>'invite'))->'created_at')>gen_private.ms()-604800000));
 when 'room_invites' then
 if del then return gen_private.owns(o->>'owner');end if;
 return new and s[2]~'^[a-zA-Z0-9_-]{32,128}$' and gen_private.keys(d,array['room','owner','created_at']) and gen_private.owns(d->>'owner') and d->>'owner'=gen_private.doc('chats/'||(d->>'room'))->>'owner' and gen_private.stamped(d,'created_at');
 when 'calls' then
 if del then return false;end if;
 if new then return gen_private.keys(d,array['caller_channel','callee_channel','caller_uid','callee_uid','kind','room','status','created_at','updated_at','accepted_at','ended_at','ended_reason']) and gen_private.owns(d->>'caller_channel') and d->>'caller_uid'=uid and d->>'callee_uid'=gen_private.doc('channels/'||(d->>'callee_channel'))->>'owner_uid' and gen_private.mutual(d->>'caller_channel',d->>'callee_channel') and d->>'kind' in ('audio','video') and d->>'room'='zc_'||s[2] and d->>'status'='ringing' and gen_private.stamped(d,'created_at') and gen_private.stamped(d,'updated_at') and d->'accepted_at'='null' and d->'ended_at'='null' and d->>'ended_reason'='' and gen_private.after_doc('call_locks/'||(d->>'caller_channel'),a)->>'call_id'=s[2] and gen_private.after_doc('call_locks/'||(d->>'callee_channel'),a)->>'call_id'=s[2];end if;
 if not (uid in (o->>'caller_uid',o->>'callee_uid') and gen_private.stamped(d,'updated_at')) then return false;end if;
 if o->>'status'='ringing' and d->>'status'='accepted' then return gen_private.owns(o->>'callee_channel') and gen_private.mutual(o->>'caller_channel',o->>'callee_channel') and gen_private.ts(o->'created_at')>gen_private.ms()-65000 and gen_private.stamped(d,'accepted_at') and gen_private.changed(o,d,array['status','updated_at','accepted_at']);end if;
 return o->>'status' in ('ringing','accepted') and d->>'status' in ('ended','cancelled','rejected','busy','missed','failed') and gen_private.stamped(d,'ended_at') and d->>'ended_reason' in ('normal','media_error','network','membership_ended','account_changed','timeout','unavailable') and gen_private.changed(o,d,array['status','updated_at','ended_at','ended_reason']) and ((o->>'status'='accepted' and d->>'status' in ('ended','failed')) or (o->>'status'='ringing' and ((gen_private.owns(o->>'caller_channel') and d->>'status' in ('cancelled','failed')) or (gen_private.owns(o->>'callee_channel') and d->>'status' in ('rejected','busy','failed')) or (d->>'status'='missed' and gen_private.ts(o->'created_at')<=gen_private.ms()-60000))));
 when 'call_locks' then
 parent:=gen_private.after_doc('calls/'||coalesce(d->>'call_id',o->>'call_id'),a);
 if del then return uid in (gen_private.doc('calls/'||(o->>'call_id'))->>'caller_uid',gen_private.doc('calls/'||(o->>'call_id'))->>'callee_uid') and parent->>'status' in ('ended','cancelled','rejected','busy','missed','failed');end if;
 if not (gen_private.keys(d,array['call_id','touched_at']) and gen_private.stamped(d,'touched_at') and uid in (parent->>'caller_uid',parent->>'callee_uid') and s[2] in (parent->>'caller_channel',parent->>'callee_channel') and gen_private.mutual(parent->>'caller_channel',parent->>'callee_channel') and parent->>'status' in ('ringing','accepted')) then return false;end if;
 return (new and gen_private.stamped(parent,'created_at')) or (not new and ((d->>'call_id'=o->>'call_id' and gen_private.owns(s[2])) or (d->>'call_id'<>o->>'call_id' and gen_private.stamped(parent,'created_at') and (gen_private.ts(o->'touched_at')<=gen_private.ms()-90000 or gen_private.doc('calls/'||(o->>'call_id'))->>'status' in ('ended','cancelled','rejected','busy','missed','failed')))));
 when 'channel_call_tunes' then
 if del then return gen_private.owns(s[2]);end if;return gen_private.edit(s[2]) and gen_private.keys(d,array['owner_uid','asset','updated_at']) and d->>'owner_uid'=uid and gen_private.stamped(d,'updated_at');
 when 'engagement_sessions' then
 if del then return false;end if;
 parent:=gen_private.doc('content/'||coalesce(d->>'content_id',o->>'content_id'));
 if new then
 return gen_private.keys(d,array['uid','channel_id','content_id','watch_id','collection_id','source','seconds','created_at','updated_at','device','country','region','continent']) and d->>'uid'=uid and gen_private.read_content(parent) and (parent->>'channel_id'=d->>'channel_id' or (gen_private.doc('remixes/'||(d->>'watch_id'))->>'channel_id'=d->>'channel_id' and gen_private.doc('remixes/'||(d->>'watch_id'))->>'source_id'=d->>'content_id')) and gen_private.str(d,'collection_id',0,100) and ((d->>'collection_id')='' or (gen_private.visible(gen_private.doc('collections/'||(d->>'collection_id'))->>'channel_id') and gen_private.doc('collections/'||(d->>'collection_id'))->'items' ? (d->>'watch_id'))) and d->>'source' in ('video','short','collection','status') and d->>'device' in ('phone','tablet','desktop') and d->>'country'~'^([A-Z]{2}|unknown)$' and gen_private.str(d,'region',0,80) and gen_private.str(d,'continent',0,10) and gen_private.num(d,'seconds',-1)=0 and gen_private.stamped(d,'created_at') and gen_private.stamped(d,'updated_at');
 end if;
 delta:=gen_private.num(d,'seconds')-gen_private.num(o,'seconds');return o->>'uid'=uid and gen_private.read_content(parent) and gen_private.changed(o,d,array['seconds','updated_at']) and delta between 0 and 60 and delta<=(gen_private.ms()-gen_private.ts(o->'updated_at'))/1000+3 and gen_private.stamped(d,'updated_at');
 when 'subscription_attributions' then
 if del or not new then return false;end if;parent:=gen_private.doc('content/'||(d->>'content_id'));
 return gen_private.keys(d,array['uid','channel_id','subscriber_channel','content_id','watch_id','collection_id','created_at']) and d->>'uid'=uid and gen_private.owns(d->>'subscriber_channel') and d->>'channel_id'<>d->>'subscriber_channel' and gen_private.stamped(d,'created_at') and gen_private.str(d,'collection_id',0,100) and gen_private.doc('links/'||(d->>'subscriber_channel')||'__'||(d->>'channel_id')) is null and gen_private.after_doc('links/'||(d->>'subscriber_channel')||'__'||(d->>'channel_id'),a)->>'target'=d->>'channel_id' and gen_private.read_content(parent) and (parent->>'channel_id'=d->>'channel_id' or (gen_private.doc('remixes/'||(d->>'watch_id'))->>'channel_id'=d->>'channel_id' and gen_private.doc('remixes/'||(d->>'watch_id'))->>'source_id'=d->>'content_id'));
 when 'channel_analytics' then return not del and gen_private.total_valid(o,d,s[2],'channel','',a);
 when 'channel_subscription_totals' then return not del and gen_private.total_valid(o,d,s[2],'channel','',a,true);
 when 'verification_badges' then
 if not gen_private.admin() then return false;end if;if del then return true;end if;
 return gen_private.keys(d,array['channel_id','owner_uid','enabled','updated_at','category','designation','stage','notice']) and d->>'channel_id'=s[2] and d->>'owner_uid'=gen_private.doc('channels/'||s[2])->>'owner_uid' and jsonb_typeof(d->'enabled')='boolean' and gen_private.stamped(d,'updated_at') and coalesce(d->>'category','general') in ('general','music','entertainment','education','news','gaming','esports','technology','travel','lifestyle','comedy','film','science','people_blogs') and coalesce(d->>'designation','standard') in ('standard','official_artist','vip') and coalesce(d->>'stage','official') in ('official','platform_prepared','claim_pending','transferred','fan') and length(coalesce(d->>'notice',''))<=1000 and (d->>'designation' is distinct from 'official_artist' or (d->>'category'='music' and coalesce(d->>'stage','official') in ('official','transferred'))) and (d->>'designation' is distinct from 'vip' or coalesce(d->>'stage','official') in ('official','transferred'));
 when 'verification_requests' then
 if del then return gen_private.admin() or gen_private.owns(s[2]);end if;
 if not new and gen_private.admin() and gen_private.changed(o,d,array['status','review_note','reviewed_by','reviewed_at']) then return o->>'status'='pending' and d->>'status' in ('approved','rejected') and o->>'owner_uid'=gen_private.doc('channels/'||s[2])->>'owner_uid' and gen_private.str(d,'review_note',0,1000) and d->>'reviewed_by'=lower(auth.jwt()->>'email') and gen_private.stamped(d,'reviewed_at');end if;
 return gen_private.owns(s[2]) and gen_private.verified_email(auth.jwt()->>'email') and (new or o->>'status'<>'pending' or o->>'owner_uid'<>uid) and gen_private.keys(d,array['channel_id','owner_uid','applicant_email','reason','links','status','document_count','submitted_at','review_note','reviewed_by','reviewed_at','request_type','artist_name']) and d->>'channel_id'=s[2] and d->>'owner_uid'=uid and d->>'applicant_email'=auth.jwt()->>'email' and gen_private.str(d,'reason',1,3000) and gen_private.arr(d,'links',0,10) and d->>'status'='pending' and gen_private.num(d,'document_count',-1) between 0 and 3 and gen_private.stamped(d,'submitted_at') and d->>'review_note'='' and d->>'reviewed_by'='' and d->'reviewed_at'='null' and coalesce(d->>'request_type','standard') in ('standard','official_artist') and length(coalesce(d->>'artist_name',''))<=150 and (d->>'request_type' is distinct from 'official_artist' or length(d->>'artist_name')>0);
 when 'verification_audit' then return new and not del and gen_private.admin() and gen_private.keys(d,array['channel_id','action','admin_email','admin_uid','created_at']) and gen_private.str(d,'channel_id',1,100) and d->>'action' in ('approve','revoke_or_reject') and d->>'admin_email'=lower(auth.jwt()->>'email') and d->>'admin_uid'=uid and gen_private.stamped(d,'created_at');
 when 'channel_takedowns' then return new and not del and gen_private.admin() and gen_private.keys(d,array['channel_id','owner_uid','handle','reason','admin_uid','created_at']) and d->>'channel_id'=s[2] and d->>'owner_uid'=gen_private.doc('channels/'||s[2])->>'owner_uid' and d->>'handle'=gen_private.doc('channels/'||s[2])->>'handle' and gen_private.after_doc('channels/'||s[2],a) is null and gen_private.str(d,'reason',1,1000) and d->>'admin_uid'=uid and gen_private.stamped(d,'created_at');
 when 'channel_admin_actions' then return new and not del and gen_private.admin() and gen_private.keys(d,array['action','channel_id','target_channel','old_handle','new_handle','reason','admin_uid','created_at']) and d->>'action' in ('handle_reassign','delete_channel') and gen_private.str(d,'reason',1,1000) and d->>'admin_uid'=uid and gen_private.stamped(d,'created_at');
 else return false;end case;
 elsif n=4 then
 case r
 when 'users' then
 if s[2]<>uid then return false;end if;
 if s[3]='library' then return true;end if;
 if s[3]='broadcast_lists' then if del then return gen_private.owns(o->>'channel');end if;return gen_private.owns(d->>'channel') and gen_private.keys(d,array['channel','name','recipients','updated_at']) and gen_private.str(d,'name',1,80) and gen_private.arr(d,'recipients',1,100) and gen_private.stamped(d,'updated_at');end if;
 if s[3]='media_settings' then if not gen_private.owns(s[4]) then return false;end if;if del then return true;end if;return gen_private.keys(d,array['owner_uid','channel_id','updated_at','ring_audio','ring_video','wallpaper','chat_wallpapers','wallpaper_color']) and d->>'owner_uid'=uid and d->>'channel_id'=s[4] and gen_private.stamped(d,'updated_at') and jsonb_typeof(coalesce(d->'chat_wallpapers','{}'))='object' and (select count(*) from jsonb_object_keys(coalesce(d->'chat_wallpapers','{}')))<=50 and coalesce(d->>'wallpaper_color','#0b141a')~'^#[0-9a-fA-F]{6}$';end if;return false;
 when 'channels' then
 if s[3]='video_analytics' then return not del and gen_private.total_valid(o,d,s[2],'video',s[4],a);end if;
 if s[3]='video_subscriptions' then return not del and gen_private.total_valid(o,d,s[2],'video',s[4],a,true);end if;
 if s[3]<>'feed' then return false;end if;
 if del then return gen_private.edit(s[2]);end if;
 if not (gen_private.edit(s[2]) and gen_private.keys(d,array['channel_id','kind','created']) and jsonb_typeof(d->'created')='number' and d->>'channel_id'=s[2]) then return false;end if;
 parent:=gen_private.after_doc('content/'||s[4],a);if parent is not null then return parent->>'channel_id'=s[2] and parent->>'kind'=d->>'kind';end if;
 parent:=gen_private.after_doc('remixes/'||s[4],a);if parent is not null then return parent->>'channel_id'=s[2] and parent->>'owner_uid'=uid and gen_private.doc('content/'||(parent->>'source_id'))->>'kind'=d->>'kind';end if;
 parent:=gen_private.after_doc('status_refs/'||s[4],a);return parent->>'channel_id'=s[2] and parent->>'owner_uid'=uid and d->>'kind'='status';
 when 'collections' then
 parent:=gen_private.doc('collections/'||s[2]);
 if s[3]='analytics' then return not del and s[4]='main' and gen_private.total_valid(o,d,'','collection',s[2],a);end if;
 if s[3]='subscriptions' then return not del and s[4]='main' and gen_private.total_valid(o,d,'','collection',s[2],a,true);end if;
 if s[3]='pages' then if del then return gen_private.owns(parent->>'channel_id');end if;return gen_private.edit(parent->>'channel_id') and gen_private.keys(d,array['items','page']) and gen_private.arr(d,'items',0,100) and gen_private.num(d,'page',-1)>=0;end if;return false;
 when 'presence' then
 if s[3]<>'sessions' or not gen_private.owns(s[2]) then return false;end if;return del or (gen_private.keys(d,array['online','seen_at']) and jsonb_typeof(d->'online')='boolean' and gen_private.stamped(d,'seen_at'));
 when 'call_signals' then
 parent:=gen_private.after_doc('calls/'||s[4],a);return s[3]='incoming' and new and not del and gen_private.keys(d,array['call_id','created_at']) and d->>'call_id'=s[4] and gen_private.stamped(d,'created_at') and parent->>'caller_uid'=uid and parent->>'callee_channel'=s[2] and parent->>'status'='ringing' and gen_private.stamped(parent,'created_at');
 when 'verification_requests' then
 if s[3]<>'documents' then return false;end if;if del then return gen_private.admin() or gen_private.owns(s[2]);end if;
 parent:=gen_private.after_doc('verification_requests/'||s[2],a);return gen_private.owns(s[2]) and s[4] in ('0','1','2') and parent->>'owner_uid'=uid and parent->>'status'='pending' and gen_private.keys(d,array['name','mime','size','data','owner_uid','created_at']) and d->>'owner_uid'=uid and gen_private.stamped(d,'created_at') and gen_private.str(d,'name',1,120) and d->>'mime' in ('image/jpeg','image/png','image/webp','application/pdf') and gen_private.num(d,'size') between 1 and 409600 and gen_private.str(d,'data',1,546136);
 when 'artist_catalog' then
 if s[3]<>'items' or not gen_private.edit(s[2]) then return false;end if;if del then return true;end if;
 parent:=gen_private.doc('content/'||(d->>'content_id'));
 if not (gen_private.artist(s[2]) and gen_private.keys(d,array['channel_id','content_id','kind','release_date','platforms','updated_at']) and d->>'channel_id'=s[2] and d->>'kind' in ('release','music_video') and s[4]=(d->>'kind')||'__'||(d->>'content_id') and parent->>'channel_id'=s[2] and parent->>'visibility'='public' and parent->>'kind' in ('video','short','audio') and (d->>'kind'<>'music_video' or parent->>'kind' in ('video','short')) and (d->>'release_date'='' or d->>'release_date'~'^[0-9]{4}-[0-9]{2}-[0-9]{2}$') and gen_private.arr(d,'platforms',0,5) and gen_private.stamped(d,'updated_at')) then return false;end if;
 for v in select value from jsonb_array_elements(d->'platforms') loop if not (gen_private.keys(v,array['name','url']) and gen_private.str(v,'name',1,80) and gen_private.str(v,'url',0,2048) and (v->>'url'='' or v->>'url'~'^https://[^ ].*')) then return false;end if;end loop;return true;
 when 'chats' then
 if s[3]<>'messages' or del or not gen_private.chat_access(s[2]) then return false;end if;
 parent:=gen_private.doc('chats/'||s[2]);
 if not new then
 if coalesce((o->>'deleted')::boolean,false) then return false;end if;
 if gen_private.owns(o->>'sender') and gen_private.changed(o,d,array['text','edited_at']) then return gen_private.chat_access(s[2],true) and gen_private.stamped(d,'edited_at') and gen_private.str(d,'text',case when o->'media' is null or o->'media'='null' then 1 else 0 end,4000);end if;
 if gen_private.owns(o->>'sender') and gen_private.changed(o,d,array['text','media','reply','reactions','deleted','deleted_at']) then return d->>'text'='' and d->'media'='null' and d->'reply'='null' and d->'reactions'='{}' and d->>'deleted'='true' and gen_private.stamped(d,'deleted_at');end if;
 return gen_private.owns(gen_private.active()) and gen_private.changed(o,d,array['reactions']) and jsonb_typeof(d->'reactions')='object' and (select count(*) from jsonb_object_keys(d->'reactions'))<=300 and gen_private.changed(coalesce(o->'reactions','{}'),d->'reactions',array[gen_private.active()]) and length(coalesce(d->'reactions'->>gen_private.active(),''))<=32;
 end if;
 if not (gen_private.chat_access(s[2],true) and gen_private.keys(d,array['sender','text','created_at','kind','media','reply','forwarded','sticker']) and gen_private.owns(d->>'sender') and (coalesce(parent->>'mode','direct')='direct' and parent->'participants' ? (d->>'sender') or parent->>'mode' in ('group','channel') and d->>'sender'=gen_private.active()) and gen_private.stamped(d,'created_at') and gen_private.str(d,'text',0,4000) and jsonb_typeof(coalesce(d->'forwarded','false'))='boolean' and jsonb_typeof(coalesce(d->'sticker','false'))='boolean' and (d->>'sticker' is distinct from 'true' or d->>'kind'='image')) then return false;end if;
 v:=d->'reply';if v is not null and v<>'null' and not (gen_private.keys(v,array['id','sender','text']) and gen_private.str(v,'id',1,100) and gen_private.str(v,'text',0,180) and gen_private.doc('chats/'||s[2]||'/messages/'||(v->>'id'))->>'sender'=v->>'sender') then return false;end if;
 if coalesce(d->>'kind','text')='text' then return length(d->>'text')>0 and (d->'media' is null or d->'media'='null');end if;
 v:=d->'media';return gen_private.keys(v,array['public_id','resource_type','type','format','bytes','version','kind','role','channel','chat_id','owner_uid','proof']) and v->>'type'='authenticated' and v->>'role'='chat' and v->>'chat_id'=s[2] and v->>'channel'=d->>'sender' and v->>'owner_uid'=uid and v->>'kind'=d->>'kind' and gen_private.str(v,'proof',64,64) and v->>'public_id'~('^zen_g_vid/'||(d->>'sender')||'/chat/[a-zA-Z0-9_-]+$') and gen_private.num(v,'bytes')>0 and ((d->>'kind'='image' and v->>'resource_type'='image' and gen_private.num(v,'bytes')<=8388608 and v->>'format' in ('jpg','jpeg','png','webp','gif')) or (d->>'kind'='video' and v->>'resource_type'='video' and gen_private.num(v,'bytes')<=20971520 and v->>'format' in ('mp4','webm','mov','3gp','m4v')) or (d->>'kind'='audio' and v->>'resource_type'='video' and gen_private.num(v,'bytes')<=8388608 and v->>'format' in ('mp3','wav','ogg','webm','m4a','aac','mp4')));
 when 'content' then
 parent:=gen_private.doc('content/'||s[2]);
 case s[3]
 when 'comments' then
 if del then return o->>'owner_uid'=uid or gen_private.edit(parent->>'channel_id');end if;
 if new then return gen_private.keys(d,array['text','parent','channel_id','name','owner_uid','created','pinned','hearted']) and gen_private.owns(d->>'channel_id') and gen_private.read_content(parent) and d->>'owner_uid'=uid and gen_private.str(d,'text',1,5000) and d->>'name'=gen_private.doc('channels/'||(d->>'channel_id'))->>'name' and gen_private.str(d,'parent',0,210) and (d->>'parent'='' or gen_private.doc('content/'||s[2]||'/comments/'||(d->>'parent')) is not null) and abs(gen_private.num(d,'created',-1)-gen_private.ms())<=60000 and coalesce(d->'pinned','false')='false' and coalesce(d->'hearted','false')='false' and octet_length(d::text)<=32768;end if;
 return gen_private.edit(parent->>'channel_id') and gen_private.changed(o,d,array['pinned','hearted']) and jsonb_typeof(coalesce(d->'pinned','false'))='boolean' and jsonb_typeof(coalesce(d->'hearted','false'))='boolean';
 when 'reactions' then return (del or gen_private.unique_feedback(s[2],s[3],s[4],a)) and gen_private.owns(s[4]) and (del or (gen_private.keys(d,array['value']) and d->>'value' in ('-1','0','1') and gen_private.read_content(parent)));
 when 'votes' then return (del or gen_private.unique_feedback(s[2],s[3],s[4],a)) and gen_private.owns(s[4]) and (del or (gen_private.read_content(parent) and parent->>'poll_closed'='false' and gen_private.keys(d,array['choice']) and gen_private.num(d,'choice',-1)>=0 and gen_private.num(d,'choice')<jsonb_array_length(parent->'poll')));
 when 'views' then
 if del or s[4]<>uid or not gen_private.read_content(parent) then return false;end if;
 if new then return gen_private.keys(d,array['owner_uid','started_at','counted']) and d->>'owner_uid'=uid and gen_private.stamped(d,'started_at') and d->>'counted'='false';end if;
 return o->>'counted'='false' and d->>'counted'='true' and gen_private.changed(o,d,array['counted']) and gen_private.ts(o->'started_at')<=gen_private.ms()-30000;
 when 'metrics' then
 if del or s[4]<>'counts' or not gen_private.read_content(parent) then return false;end if;
 v:=gen_private.doc('content/'||s[2]||'/views/'||uid);w:=gen_private.after_doc('content/'||s[2]||'/views/'||uid,a);
 return v->>'counted'='false' and w->>'counted'='true' and gen_private.keys(d,array['views']) and gen_private.num(d,'views')=gen_private.num(o,'views')+1;
 when 'watch_totals' then
 if del or s[4]<>'main' or not gen_private.keys(d,array['seconds','last_session']) then return false;end if;
 v:=gen_private.doc('content/'||s[2]||'/playback_sessions/'||(d->>'last_session'));w:=gen_private.after_doc('content/'||s[2]||'/playback_sessions/'||(d->>'last_session'),a);delta:=gen_private.num(w,'seconds')-gen_private.num(v,'seconds');
 return v->>'owner_uid'=uid and gen_private.stamped(w,'updated_at') and delta>0 and delta<=60 and gen_private.num(d,'seconds')=gen_private.num(o,'seconds')+delta;
 when 'playback_sessions' then
 if del or not gen_private.read_content(parent) then return false;end if;
 if not gen_private.arr(d,'bins',10,10) then return false;end if;
 for v in select value from jsonb_array_elements(d->'bins') loop if jsonb_typeof(v)<>'number' or (v#>>'{}')::numeric<0 or (v#>>'{}')::numeric>gen_private.num(d,'seconds') then return false;end if;end loop;
 if new then return gen_private.keys(d,array['owner_uid','created_at','updated_at','seconds','counted','counted_at','device','source','entry_chapter','bins','country','chapter_seconds']) and d->>'owner_uid'=uid and gen_private.stamped(d,'created_at') and gen_private.stamped(d,'updated_at') and gen_private.num(d,'seconds',-1)=0 and d->>'counted'='false' and d->'counted_at'='null' and d->>'device' in ('phone','tablet','desktop') and d->>'source' in ('home','search','chapter_search','channel','external','direct') and gen_private.num(d,'entry_chapter',-2)>=-1 and d->>'country'='unknown' and d->'chapter_seconds'='{}';end if;
 delta:=gen_private.num(d,'seconds')-gen_private.num(o,'seconds');
 if not (o->>'owner_uid'=uid and gen_private.changed(o,d,array['updated_at','seconds','counted','counted_at','bins','chapter_seconds']) and gen_private.stamped(d,'updated_at') and delta between 0 and 60 and delta<=(gen_private.ms()-gen_private.ts(o->'updated_at'))/1000+5 and jsonb_typeof(d->'chapter_seconds')='object' and (select count(*) from jsonb_object_keys(d->'chapter_seconds'))<=200) then return false;end if;
 v:=gen_private.after_doc('content/'||s[2]||'/watch_totals/main',a);w:=gen_private.doc('content/'||s[2]||'/watch_totals/main');
 if delta>0 and not (gen_private.num(v,'seconds')=gen_private.num(w,'seconds')+delta and v->>'last_session'=s[4]) then return false;end if;
 v:=gen_private.doc('content/'||s[2]||'/views/'||uid);w:=gen_private.after_doc('content/'||s[2]||'/views/'||uid,a);
 return (d->'counted'=o->'counted' and d->'counted_at'=o->'counted_at') or (o->>'counted'='false' and d->>'counted'='true' and gen_private.stamped(d,'counted_at') and v->>'counted'='false' and w->>'counted'='true');
 else return false;end case;
 else return false;end case;
 end if;
 return false;
 exception when others then return false;
end $$;
-- Transform markers are interpreted on the server, never accepted as authoritative client timestamps.
create or replace function gen_private.resolve(v jsonb,old jsonb) returns jsonb language plpgsql stable set search_path='' as $$ declare k text;x jsonb;out jsonb;begin
 if jsonb_typeof(v)='object' and v->>'__op'='serverTimestamp' then return jsonb_build_object('__timestamp',gen_private.ms());end if;
 if jsonb_typeof(v)='object' and v->>'__op'='increment' then if jsonb_typeof(v->'amount')<>'number' then raise exception 'Invalid increment';end if;return to_jsonb(coalesce((old#>>'{}')::numeric,0)+(v->>'amount')::numeric);end if;
 if jsonb_typeof(v)='array' then select coalesce(jsonb_agg(gen_private.resolve(value,null)),'[]') into out from jsonb_array_elements(v);return out;end if;
 if jsonb_typeof(v)='object' then out:='{}';for k,x in select * from jsonb_each(v) loop out:=out||jsonb_build_object(k,gen_private.resolve(x,old->k));end loop;return out;end if;
 return v;
end $$;
create or replace function gen_private.set_deep(base jsonb,keys text[],v jsonb) returns jsonb language plpgsql immutable set search_path='' as $$ declare tail text[];begin
 if cardinality(keys)=1 then return jsonb_set(coalesce(base,'{}'),keys,v,true);end if;
 tail:=keys[2:cardinality(keys)];return jsonb_set(coalesce(base,'{}'),array[keys[1]],gen_private.set_deep(coalesce(base->keys[1],'{}'),tail,v),true);
end $$;
create or replace function gen_private.gen_commit(operations jsonb,preconditions jsonb default '[]') returns jsonb language plpgsql security definer set search_path='' as $$
declare a jsonb:='{}';op jsonb;p text;o jsonb;d jsonb;checkrow jsonb;k text;v jsonb;rev uuid;parts text[];begin
 if gen_private.uid() is null then raise exception 'Sign in required' using errcode='42501';end if;
 if jsonb_typeof(operations)<>'array' or jsonb_array_length(operations)>200 or jsonb_typeof(preconditions)<>'array' or jsonb_array_length(preconditions)>200 or octet_length(operations::text)>4194304 then raise exception 'Invalid batch';end if;
 -- Project-wide short transaction lock also serializes cross-document authorization dependencies.
 perform pg_advisory_xact_lock(704836209);
 for checkrow in select value from jsonb_array_elements(preconditions) loop
 select revision into rev from public.gen_documents where path=checkrow->>'path';
 if rev::text is distinct from checkrow->>'revision' then raise exception 'Transaction changed; retry' using errcode='40001';end if;
 end loop;
 for op in select value from jsonb_array_elements(operations) loop
 p:=op->>'path';parts:=string_to_array(p,'/');
 if p is null or length(p)>700 or p~'(^/|/$|//)' or cardinality(parts)%2<>0 or cardinality(parts)>4 or exists(select 1 from unnest(parts) part where part !~ '^[A-Za-z0-9_@.-]{1,210}$') then raise exception 'Invalid document path';end if;
 if a ? p then raise exception 'Duplicate operation path';end if;
 o:=gen_private.doc(p);
 if op->>'op'='delete' then d:=null;
 elsif op->>'op' in ('set','merge','update') then
 if jsonb_typeof(op->'data')<>'object' then raise exception 'Object data required';end if;
 if op->>'op'='update' and o is null then raise exception 'Document does not exist';end if;
 if op->>'op'='set' then d:=gen_private.resolve(op->'data',o);
 else d:=coalesce(o,'{}');for k,v in select * from jsonb_each(op->'data') loop d:=gen_private.set_deep(d,string_to_array(k,'.'),gen_private.resolve(v,o#>string_to_array(k,'.')));end loop;end if;
 else raise exception 'Invalid operation';end if;
 if d is not null and octet_length(d::text)>1048576 then raise exception 'Document too large';end if;
 a:=a||jsonb_build_object(p,d);
 end loop;
 for p,d in select * from jsonb_each(a) loop
 d:=nullif(d,'null');o:=gen_private.doc(p);
 if not coalesce(gen_private.can_write(p,o,d,a),false) then raise exception 'Permission denied for %',p using errcode='42501';end if;
 end loop;
 for p,d in select * from jsonb_each(a) loop
 if d='null' then delete from public.gen_documents where path=p;
 else parts:=string_to_array(p,'/');insert into public.gen_documents(path,collection_path,document_id,data) values(p,array_to_string(parts[1:cardinality(parts)-1],'/'),parts[cardinality(parts)],d) on conflict(path) do update set data=excluded.data,revision=gen_random_uuid(),updated_at=now();end if;
 end loop;
 return jsonb_build_object('ok',true,'writes',jsonb_array_length(operations));
end $$;
create or replace function public.gen_get(document_path text) returns jsonb language sql stable security invoker set search_path='' as $$ select jsonb_build_object('data',data,'revision',revision) from public.gen_documents where path=document_path $$;
create or replace function gen_private.value(d jsonb,id text,k text) returns jsonb language sql immutable set search_path='' as $$ select case when k='__name__' then to_jsonb(id) else d#>string_to_array(k,'.') end $$;
create or replace function gen_private.after_cursor(d jsonb,id text,orders jsonb,cursor_value jsonb) returns boolean language plpgsql immutable set search_path='' as $$ declare ord jsonb;k text;l jsonb;r jsonb;i integer:=0;direction text;begin
 for ord in select value from jsonb_array_elements(orders) loop
 k:=ord->>'field';direction:=ord->>'direction';l:=gen_private.value(d,id,k);
 if cursor_value->0 ? 'id' then r:=gen_private.value(cursor_value->0->'data',cursor_value->0->>'id',k);else r:=cursor_value->i;end if;
 if l is distinct from r then return case when direction='desc' then l<r else l>r end;end if;i:=i+1;
 end loop;
 if cursor_value->0 ? 'id' then return id>cursor_value->0->>'id';end if;return false;
end $$;
create or replace function public.gen_query(collection_path text,constraints jsonb default '[]') returns jsonb language plpgsql stable security invoker set search_path='' as $$
declare c jsonb;expr text;w text:='collection_path=$1';ordering text:='';lim integer:=100;orders jsonb:='[]';cursor_value jsonb;f text;cmp text;sql text;result jsonb;count_mode boolean:=false;limited boolean:=false;begin
 if length(collection_path)>700 or cardinality(string_to_array(collection_path,'/'))%2<>1 or jsonb_typeof(constraints)<>'array' or jsonb_array_length(constraints)>30 then raise exception 'Invalid query';end if;
 for c in select value from jsonb_array_elements(constraints) loop
 if c->>'kind'='count' then count_mode:=true;elsif c->>'kind'='limit' then limited:=true;lim:=least(200,greatest(0,(c->>'value')::integer));
 elsif c->>'kind'='where' then
 f:=c->>'field';if length(f)>200 then raise exception 'Invalid field';end if;
 expr:=format('gen_private.value(data,document_id,%L)',f);cmp:=c->>'op';
 if cmp in ('==','!=','>','>=','<','<=') then w:=w||format(' and %s %s %L::jsonb',expr,case cmp when '==' then '=' when '!=' then '<>' else cmp end,(c->'value')::text);
 elsif cmp='array-contains' then w:=w||format(' and %s @> %L::jsonb',expr,jsonb_build_array(c->'value')::text);
 elsif cmp in ('in','not-in') then w:=w||format(' and %s %s in (select value from jsonb_array_elements(%L::jsonb))',expr,case when cmp='not-in' then 'not' else '' end,(c->'value')::text);
 elsif cmp='array-contains-any' then w:=w||format(' and exists(select 1 from jsonb_array_elements(%s) x join jsonb_array_elements(%L::jsonb) y on x.value=y.value)',expr,(c->'value')::text);
 else raise exception 'Unsupported query operator';end if;
 elsif c->>'kind'='order' then
 if c->>'direction' not in ('asc','desc') then raise exception 'Invalid sort';end if;
 orders:=orders||jsonb_build_array(c);ordering:=ordering||format('gen_private.value(data,document_id,%L) %s,',c->>'field',c->>'direction');w:=w||format(' and gen_private.value(data,document_id,%L) is not null',c->>'field');
 elsif c->>'kind'='after' then cursor_value:=c->'values';
 else raise exception 'Unsupported query constraint';end if;
 end loop;
 if orders='[]' then orders:='[{"kind":"order","field":"__name__","direction":"asc"}]';end if;
 if cursor_value is not null then w:=w||format(' and gen_private.after_cursor(data,document_id,%L::jsonb,%L::jsonb)',orders::text,cursor_value::text);end if;
 if count_mode then sql:='select to_jsonb(count(*)) from (select 1 from public.gen_documents where '||w||case when limited then ' limit '||lim else '' end||') x';execute sql into result using collection_path;return result;end if;
 sql:='select coalesce(jsonb_agg(x),''[]''::jsonb) from (select path,data,revision from public.gen_documents where '||w||' order by '||ordering||'document_id asc limit '||lim||') x';
 execute sql into result using collection_path;return result;
end $$;
create or replace function public.gen_count(collection_path text,constraints jsonb default '[]') returns bigint language sql stable security invoker set search_path='' as $$ select (public.gen_query(collection_path,constraints||'[{"kind":"count"}]')#>>'{}')::bigint $$;
create or replace function public.gen_commit(operations jsonb,preconditions jsonb default '[]') returns jsonb language sql security invoker set search_path='' as $$ select gen_private.gen_commit(operations,preconditions) $$;
revoke all on all functions in schema gen_private from public,anon,authenticated;
grant execute on function gen_private.can_read(text,jsonb),gen_private.value(jsonb,text,text),gen_private.after_cursor(jsonb,text,jsonb,jsonb) to anon,authenticated;
revoke all on function public.gen_commit(jsonb,jsonb),public.gen_get(text),public.gen_query(text,jsonb),public.gen_count(text,jsonb) from public,anon,authenticated;
grant execute on function gen_private.gen_commit(jsonb,jsonb) to authenticated;
grant execute on function public.gen_get(text),public.gen_query(text,jsonb),public.gen_count(text,jsonb) to anon,authenticated;
grant execute on function public.gen_commit(jsonb,jsonb) to authenticated;
create or replace function gen_private.track_playback_lease() returns trigger language plpgsql security definer set search_path='' as $$
declare actor uuid;lease_type text;actor_text text;begin
 if new.collection_path='engagement_sessions' then actor_text:=new.data->>'uid';lease_type:='engagement';
 elsif new.collection_path like 'content/%/playback_sessions' then actor_text:=new.data->>'owner_uid';lease_type:='playback';else return new;end if;
 if actor_text !~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' then return new;end if;actor:=actor_text::uuid;
 insert into gen_private.playback_leases values(actor,lease_type,new.path) on conflict(uid,kind) do update set session_path=excluded.session_path;return new;
end $$;
drop trigger if exists gen_track_playback_lease on public.gen_documents;
create trigger gen_track_playback_lease after insert on public.gen_documents for each row execute function gen_private.track_playback_lease();
create or replace function gen_private.media_quota(action_name text) returns jsonb language plpgsql volatile security definer set search_path='' as $$ begin
 if action_name='upload' then return gen_private.consume_action('upload',60,3600);elsif action_name='upload_transfer' then return gen_private.consume_action('upload_transfer',60,3600);elsif action_name='call' then return gen_private.consume_action('call',20,60);else raise exception 'Unsupported action';end if;
end $$;
create or replace function gen_private.room_invite_preview(invite_token text) returns jsonb language plpgsql volatile security definer set search_path='' as $$
declare i jsonb;r jsonb;q jsonb;begin
 if auth.uid() is null then raise exception 'Sign in required' using errcode='42501';end if;
 q:=gen_private.consume_action('invite_preview',30,60);if q->>'allowed'<>'true' then raise exception 'Try again later' using errcode='54000';end if;
 if invite_token !~ '^[a-zA-Z0-9_-]{32,128}$' then raise exception 'Invitation unavailable';end if;
 i:=gen_private.doc('room_invites/'||invite_token);r:=gen_private.doc('chats/'||(i->>'room'));
 if i is null or r is null or i->>'owner' is distinct from r->>'owner' or r->>'mode' not in ('group','channel') or gen_private.ts(i->'created_at')<=gen_private.ms()-604800000 then raise exception 'Invitation unavailable';end if;
 return jsonb_build_object('room',i->>'room','name',r->>'name','mode',r->>'mode');
end $$;

-- Keep the latest valid existing session usable without trusting old Firebase UID strings.
insert into gen_private.playback_leases(uid,kind,session_path)
select distinct on(actor,lease_kind) actor,lease_kind,path from (
 select (data->>'uid')::uuid actor,'engagement'::text lease_kind,path,updated_at from public.gen_documents where collection_path='engagement_sessions' and data->>'uid' ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
 union all
 select (data->>'owner_uid')::uuid,'playback',path,updated_at from public.gen_documents where collection_path like 'content/%/playback_sessions' and data->>'owner_uid' ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
) q order by actor,lease_kind,updated_at desc,path desc on conflict(uid,kind) do nothing;

create or replace function public.gen_media_quota(action_name text) returns jsonb language sql volatile security invoker set search_path='' as $$select gen_private.media_quota(action_name)$$;
create or replace function public.gen_room_invite_preview(invite_token text) returns jsonb language sql volatile security invoker set search_path='' as $$select gen_private.room_invite_preview(invite_token)$$;
revoke all on function gen_private.consume_action(text,integer,integer),gen_private.session_allowed(text,jsonb,jsonb,jsonb),gen_private.unique_feedback(text,text,text,jsonb),gen_private.track_playback_lease(),gen_private.media_quota(text),gen_private.room_invite_preview(text),public.gen_media_quota(text),public.gen_room_invite_preview(text) from public,anon,authenticated;
grant execute on function gen_private.media_quota(text),gen_private.room_invite_preview(text),public.gen_media_quota(text),public.gen_room_invite_preview(text) to authenticated;

do $$ begin if not exists(select 1 from pg_publication_tables where pubname='supabase_realtime' and schemaname='public' and tablename='gen_documents') then alter publication supabase_realtime add table public.gen_documents;end if;end $$;
