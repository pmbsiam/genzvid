begin;

create or replace function gen_private.can_write_content_for_current_user(p text, old_data jsonb, new_data jsonb)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select gen_private.can_write(p, old_data, new_data, '[]'::jsonb)
$function$;

revoke all on function gen_private.can_write_content_for_current_user(text,jsonb,jsonb) from public, anon;
grant execute on function gen_private.can_write_content_for_current_user(text,jsonb,jsonb) to authenticated;

drop policy if exists genzvid_mentions_actor_insert on public.genzvid_mentions;
create policy genzvid_mentions_actor_insert
  on public.genzvid_mentions for insert to authenticated
  with check (
    actor_channel_id <> mentioned_channel_id
    and exists (
      select 1
      from public.gen_documents h
      where h.path = 'handles/' || mentioned_handle
        and h.data->>'channel_id' = mentioned_channel_id
    )
    and exists (
      select 1
      from public.gen_documents c
      where c.path = 'content/' || content_id
        and c.data->>'channel_id' = actor_channel_id
        and gen_private.can_write_content_for_current_user(c.path, c.data, c.data)
        and coalesce(c.data->>'description','') ~*
          ('(^|[^A-Za-z0-9._%+-])@' || mentioned_handle || '([^A-Za-z0-9_-]|$)')
    )
  );

commit;
