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
