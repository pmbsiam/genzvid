alter table gen_private.genzvid_telegram_asset_ledger alter column message_id drop not null;
alter table gen_private.genzvid_telegram_asset_ledger drop constraint if exists genzvid_telegram_asset_ledger_source_check;
alter table gen_private.genzvid_telegram_asset_ledger add constraint genzvid_telegram_asset_ledger_source_check
 check (source in ('single_upload','content_archive','chunk_part','chunk_manifest','legacy_ticket'));

create or replace function public.genzvid_deletion_revoke_telegram_assets(p_user_id uuid)
returns integer language plpgsql security definer set search_path=''
as $function$
declare n integer;
begin
 if coalesce(auth.jwt()->>'role','')<>'service_role' then raise exception 'Service role required' using errcode='42501'; end if;
 with owned_channels as (
  select document_id from public.gen_documents where collection_path='channels' and data->>'owner_uid'=p_user_id::text
 ), owned_content as (
  select document_id from public.gen_documents where collection_path='content' and data->>'owner_uid'=p_user_id::text
 ), relevant_docs as (
  select d.data::text payload from public.gen_documents d
  where d.data->>'owner_uid'=p_user_id::text
   or exists(select 1 from owned_channels c where left(d.path,length('channels/'||c.document_id||'/'))='channels/'||c.document_id||'/')
   or exists(select 1 from owned_content c where left(d.path,length('content/'||c.document_id||'/'))='content/'||c.document_id||'/')
 ), legacy_files as (
  select distinct (convert_from(decode(m.parts[1],'base64'),'UTF8')::jsonb->>'file_id') file_id
  from relevant_docs d
  cross join lateral regexp_matches(d.payload,'asset\\?ticket=([A-Za-z0-9+/=]+)\\.','g') as m(parts)
 )
 insert into gen_private.genzvid_telegram_asset_ledger(owner_uid,channel_id,message_id,file_id,source,revoked_at)
 select p_user_id,'legacy-'||p_user_id::text,null,l.file_id,'legacy_ticket',now()
 from legacy_files l
 where l.file_id is not null and length(l.file_id) between 1 and 2000
  and not exists(select 1 from gen_private.genzvid_telegram_asset_ledger old where old.file_id=l.file_id and old.owner_uid=p_user_id);
 update gen_private.genzvid_telegram_asset_ledger set revoked_at=coalesce(revoked_at,now())
 where owner_uid=p_user_id and revoked_at is null;
 get diagnostics n=row_count;
 update gen_private.telegram_uploads set state='aborted' where owner_uid=p_user_id and state<>'aborted';
 return n;
end
$function$;
revoke all on function public.genzvid_deletion_revoke_telegram_assets(uuid) from public,anon,authenticated;
grant execute on function public.genzvid_deletion_revoke_telegram_assets(uuid) to service_role;
