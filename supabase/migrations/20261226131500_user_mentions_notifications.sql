begin;

create table if not exists public.genzvid_mentions (
  id uuid primary key default gen_random_uuid(),
  mentioned_channel_id text not null,
  actor_channel_id text not null,
  content_id text not null,
  mentioned_handle text not null,
  created_at timestamptz not null default now(),
  constraint genzvid_mentions_unique unique (mentioned_channel_id, actor_channel_id, content_id),
  constraint genzvid_mentions_not_self check (mentioned_channel_id <> actor_channel_id),
  constraint genzvid_mentions_channel_format check (
    mentioned_channel_id ~ '^[A-Za-z0-9_-]{1,100}$'
    and actor_channel_id ~ '^[A-Za-z0-9_-]{1,100}$'
  ),
  constraint genzvid_mentions_content_format check (content_id ~ '^[A-Za-z0-9_-]{1,100}$'),
  constraint genzvid_mentions_handle_format check (mentioned_handle ~ '^[a-z0-9_-]{3,40}$')
);

create index if not exists genzvid_mentions_recipient_created_idx
  on public.genzvid_mentions (mentioned_channel_id, created_at desc);

alter table public.genzvid_mentions enable row level security;
alter table public.genzvid_mentions force row level security;

revoke all on table public.genzvid_mentions from public, anon;
grant select, insert on table public.genzvid_mentions to authenticated;
grant all on table public.genzvid_mentions to service_role;

drop policy if exists genzvid_mentions_recipient_read on public.genzvid_mentions;
create policy genzvid_mentions_recipient_read
  on public.genzvid_mentions for select to authenticated
  using (
    gen_private.owns(mentioned_channel_id)
    and exists (
      select 1
      from public.gen_documents c
      where c.path = 'content/' || content_id
        and gen_private.read_content(c.data)
    )
  );

drop policy if exists genzvid_mentions_actor_insert on public.genzvid_mentions;
create policy genzvid_mentions_actor_insert
  on public.genzvid_mentions for insert to authenticated
  with check (
    gen_private.edit(actor_channel_id)
    and actor_channel_id <> mentioned_channel_id
    and gen_private.doc('handles/' || mentioned_handle)->>'channel_id' = mentioned_channel_id
    and exists (
      select 1
      from public.gen_documents c
      where c.path = 'content/' || content_id
        and c.data->>'channel_id' = actor_channel_id
        and coalesce(c.data->>'description','') ~*
          ('(^|[^A-Za-z0-9._%+-])@' || mentioned_handle || '([^A-Za-z0-9_-]|$)')
    )
  );

drop policy if exists genzvid_mentions_mfa_optin_guard on public.genzvid_mentions;
create policy genzvid_mentions_mfa_optin_guard
  on public.genzvid_mentions as restrictive
  for all to authenticated
  using (gen_private.mfa_ok() and gen_private.account_active())
  with check (gen_private.mfa_ok() and gen_private.account_active());

commit;
