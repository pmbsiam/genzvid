create or replace function public.genzvid_deletion_revoke_telegram_assets(p_user_id uuid)
returns integer language plpgsql security definer set search_path=''
as $function$
declare n integer; inserted_count integer; updated_count integer;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 with owned_channels as (
  select document_id from public.gen_documents where collection_path='channels' and data->>'owner_uid'=p_user_id::text
 ), owned_content as (
  select document_id from public.gen_documents where collection_path='content' and data->>'owner_uid'=p_user_id::text
 ), relevant_docs as (
  select d.data::text payload from public.gen_documents d
  where d.data->>'owner_uid'=p_user_id::text
   or exists(select 1 from owned_channels c where d.path='channels/'||c.document_id or left(d.path,length('channels/'||c.document_id||'/'))='channels/'||c.document_id||'/')
   or exists(select 1 from owned_content c where d.path='content/'||c.document_id or left(d.path,length('content/'||c.document_id||'/'))='content/'||c.document_id||'/')
 ), legacy_files as (
  select distinct (convert_from(decode(replace(replace(replace(m.parts[1],'%2B','+'),'%2F','/'),'%3D','='),'base64'),'UTF8')::jsonb->>'file_id') file_id
  from relevant_docs d
  cross join lateral regexp_matches(d.payload,'asset[?]ticket=([A-Za-z0-9%+/=]+)[.]','g') as m(parts)
 )
 insert into gen_private.genzvid_telegram_asset_ledger(owner_uid,channel_id,message_id,file_id,source,revoked_at)
 select p_user_id,'legacy-'||p_user_id::text,null,l.file_id,'legacy_ticket',now()
 from legacy_files l
 where l.file_id is not null and length(l.file_id) between 1 and 2000
  and not exists(select 1 from gen_private.genzvid_telegram_asset_ledger old where old.file_id=l.file_id and old.owner_uid=p_user_id);
 get diagnostics inserted_count=row_count;
 update gen_private.genzvid_telegram_asset_ledger set revoked_at=coalesce(revoked_at,now())
 where owner_uid=p_user_id and revoked_at is null;
 get diagnostics updated_count=row_count;
 update gen_private.telegram_uploads set state='aborted' where owner_uid=p_user_id and state<>'aborted';
 n:=inserted_count+updated_count; return n;
end
$function$;
create or replace function public.genzvid_delete_user_documents(p_user_id uuid)
returns integer language plpgsql security definer set search_path=''
as $function$
declare n integer; channel_ids text[]; content_ids text[];
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 select coalesce(array_agg(document_id),'{}') into channel_ids from public.gen_documents where collection_path='channels' and data->>'owner_uid'=p_user_id::text;
 select coalesce(array_agg(document_id),'{}') into content_ids from public.gen_documents where collection_path='content' and data->>'owner_uid'=p_user_id::text;
 delete from public.gen_documents d
 where d.data->>'owner_uid'=p_user_id::text or d.data->>'user_id'=p_user_id::text
  or d.data->>'author_uid'=p_user_id::text or d.data->>'sender_uid'=p_user_id::text or d.data->>'created_by'=p_user_id::text
  or left(d.path,length('users/'||p_user_id::text||'/'))='users/'||p_user_id::text||'/'
  or exists(select 1 from unnest(channel_ids) c where d.path='channels/'||c or left(d.path,length('channels/'||c||'/'))='channels/'||c||'/')
  or exists(select 1 from unnest(content_ids) c where d.path='content/'||c or left(d.path,length('content/'||c||'/'))='content/'||c||'/');
 get diagnostics n=row_count; return n;
end
$function$;
revoke all on function public.genzvid_deletion_revoke_telegram_assets(uuid) from public,anon,authenticated;
grant execute on function public.genzvid_deletion_revoke_telegram_assets(uuid) to service_role;
revoke all on function public.genzvid_delete_user_documents(uuid) from public,anon,authenticated;
grant execute on function public.genzvid_delete_user_documents(uuid) to service_role;
