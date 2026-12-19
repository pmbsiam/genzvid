alter table gen_private.search_catalog add column if not exists created numeric not null default 0;
create or replace function gen_private.index_search_row(p text,d jsonb) returns void language plpgsql security definer set search_path='' as $$
declare parts text[]:=string_to_array(p,'/');r text;cid text;cp boolean;begin
 if cardinality(parts)<>2 or parts[1] not in ('content','channels','collections') then return;end if;
 r:=parts[1];cid:=case when r='channels' then parts[2] else d->>'channel_id' end;
 cp:=case when r='channels' then coalesce(d->>'visibility','public')='public' else coalesce(gen_private.doc('channels/'||cid)->>'visibility','public')='public' and gen_private.doc('channels/'||cid) is not null end;
 insert into gen_private.search_catalog(path,id,type,kind,media_type,channel_id,channel_public,item_public,draft,publish_at,expires,chapter_search,vector,created) values(p,parts[2],case r when 'channels' then 'channel' when 'collections' then 'collection' else 'content' end,d->>'kind',coalesce(d->>'media_type',''),cid,cp,case when r='content' then d->>'visibility'='public' else coalesce(d->>'visibility','public')='public' end,case when r='content' then coalesce((d->>'draft')::boolean,false) else false end,case when r='content' then gen_private.num(d,'publish_at',1e30) else 0 end,case when r='content' then gen_private.num(d,'expires') else 0 end,coalesce((d->>'chapter_search')::boolean,true),gen_private.search_vector(d),gen_private.num(d,'created'))
 on conflict(path) do update set id=excluded.id,type=excluded.type,kind=excluded.kind,media_type=excluded.media_type,channel_id=excluded.channel_id,channel_public=excluded.channel_public,item_public=excluded.item_public,draft=excluded.draft,publish_at=excluded.publish_at,expires=excluded.expires,chapter_search=excluded.chapter_search,vector=excluded.vector,created=excluded.created;
end $$;

update gen_private.search_catalog c set created=gen_private.num(d.data,'created') from public.gen_documents d where d.path=c.path;
create index if not exists search_catalog_channel_page on gen_private.search_catalog(channel_id,type,created desc,id);
-- Private read helper: one channel authorization check, indexed bounded pages.
create or replace function gen_private.channel_page(cid text,mode text default 'home',cursor_value jsonb default null,page_size integer default 24,summary boolean default false)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare answer jsonb;editor boolean;stamp numeric:=gen_private.ms();begin
 if cid is null or length(cid)>128 or page_size<1 or page_size>48 or mode not in ('home','video','short','audio','image','text','community','status','collections','show','course','podcast','broadcast') then raise exception 'Invalid channel page';end if;
 if not coalesce(gen_private.visible(cid),false) then raise exception 'Channel unavailable' using errcode='42501';end if;
 editor:=coalesce(gen_private.edit(cid),false);
 if summary then
 select jsonb_build_object('videos',count(*) filter(where c.type='content' and c.kind in ('video','short')),'shorts',count(*) filter(where c.type='content' and c.kind='short'),'playlists',count(*) filter(where c.type='collection')) into answer
 from gen_private.search_catalog c where c.channel_id=cid and c.type in ('content','collection') and
 (c.type='collection' or editor or (not c.draft and c.publish_at<=stamp and (c.expires=0 or c.expires>stamp) and (c.item_public or gen_private.read_content(gen_private.doc(c.path)))));
 return answer;
 end if;
 with candidates as materialized (
 select c.path,c.id,c.created from gen_private.search_catalog c where c.channel_id=cid and
 ((mode in ('collections','show','course','podcast','broadcast') and c.type='collection' and (mode='collections' or c.kind=mode)) or
 (mode not in ('collections','show','course','podcast','broadcast') and c.type='content' and (mode='home' or c.kind=mode or (mode in ('audio','image') and c.media_type=mode) or (mode='text' and c.kind='community' and c.media_type='')))) and
 (c.type='collection' or editor or (not c.draft and c.publish_at<=stamp and (c.expires=0 or c.expires>stamp) and (c.item_public or gen_private.read_content(gen_private.doc(c.path))))) and
 (cursor_value is null or c.created<(cursor_value->>'created')::numeric or (c.created=(cursor_value->>'created')::numeric and c.id>cursor_value->>'id'))
 order by c.created desc,c.id asc limit page_size+1
 ), page as materialized(select * from candidates order by created desc,id asc limit page_size)
 select jsonb_build_object('items',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'data',d.data) order by p.created desc,p.id) from page p join public.gen_documents d on d.path=p.path),'[]'::jsonb),'hasMore',(select count(*)>page_size from candidates),'cursor',(select jsonb_build_object('id',id,'created',created) from page order by created asc,id desc limit 1)) into answer;
 return answer;
end $$;
revoke all on function gen_private.channel_page(text,text,jsonb,integer,boolean) from public,anon,authenticated;
grant execute on function gen_private.channel_page(text,text,jsonb,integer,boolean) to anon,authenticated;
create or replace function public.gen_channel_page(cid text,mode text default 'home',cursor_value jsonb default null,page_size integer default 24,summary boolean default false) returns jsonb language sql stable security invoker set search_path='' as $$select gen_private.channel_page(cid,mode,cursor_value,page_size,summary)$$;
revoke all on function public.gen_channel_page(text,text,jsonb,integer,boolean) from public,anon,authenticated;
grant execute on function public.gen_channel_page(text,text,jsonb,integer,boolean) to anon,authenticated;
