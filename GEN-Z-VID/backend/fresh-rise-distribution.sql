-- Fresh Rise: content-level distribution and verified-account unique exposure targets.
create table gen_private.feed_metrics(
 id text primary key,created numeric not null default 0,kind text not null,duration numeric not null default 0,category text not null default '',topics tsvector not null,
 impressions bigint not null default 0,watch_seconds numeric not null default 0,completions bigint not null default 0,likes bigint not null default 0,shares bigint not null default 0,
 historical_watch_seconds numeric not null default 0,last_served timestamptz
);
create table gen_private.feed_viewers(
 uid uuid not null,content_id text not null references gen_private.feed_metrics(id) on delete cascade,
 offered_at timestamptz not null default now(),first_shown timestamptz,last_shown timestamptz,seconds numeric not null default 0,liked boolean not null default false,shared boolean not null default false,
 primary key(uid,content_id)
);
create index feed_viewers_content_recent on gen_private.feed_viewers(content_id,last_shown);
create index feed_viewers_user_history on gen_private.feed_viewers(uid,last_shown desc);
create index feed_viewers_expired_offer on gen_private.feed_viewers(offered_at) where first_shown is null;
create index feed_metrics_fair on gen_private.feed_metrics(impressions,last_served,id);
create index feed_metrics_topics on gen_private.feed_metrics using gin(topics);
create table gen_private.feed_resurrect(content_id text primary key references gen_private.feed_metrics(id) on delete cascade,sampled_at timestamptz not null default now());
alter table gen_private.feed_metrics enable row level security;
alter table gen_private.feed_viewers enable row level security;
alter table gen_private.feed_resurrect enable row level security;
revoke all on gen_private.feed_metrics,gen_private.feed_viewers,gen_private.feed_resurrect from public,anon,authenticated;
create or replace function gen_private.feed_index(p text,d jsonb) returns void language plpgsql security definer set search_path='' as $$
begin
 if split_part(p,'/',1)<>'content' or cardinality(string_to_array(p,'/'))<>2 then return;end if;
 if d->>'kind' not in ('video','short') then delete from gen_private.feed_metrics where id=split_part(p,'/',2);return;end if;
 insert into gen_private.feed_metrics(id,created,kind,duration,category,topics) values(split_part(p,'/',2),gen_private.num(d,'created'),d->>'kind',greatest(0,gen_private.num(d,'youtube_duration',gen_private.num(d,'duration'))),coalesce(d->>'category',''),to_tsvector('simple'::regconfig,coalesce(d->>'title','')||' '||coalesce(d->>'tags','')))
 on conflict(id) do update set created=excluded.created,kind=excluded.kind,duration=excluded.duration,category=excluded.category,topics=excluded.topics;
end $$;
create or replace function gen_private.feed_sync() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if TG_OP='DELETE' then if old.collection_path='content' then delete from gen_private.feed_metrics where id=old.document_id;end if;return old;end if;
 if new.collection_path='content' then perform gen_private.feed_index(new.path,new.data);elsif new.collection_path~'^content/[^/]+/watch_totals$' and new.document_id='main' then update gen_private.feed_metrics set historical_watch_seconds=greatest(historical_watch_seconds,gen_private.num(new.data,'seconds')) where id=split_part(new.path,'/',2);end if;return new;
end $$;
revoke all on function gen_private.feed_index(text,jsonb),gen_private.feed_sync() from public,anon,authenticated;
create trigger gen_feed_content_sync after insert or update or delete on public.gen_documents for each row execute function gen_private.feed_sync();
do $$declare r record;begin for r in select path,data from public.gen_documents where collection_path='content' loop perform gen_private.feed_index(r.path,r.data);end loop;end $$;
update gen_private.feed_metrics m set historical_watch_seconds=greatest(0,gen_private.num(d.data,'seconds')) from public.gen_documents d where d.path='content/'||m.id||'/watch_totals/main';
create or replace function gen_private.feed_quality(imps bigint,seconds numeric,duration numeric,likes bigint,shares bigint) returns numeric language sql immutable parallel safe set search_path='' as $$
 select case when imps=0 then 0 else .6*case when duration>0 then least(1,greatest(0,seconds)/greatest(1,duration*imps)) else 0 end+.25*least(1,likes::numeric/imps)+.15*least(1,shares::numeric/imps) end
