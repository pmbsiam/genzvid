begin;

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
        and gen_private.can_write(c.path, c.data, c.data, '[]'::jsonb)
        and coalesce(c.data->>'description','') ~*
          ('(^|[^A-Za-z0-9._%+-])@' || mentioned_handle || '([^A-Za-z0-9_-]|$)')
    )
  );

commit;
