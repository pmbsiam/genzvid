-- Search current visible records in PostgreSQL, without shipping the entire catalog to phones.
create or replace function gen_private.search_vector(d jsonb) returns tsvector language sql immutable parallel safe set search_path='' as $$
 select setweight(to_tsvector('simple'::regconfig,coalesce(d->>'title','')||' '||coalesce(d->>'name','')||' '||coalesce(d->>'handle','')),'A')
 ||setweight(to_tsvector('simple'::regconfig,coalesce(d->>'tags','')||' '||coalesce(d->>'actors','')||' '||coalesce(d->>'artist','')||' '||coalesce(d->>'cast','')),'B')
 ||setweight(to_tsvector('simple'::regconfig,coalesce(d->>'description','')||' '||coalesce(d->>'channel_name','')||' '||coalesce(d->>'imported_chapters','')),'C')
$$;
revoke all on function gen_private.search_vector(jsonb) from public;
grant execute on function gen_private.search_vector(jsonb) to anon,authenticated;
create table if not exists gen_private.search_catalog(
 path text primary key,id text not null,type text not null,kind text,media_type text,
 channel_id text,channel_public boolean not null,item_public boolean not null,
 draft boolean not null,publish_at numeric not null,expires numeric not null,
 chapter_search boolean not null,vector tsvector not null
);
alter table gen_private.search_catalog enable row level security;
revoke all on gen_private.search_catalog from public,anon,authenticated;
grant select on gen_private.search_catalog to anon,authenticated;
create policy public_search_catalog_read on gen_private.search_catalog for select to anon,authenticated using(
 channel_public and item_public and not draft and publish_at<=floor(extract(epoch from now())*1000)
 and (expires=0 or expires>floor(extract(epoch from now())*1000))
);
create index search_catalog_channel on gen_private.search_catalog(channel_id);
create index search_catalog_vector on gen_private.search_catalog using gin(vector);
create or replace function gen_private.index_search_row(p text,d jsonb) returns void language plpgsql security definer set search_path='' as $$
declare parts text[]:=string_to_array(p,'/');r text;cid text;cp boolean;begin
 if cardinality(parts)<>2 or parts[1] not in ('content','channels','collections') then return;end if;
 r:=parts[1];cid:=case when r='channels' then parts[2] else d->>'channel_id' end;
 cp:=case when r='channels' then coalesce(d->>'visibility','public')='public' else coalesce(gen_private.doc('channels/'||cid)->>'visibility','public')='public' and gen_private.doc('channels/'||cid) is not null end;
 insert into gen_private.search_catalog values(p,parts[2],case r when 'channels' then 'channel' when 'collections' then 'collection' else 'content' end,d->>'kind',coalesce(d->>'media_type',''),cid,cp,case when r='content' then d->>'visibility'='public' else coalesce(d->>'visibility','public')='public' end,case when r='content' then coalesce((d->>'draft')::boolean,false) else false end,case when r='content' then gen_private.num(d,'publish_at',1e30) else 0 end,case when r='content' then gen_private.num(d,'expires') else 0 end,coalesce((d->>'chapter_search')::boolean,true),gen_private.search_vector(d))
 on conflict(path) do update set id=excluded.id,type=excluded.type,kind=excluded.kind,media_type=excluded.media_type,channel_id=excluded.channel_id,channel_public=excluded.channel_public,item_public=excluded.item_public,draft=excluded.draft,publish_at=excluded.publish_at,expires=excluded.expires,chapter_search=excluded.chapter_search,vector=excluded.vector;
end $$;
create or replace function gen_private.sync_search_catalog() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if TG_OP='DELETE' then
  delete from gen_private.search_catalog where path=old.path;
  if old.collection_path='channels' then update gen_private.search_catalog set channel_public=false where channel_id=old.document_id;end if;
  return old;
 end if;
 if TG_OP='UPDATE' and old.path<>new.path then delete from gen_private.search_catalog where path=old.path;end if;
 perform gen_private.index_search_row(new.path,new.data);
 if new.collection_path='channels' then
  update gen_private.search_catalog set channel_public=coalesce(new.data->>'visibility','public')='public' where channel_id=new.document_id and channel_public is distinct from (coalesce(new.data->>'visibility','public')='public');
 end if;
 return new;