$$;
create or replace function gen_private.feed_target(imps bigint,quality numeric) returns integer language sql immutable parallel safe set search_path='' as $$select case when imps>=500 and quality>=.45 then 5000 when imps>=100 and quality>=.35 then 500 else 100 end$$;
create or replace function gen_private.refresh_feed_resurrect() returns integer language plpgsql security definer set search_path='' as $$
declare n integer;begin
 -- Keep historical unique viewers; discard only unviewed, expired offers.
 delete from gen_private.feed_viewers where first_shown is null and offered_at<now()-interval '1 day';
 delete from gen_private.feed_resurrect;
 insert into gen_private.feed_resurrect(content_id)
 select m.id from gen_private.feed_metrics m join gen_private.search_catalog c on c.path='content/'||m.id
 where m.created<gen_private.ms()-14*86400000::numeric and c.channel_public and c.item_public and not c.draft and c.publish_at<=gen_private.ms() and (c.expires=0 or c.expires>gen_private.ms())
 and ((m.impressions>=5 and m.duration>0 and m.watch_seconds/greatest(1,m.duration*m.impressions)>=.35) or m.historical_watch_seconds>=greatest(60,m.duration*.35))
 and (select count(*) from gen_private.feed_viewers v where v.content_id=m.id and v.last_shown>now()-interval '7 days')<10
 order by random() limit 64;
 get diagnostics n=row_count;return n;
end $$;
revoke all on function gen_private.refresh_feed_resurrect(),gen_private.feed_quality(bigint,numeric,numeric,bigint,bigint),gen_private.feed_target(bigint,numeric) from public,anon,authenticated;
-- Server issues an offer. Impressions are acknowledged separately after visible dwell.
create or replace function gen_private.distribution_feed(mode text default 'all',context_id text default '',category_hint text default '',page_size integer default 20)
returns jsonb language plpgsql security definer set search_path='' as $$
declare viewer uuid:=auth.uid();pool jsonb;chosen text[]:='{}';answer jsonb:='[]';candidate jsonb;slot integer;explore boolean;needle tsquery;terms text;stamp numeric:=gen_private.ms();begin
 if mode not in ('all','video','short') or page_size<1 or page_size>30 or length(context_id)>128 or length(category_hint)>80 then raise exception 'Invalid feed request';end if;
 if viewer is not null and (select count(*) from gen_private.feed_viewers where uid=viewer and offered_at>now()-interval '1 minute')>300 then raise exception 'Feed rate limit reached';end if;
 if context_id<>'' then
  select string_agg(quote_literal(word),' | ') into terms from (select unnest(tsvector_to_array(m.topics)) word from gen_private.feed_metrics m join gen_private.search_catalog c on c.path='content/'||m.id where m.id=context_id and c.channel_public and c.item_public and not c.draft and c.publish_at<=stamp and (c.expires=0 or c.expires>stamp) limit 16) x;
 else
  select string_agg(quote_literal(word),' | ') into terms from (select distinct unnest(tsvector_to_array(m.topics)) word from gen_private.feed_viewers v join gen_private.feed_metrics m on m.id=v.content_id where v.uid=viewer and v.seconds>=least(30,m.duration*.4) and m.duration>0 order by word limit 16) x;
 end if;
 if terms is not null then needle:=to_tsquery('simple'::regconfig,terms);end if;
 with candidate_ids as materialized(
  (select m.id from gen_private.feed_metrics m join gen_private.search_catalog c on c.path='content/'||m.id where c.channel_public and c.item_public and not c.draft and c.publish_at<=stamp and (c.expires=0 or c.expires>stamp) and (mode='all' or m.kind=mode) and not exists(select 1 from gen_private.feed_viewers v where v.uid=viewer and v.content_id=m.id and (v.first_shown is not null and (v.last_shown>now()-interval '7 days' or not(v.liked or v.seconds>=30)) or v.first_shown is null and v.offered_at>now()-interval '2 hours')) order by m.last_served asc nulls first,m.id limit 160)
  union (select m.id from gen_private.feed_metrics m where (mode='all' or m.kind=mode) order by m.created desc limit 120)
  union (select m.id from gen_private.feed_metrics m where needle is not null and m.topics@@needle and (mode='all' or m.kind=mode) order by m.last_served asc nulls first limit 120)
  union (select content_id from gen_private.feed_resurrect)
 ), eligible as materialized(
  select m.id,m.last_served,gen_private.feed_target(m.impressions,q.quality)-m.impressions as deficit,
   ((case when m.impressions<100 then 100 else 0 end)+case when needle is not null and m.topics@@needle then 20 else 0 end+case when category_hint<>'' and m.category=category_hint then 10 else 0 end+30*q.quality-ln(1+greatest(0,((stamp-m.created)/86400000)::double precision))/(1+8*q.quality)) as score,
   r.content_id is not null as resurrect
  from gen_private.feed_metrics m join gen_private.search_catalog c on c.path='content/'||m.id
  left join gen_private.feed_viewers v on v.uid=viewer and v.content_id=m.id
  left join gen_private.feed_resurrect r on r.content_id=m.id
  cross join lateral(select (.9*gen_private.feed_quality(m.impressions,m.watch_seconds,m.duration,m.likes,m.shares)+.1*case when m.impressions>0 then least(1,m.completions::numeric/m.impressions) else 0 end) quality) q
  where m.id in(select id from candidate_ids) and c.channel_public and c.item_public and not c.draft and c.publish_at<=stamp and (c.expires=0 or c.expires>stamp) and m.id<>context_id and (mode='all' or m.kind=mode)
   and (v.uid is null or (v.first_shown is null and v.offered_at<now()-interval '2 hours') or (v.last_shown<now()-interval '7 days' and (v.liked or v.seconds>=30)))
 ), combined as(
  (select * from eligible order by score desc,id limit 120)
  union (select * from eligible order by (deficit>0) desc,last_served asc nulls first,random() limit 120)
  union (select * from eligible where resurrect order by random() limit 64)
 )select coalesce(jsonb_agg(to_jsonb(x)),'[]') into pool from combined x;
 for slot in 1..page_size loop
  explore:=slot%10 in (3,6,9);
  select value into candidate from jsonb_array_elements(pool) where not(value->>'id'=any(chosen))
  order by case when explore and slot%10=6 then (value->>'resurrect')::boolean else false end desc,
   case when explore then (value->>'deficit')::numeric>0 else false end desc,
   case when not explore then (value->>'score')::numeric else null end desc,
   case when explore then (value->>'last_served')::timestamptz else null end asc nulls first,random() limit 1;
  exit when candidate is null;chosen:=array_append(chosen,candidate->>'id');
  answer:=answer||jsonb_build_array(jsonb_build_object('id',candidate->>'id','lane',case when explore then 'explore' else 'for-you' end,'score',(candidate->>'score')::numeric));
 end loop;
 if viewer is not null and pg_database_size(current_database())<440*1024*1024 then
  insert into gen_private.feed_viewers(uid,content_id) select viewer,unnest(chosen) on conflict(uid,content_id) do update set offered_at=now();
  update gen_private.feed_metrics set last_served=now() where id=any(chosen);
 end if;
 return jsonb_build_object('items',coalesce((select jsonb_agg(jsonb_build_object('id',x->>'id','lane',x->>'lane','score',x->'score','data',d.data) order by ordinal) from jsonb_array_elements(answer) with ordinality a(x,ordinal) join public.gen_documents d on d.path='content/'||(x->>'id') join gen_private.search_catalog c on c.path=d.path where c.channel_public and c.item_public and not c.draft and c.publish_at<=stamp and (c.expires=0 or c.expires>stamp)),'[]'::jsonb),'baselineTarget',100,'measurement','unique signed-in accounts');
