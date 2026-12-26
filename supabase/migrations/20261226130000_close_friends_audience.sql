begin;

create table if not exists public.genzvid_close_friends (
  owner_channel_id text not null,
  friend_channel_id text not null,
  created_at timestamptz not null default now(),
  constraint genzvid_close_friends_pk primary key (owner_channel_id, friend_channel_id),
  constraint genzvid_close_friends_not_self check (owner_channel_id <> friend_channel_id),
  constraint genzvid_close_friends_owner_format check (owner_channel_id ~ '^[A-Za-z0-9_-]{1,100}$'),
  constraint genzvid_close_friends_friend_format check (friend_channel_id ~ '^[A-Za-z0-9_-]{1,100}$')
);

create index if not exists genzvid_close_friends_friend_idx
  on public.genzvid_close_friends (friend_channel_id);

alter table public.genzvid_close_friends enable row level security;
alter table public.genzvid_close_friends force row level security;

revoke all on table public.genzvid_close_friends from public, anon;
grant select, insert, delete on table public.genzvid_close_friends to authenticated;
grant all on table public.genzvid_close_friends to service_role;

drop policy if exists genzvid_close_friends_owner_select on public.genzvid_close_friends;
create policy genzvid_close_friends_owner_select
  on public.genzvid_close_friends for select to authenticated
  using (gen_private.owns(owner_channel_id));

drop policy if exists genzvid_close_friends_owner_insert on public.genzvid_close_friends;
create policy genzvid_close_friends_owner_insert
  on public.genzvid_close_friends for insert to authenticated
  with check (
    gen_private.owns(owner_channel_id)
    and gen_private.mutual(owner_channel_id, friend_channel_id)
    and gen_private.doc('channels/' || friend_channel_id) is not null
  );

drop policy if exists genzvid_close_friends_owner_delete on public.genzvid_close_friends;
create policy genzvid_close_friends_owner_delete
  on public.genzvid_close_friends for delete to authenticated
  using (gen_private.owns(owner_channel_id));

drop policy if exists genzvid_close_friends_mfa_optin_guard on public.genzvid_close_friends;
create policy genzvid_close_friends_mfa_optin_guard
  on public.genzvid_close_friends as restrictive
  for all to authenticated
  using (gen_private.mfa_ok() and gen_private.account_active())
  with check (gen_private.mfa_ok() and gen_private.account_active());

create or replace function gen_private.close_friend(p_owner_channel text, p_viewer_channel text)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select p_owner_channel is not null
    and p_viewer_channel is not null
    and p_owner_channel <> p_viewer_channel
    and gen_private.mutual(p_owner_channel, p_viewer_channel)
    and exists (
      select 1
      from public.genzvid_close_friends f
      where f.owner_channel_id = p_owner_channel
        and f.friend_channel_id = p_viewer_channel
    )
$function$;

revoke all on function gen_private.close_friend(text, text) from public, anon, authenticated;

create or replace function gen_private.content_valid(d jsonb)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select gen_private.edit(d->>'channel_id')
    and gen_private.str(d,'owner_uid',1,128)
    and d->>'kind' in ('video','short','status','community')
    and d->>'visibility' in ('public','unlisted','friends','members','only_you','close_friends')
    and gen_private.str(d,'title',0,300)
    and gen_private.str(d,'description',0,20000)
    and jsonb_typeof(d->'publish_at')='number'
    and gen_private.num(d,'publish_at')>=0
    and jsonb_typeof(d->'expires')='number'
    and gen_private.num(d,'expires')>=0
    and jsonb_typeof(coalesce(d->'draft','false'))='boolean'
    and jsonb_typeof(coalesce(d->'chapter_search','true'))='boolean'
    and jsonb_typeof(coalesce(d->'remix_allowed','true'))='boolean'
    and not d ?| array['source_id','source_channel','source_channel_name','source_owner_uid','remix_created']
    and coalesce(d->>'category','other') in ('other','music','entertainment','education','news','gaming','sports','technology','travel','lifestyle','comedy','film','science','howto','people')
    and gen_private.arr(d,'poll',0,10)
    and (d->>'media_url'='' or d->>'visibility' in ('public','unlisted'))
$function$;

create or replace function gen_private.read_content(d jsonb)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select d is not null
    and gen_private.visible(d->>'channel_id')
    and (
      gen_private.edit(d->>'channel_id')
      or (
        not coalesce((d->>'draft')::boolean,false)
        and gen_private.num(d,'publish_at',1e30)<=gen_private.ms()
        and (gen_private.num(d,'expires')=0 or gen_private.num(d,'expires')>gen_private.ms())
        and (
          d->>'visibility' in ('public','unlisted')
          or (gen_private.follows(d->>'channel_id') and d->>'visibility'='friends')
          or (d->>'visibility'='members' and gen_private.mutual(gen_private.active(),d->>'channel_id'))
          or (d->>'visibility'='close_friends' and gen_private.close_friend(d->>'channel_id',gen_private.active()))
        )
      )
    )
$function$;

commit;
