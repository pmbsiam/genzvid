create or replace function public.genzvid_verify_deletion_worker_token(p_token text)
returns boolean language sql stable security definer set search_path=''
as $function$
 select exists(select 1 from vault.decrypted_secrets
   where name='genzvid-deletion-worker-token' and decrypted_secret=p_token)
$function$;
revoke all on function public.genzvid_verify_deletion_worker_token(text) from public,anon,authenticated;
grant execute on function public.genzvid_verify_deletion_worker_token(text) to service_role;
