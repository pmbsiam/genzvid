begin;
create index if not exists workspace_content_channel on public.gen_documents ((data->>'channel_id')) where collection_path='content';
create or replace function gen_private.channel_social_counts(cid text) returns jsonb language plpgsql stable security definer set search_path='' as $$declare c jsonb;n bigint;m bigint;f bigint;p bigint;begin
 select data into c from public.gen_documents where path='channels/'||cid;
 if c is null or not gen_private.can_read('channels/'||cid,c) then raise exception 'Channel unavailable' using errcode='42501';end if;
 select count(*) into n from public.gen_documents where collection_path='links' and data->>'target'=cid;
 select count(*) into m from public.gen_documents a where a.collection_path='links' and a.data->>'target'=cid and exists(select 1 from public.gen_documents b where b.path='links/'||cid||'__'||(a.data->>'follower'));
 select count(*) into f from public.social_connections where status='accepted' and c->>'owner_uid' in (sender_uid::text,recipient_uid::text);
 select count(*) into p from public.gen_documents d where d.collection_path='content' and d.data->>'channel_id'=cid and gen_private.can_read(d.path,d.data);
 return jsonb_build_object('posts',p,'subscribers',n,'members',m,'friends',f);
end $$;
create or replace function public.gen_channel_social_counts(cid text) returns jsonb language sql security invoker set search_path='' as $$select gen_private.channel_social_counts(cid)$$;
revoke all on function gen_private.channel_social_counts(text),public.gen_channel_social_counts(text) from public;grant execute on function gen_private.channel_social_counts(text),public.gen_channel_social_counts(text) to anon,authenticated;
commit;
