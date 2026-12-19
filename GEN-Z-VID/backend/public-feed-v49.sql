begin;
create index if not exists search_catalog_public_feed_id on gen_private.search_catalog(id) where type='content' and channel_public and item_public and not draft;
-- A narrow, read-only, keyset endpoint for public feed cards. Generic document RPCs stay unchanged.
create function gen_private.public_feed_page(after_id text default '',page_size integer default 12,kind_hint text default 'all') returns jsonb language plpgsql stable security definer set search_path='' as $$declare answer jsonb;stamp numeric:=gen_private.ms();begin
 if after_id is null or after_id !~ '^[A-Za-z0-9_@.-]{0,210}$' or page_size is null or page_size<1 or page_size>36 or kind_hint is null or kind_hint not in ('all','video','short','community','status') then raise exception 'Invalid feed page' using errcode='22023';end if;
 with candidates as materialized(
 select c.id,d.data from gen_private.search_catalog c join public.gen_documents d on d.path=c.path
 where c.type='content' and c.channel_public and c.item_public and not c.draft and c.id>after_id and (kind_hint='all' or c.kind=kind_hint)
 and c.publish_at<=stamp and (c.expires=0 or c.expires>stamp)
 and d.data->>'visibility'='public' and not coalesce((d.data->>'draft')::boolean,false) and gen_private.num(d.data,'publish_at',1e30)<=stamp and (gen_private.num(d.data,'expires')=0 or gen_private.num(d.data,'expires')>stamp)
 and gen_private.doc('channels/'||(d.data->>'channel_id')) is not null and coalesce(gen_private.doc('channels/'||(d.data->>'channel_id'))->>'visibility','public')='public' and gen_private.doc('channel_takedowns/'||(d.data->>'channel_id')) is null
 and gen_private.read_content(d.data)
 order by c.id limit page_size+1
 ), page as materialized(select * from candidates order by id limit page_size)
 select jsonb_build_object('items',coalesce((select jsonb_agg(jsonb_build_object('id',id,'data',data) order by id) from page),'[]'::jsonb),'hasMore',(select count(*)>page_size from candidates),'cursor',(select id from page order by id desc limit 1)) into answer;
 return answer;
end $$;
revoke all on function gen_private.public_feed_page(text,integer,text) from public;grant execute on function gen_private.public_feed_page(text,integer,text) to anon,authenticated;
create function public.gen_public_feed_page(after_id text default '',page_size integer default 12,kind_hint text default 'all') returns jsonb language sql stable security invoker set search_path='' as $$select gen_private.public_feed_page(after_id,page_size,kind_hint)$$;
revoke all on function public.gen_public_feed_page(text,integer,text) from public;grant execute on function public.gen_public_feed_page(text,integer,text) to anon,authenticated;
commit;