end $$;
revoke all on function gen_private.distribution_feed(text,text,text,integer) from public,anon,authenticated;
grant execute on function gen_private.distribution_feed(text,text,text,integer) to anon,authenticated;
create or replace function public.gen_distribution_feed(mode text default 'all',context_id text default '',category_hint text default '',page_size integer default 20) returns jsonb language sql security invoker set search_path='' as $$select gen_private.distribution_feed(mode,context_id,category_hint,page_size)$$;
revoke all on function public.gen_distribution_feed(text,text,text,integer) from public;
grant execute on function public.gen_distribution_feed(text,text,text,integer) to anon,authenticated;
alter table gen_private.feed_viewers add column last_report timestamptz;
create or replace function gen_private.distribution_event(content_id text,event_kind text,seconds_delta numeric default 0) returns jsonb language plpgsql security definer set search_path='' as $$
declare viewer uuid:=auth.uid();v gen_private.feed_viewers%rowtype;m gen_private.feed_metrics%rowtype;delta numeric:=0;is_like boolean;new_complete integer;begin
 if viewer is null then return '{"recorded":false,"reason":"signed-in account required"}'::jsonb;end if;
 if event_kind not in ('impression','watch','like','share') or seconds_delta<0 or seconds_delta>30 then raise exception 'Invalid feed event';end if;
 if not exists(select 1 from gen_private.search_catalog c where c.path='content/'||content_id and c.channel_public and c.item_public and not c.draft and c.publish_at<=gen_private.ms() and (c.expires=0 or c.expires>gen_private.ms())) then return '{"recorded":false}'::jsonb;end if;
 if gen_private.doc('content/'||content_id)->>'owner_uid'=viewer::text then return '{"recorded":false,"reason":"own content"}'::jsonb;end if;
 -- One viewer row + metric row lock prevents duplicate counts from concurrent tabs.
 select * into v from gen_private.feed_viewers f where f.uid=viewer and f.content_id=distribution_event.content_id for update;
 if not found or v.offered_at<now()-interval '2 hours' then return '{"recorded":false,"reason":"no current offer"}'::jsonb;end if;
 select * into m from gen_private.feed_metrics where id=content_id for update;
 if event_kind='impression' then
  if now()-v.offered_at<interval '1 second' then return '{"recorded":false,"reason":"dwell pending"}'::jsonb;end if;
  update gen_private.feed_viewers f set first_shown=coalesce(f.first_shown,now()),last_shown=now(),last_report=coalesce(f.last_report,now()) where f.uid=viewer and f.content_id=distribution_event.content_id;
  if v.first_shown is null then update gen_private.feed_metrics set impressions=impressions+1 where id=content_id;end if;
 elsif v.first_shown is null then return '{"recorded":false,"reason":"impression required"}'::jsonb;
 elsif event_kind='watch' then
  delta:=least(seconds_delta,15,greatest(0,extract(epoch from now()-coalesce(v.last_report,v.last_shown))),greatest(0,case when m.duration>0 then m.duration else 21600 end-v.seconds));
  new_complete:=case when m.duration>0 and v.seconds<m.duration*.9 and v.seconds+delta>=m.duration*.9 then 1 else 0 end;
  update gen_private.feed_viewers f set seconds=f.seconds+delta,last_report=now() where f.uid=viewer and f.content_id=distribution_event.content_id;
  update gen_private.feed_metrics set watch_seconds=watch_seconds+delta,completions=completions+new_complete where id=content_id;
 elsif event_kind='like' then
  is_like:=coalesce(gen_private.owns(gen_private.active()) and gen_private.num(gen_private.doc('content/'||content_id||'/reactions/'||gen_private.active()),'value')=1,false);
  if is_like is distinct from v.liked then
   update gen_private.feed_viewers f set liked=is_like where f.uid=viewer and f.content_id=distribution_event.content_id;
   update gen_private.feed_metrics set likes=greatest(0,likes+case when is_like then 1 else -1 end) where id=content_id;
  end if;
 elsif event_kind='share' and not v.shared then
  update gen_private.feed_viewers f set shared=true where f.uid=viewer and f.content_id=distribution_event.content_id;
  update gen_private.feed_metrics set shares=shares+1 where id=content_id;
 end if;
 return jsonb_build_object('recorded',true,'watchDelta',delta);
