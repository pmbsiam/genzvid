begin;

drop policy if exists genzvid_mentions_recipient_read on public.genzvid_mentions;
create policy genzvid_mentions_recipient_read
  on public.genzvid_mentions for select to authenticated
  using (
    gen_private.owns(mentioned_channel_id)
    and exists (
      select 1
      from public.gen_documents c
      where c.path = 'content/' || content_id
        and gen_private.can_read('content/' || content_id, c.data)
    )
  );

commit;