end $$;
revoke all on function gen_private.index_search_row(text,jsonb),gen_private.sync_search_catalog() from public,anon,authenticated;
create trigger gen_documents_search_sync after insert or update or delete on public.gen_documents for each row execute function gen_private.sync_search_catalog();
do $$ declare r record;begin for r in select path,data from public.gen_documents where collection_path in ('content','channels','collections') loop perform gen_private.index_search_row(r.path,r.data);end loop;end $$;
create or replace function gen_private.public_search_match(p text,mode text,needle tsquery) returns boolean language sql stable security definer set search_path='' as $$
 select coalesce((select case mode
  when 'title' then to_tsvector('simple'::regconfig,coalesce(d.data->>'title',''))@@needle
  when 'description' then to_tsvector('simple'::regconfig,coalesce(d.data->>'description',''))@@needle
  when 'tags' then to_tsvector('simple'::regconfig,coalesce(d.data->>'tags',''))@@needle
  when 'mentions' then exists(select 1 from regexp_matches(coalesce(d.data->>'description',''),'@[[:alnum:]_-]+','g') m where to_tsvector('simple'::regconfig,m[1])@@needle)
  when 'chapters' then to_tsvector('simple'::regconfig,coalesce(d.data->>'imported_chapters','')||' '||coalesce((select string_agg(line,' ') from regexp_split_to_table(coalesce(d.data->>'description',''),chr(10)) line where line~'^[[:space:]]*[0-9]+:[0-9]+(:[0-9]+)?[[:space:]]+'),''))@@needle
  else false end
  from public.gen_documents d join gen_private.search_catalog c on c.path=d.path
  where d.path=p and c.channel_public and c.item_public and not c.draft and c.publish_at<=floor(extract(epoch from now())*1000) and (c.expires=0 or c.expires>floor(extract(epoch from now())*1000))),false)
$$;
revoke all on function gen_private.public_search_match(text,text,tsquery) from public;
grant execute on function gen_private.public_search_match(text,text,tsquery) to anon,authenticated;
-- Anonymous search is intentionally supported. This private, read-only helper enforces
-- the complete public visibility predicate explicitly, so PostgreSQL can use GIN.
-- The public RPC stays an invoker wrapper; clients have no table access.
create or replace function gen_private.search_public_catalog(query_text text,search_mode text default 'all',offset_value integer default 0,page_size integer default 12)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare terms text[];needle tsquery;answer jsonb;begin
 if length(query_text)>300 or offset_value<0 or offset_value>100000 or page_size<1 or page_size>48 then raise exception 'Invalid search';end if;
 if search_mode not in ('all','channels','playlist','show','course','podcast','broadcast','video','short','audio','image','text','title','description','tags','mentions','chapters') then raise exception 'Invalid search filter';end if;
 terms:=tsvector_to_array(to_tsvector('simple'::regconfig,query_text));
 if cardinality(terms)=0 then return '{"items":[],"total":0,"nextOffset":0}'::jsonb;end if;
 select to_tsquery('simple'::regconfig,string_agg(quote_literal(term)||':*',' & ')) into needle from unnest(terms[1:16]) term;
 with filtered as materialized (
  select c.type,c.id,ts_rank_cd(c.vector,needle) as score from gen_private.search_catalog c where c.channel_public and c.item_public and not c.draft and c.publish_at<=floor(extract(epoch from now())*1000) and (c.expires=0 or c.expires>floor(extract(epoch from now())*1000)) and c.vector@@needle and (
   search_mode='all' or (search_mode='channels' and c.type='channel')
   or (search_mode in ('playlist','show','course','podcast','broadcast') and c.type='collection' and c.kind=search_mode)
   or (c.type='content' and ((search_mode in ('video','short') and c.kind=search_mode)
    or (search_mode in ('audio','image') and c.media_type=search_mode)
    or (search_mode='text' and c.kind='community' and c.media_type='')
    or (search_mode in ('title','description','tags','mentions','chapters') and (search_mode<>'chapters' or c.chapter_search) and gen_private.public_search_match(c.path,search_mode,needle))
   ))
  )
 ), page as (select * from filtered order by score desc,id asc limit page_size offset offset_value)
 select jsonb_build_object('items',coalesce((select jsonb_agg(to_jsonb(p) order by score desc,id asc) from page p),'[]'::jsonb),'total',(select count(*) from filtered),'nextOffset',offset_value+(select count(*) from page)) into answer;
 return answer;
end $$;

revoke all on function gen_private.search_public_catalog(text,text,integer,integer) from public,anon,authenticated;
grant execute on function gen_private.search_public_catalog(text,text,integer,integer) to anon,authenticated;
revoke all on gen_private.search_catalog from anon,authenticated;
create or replace function public.gen_search(query_text text,search_mode text default 'all',offset_value integer default 0,page_size integer default 12)
returns jsonb language sql stable security invoker set search_path='' as $$select gen_private.search_public_catalog(query_text,search_mode,offset_value,page_size)$$;
revoke all on function public.gen_search(text,text,integer,integer) from public,anon,authenticated;
grant execute on function public.gen_search(text,text,integer,integer) to anon,authenticated;
drop index if exists public.gen_docs_text_search;
