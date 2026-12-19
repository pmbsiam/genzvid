create or replace function gen_private.import_youtube_playlists(payload jsonb) returns jsonb language plpgsql security invoker set search_path='' as $$
declare target record;v jsonb;key text;ids jsonb;page_data jsonb;doc_data jsonb;no integer;pages integer;added integer:=0;skipped integer:=0;begin
 perform pg_advisory_xact_lock(704836209);
 if jsonb_typeof(payload)<>'array' or jsonb_array_length(payload)>1200 or pg_database_size(current_database())>420*1024*1024 then raise exception 'Invalid import or storage safety limit';end if;
 select document_id,data into strict target from public.gen_documents where collection_path='channels' and data->>'handle'='tseries';
 for v in select value from jsonb_array_elements(payload) loop
  if v->>'youtube_playlist_id' !~ '^[A-Za-z0-9_-]{10,150}$' or jsonb_typeof(v->'sequence')<>'array' or jsonb_array_length(v->'sequence')<>(v->>'item_count')::integer then raise exception 'Incomplete playlist metadata';end if;
  key:='ytpl_'||substr(encode(extensions.digest(target.document_id||':'||(v->>'youtube_playlist_id'),'sha256'),'hex'),1,24);
  if exists(select 1 from public.gen_documents where path='collections/'||key) then
   if not exists(select 1 from public.gen_documents where path='collections/'||key and data->>'youtube_playlist_id'=v->>'youtube_playlist_id' and data->>'channel_id'=target.document_id) then raise exception 'Playlist ID collision';end if;
   skipped:=skipped+1;continue;
  end if;
  select coalesce(jsonb_agg(coalesce(d.document_id,'') order by s.position),'[]'::jsonb) into ids
   from jsonb_array_elements_text(v->'sequence') with ordinality s(vid,position)
   left join lateral(select document_id from public.gen_documents d where d.collection_path='content' and d.data->>'channel_id'=target.document_id and d.data->>'youtube_id'=s.vid limit 1) d on true;
  pages:=ceil(jsonb_array_length(ids)/100.0)::integer;
  if pages>0 then for no in 0..pages-1 loop
   select jsonb_build_object('items',jsonb_agg(item order by position),'page',no) into page_data from jsonb_array_elements(ids) with ordinality s(item,position) where position>no*100 and position<=(no+1)*100;
   insert into public.gen_documents(path,collection_path,document_id,data) values('collections/'||key||'/pages/'||lpad(no::text,6,'0'),'collections/'||key||'/pages',lpad(no::text,6,'0'),page_data);
  end loop;end if;
  doc_data:=(v-'sequence')||jsonb_build_object('owner_uid',target.data->>'owner_uid','channel_id',target.document_id,'kind','playlist','imported_paged',true,'page_count',pages,'unavailable_count',(select count(*) from jsonb_array_elements_text(ids) i where i=''),'items',coalesce((select jsonb_agg(item order by position) from jsonb_array_elements(ids) with ordinality s(item,position) where position<=100 and item<>'""'::jsonb),'[]'::jsonb));
  insert into public.gen_documents(path,collection_path,document_id,data) values('collections/'||key,'collections',key,doc_data);added:=added+1;
 end loop;
 return jsonb_build_object('playlists_added',added,'skipped',skipped,'database_bytes',pg_database_size(current_database()));
end $$;
revoke all on function gen_private.import_youtube_playlists(jsonb) from public,anon,authenticated;
