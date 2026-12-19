-- Four profile counters only. Do not scan or authorize every content row.
begin;
create function gen_private.channel_connection_counts(cid text) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare c jsonb; subscribers bigint; following bigint; members bigint; friends bigint;
begin
 select data into c from public.gen_documents where path='channels/'||cid;
 if c is null or not coalesce(gen_private.can_read('channels/'||cid,c),false) then
  raise exception 'Channel unavailable' using errcode='42501';
 end if;
 select count(*) into subscribers from public.gen_documents where collection_path='links' and data->>'target'=cid;
 select count(*) into following from public.gen_documents where collection_path='links' and data->>'follower'=cid;
 select count(*) into members from public.gen_documents a where a.collection_path='links' and a.data->>'target'=cid
 and exists(select 1 from public.gen_documents b where b.path='links/'||cid||'__'||(a.data->>'follower'));
 select count(*) into friends from public.social_connections where status='accepted' and c->>'owner_uid' in(sender_uid::text,recipient_uid::text);
 return jsonb_build_object('subscribers',subscribers,'following',following,'members',members,'friends',friends);
end $$;
create function public.gen_channel_connection_counts(cid text) returns jsonb
language sql stable security invoker set search_path='' as $$select gen_private.channel_connection_counts(cid)$$;
revoke all on function gen_private.channel_connection_counts(text),public.gen_channel_connection_counts(text) from public;
grant execute on function gen_private.channel_connection_counts(text),public.gen_channel_connection_counts(text) to anon,authenticated;
commit;