end $$;
revoke all on function gen_private.distribution_event(text,text,numeric) from public,anon,authenticated;
grant execute on function gen_private.distribution_event(text,text,numeric) to authenticated;
create or replace function public.gen_distribution_event(content_id text,event_kind text,seconds_delta numeric default 0) returns jsonb language sql security invoker set search_path='' as $$select gen_private.distribution_event(content_id,event_kind,seconds_delta)$$;
revoke all on function public.gen_distribution_event(text,text,numeric) from public,anon,authenticated;
grant execute on function public.gen_distribution_event(text,text,numeric) to authenticated;
select gen_private.refresh_feed_resurrect();
create or replace function gen_private.distribution_status(cid text) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or not coalesce(gen_private.edit(cid),false) then raise exception 'Channel access required' using errcode='42501';end if;
 return (select jsonb_build_object('content',count(*),'uniqueExposures',coalesce(sum(m.impressions),0),'baselinePending',count(*) filter(where m.impressions<100),'stage500',count(*) filter(where m.impressions>=100 and m.impressions<500 and gen_private.feed_target(m.impressions,.9*gen_private.feed_quality(m.impressions,m.watch_seconds,m.duration,m.likes,m.shares)+.1*case when m.impressions>0 then least(1,m.completions::numeric/m.impressions) else 0 end)>=500),'stage5000',count(*) filter(where m.impressions>=500 and m.impressions<5000 and gen_private.feed_target(m.impressions,.9*gen_private.feed_quality(m.impressions,m.watch_seconds,m.duration,m.likes,m.shares)+.1*case when m.impressions>0 then least(1,m.completions::numeric/m.impressions) else 0 end)>=5000),'trafficDependent',true,'measurement','Unique signed-in accounts; viewport dwell at least 1 second; own-channel views excluded') from gen_private.feed_metrics m join gen_private.search_catalog c on c.path='content/'||m.id where c.channel_id=cid);
end $$;
revoke all on function gen_private.distribution_status(text) from public,anon,authenticated;
grant execute on function gen_private.distribution_status(text) to authenticated;
create or replace function public.gen_distribution_status(cid text) returns jsonb language sql stable security invoker set search_path='' as $$select gen_private.distribution_status(cid)$$;
revoke all on function public.gen_distribution_status(text) from public,anon,authenticated;
grant execute on function public.gen_distribution_status(text) to authenticated;
