begin;
create table public.social_connections (
 id uuid primary key default gen_random_uuid(),
 sender_uid uuid not null default auth.uid() references auth.users(id) on delete cascade,
 recipient_uid uuid not null references auth.users(id) on delete cascade,
 sender_channel text not null check(sender_channel ~ '^[A-Za-z0-9_@.-]{1,210}$'),
 recipient_channel text not null check(recipient_channel ~ '^[A-Za-z0-9_@.-]{1,210}$'),
 status text not null default 'pending' check(status in ('pending','accepted','rejected','cancelled','unfriended')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(sender_uid<>recipient_uid)
);
create unique index social_connections_pair on public.social_connections(least(sender_uid,recipient_uid),greatest(sender_uid,recipient_uid)) where status in ('pending','accepted');
create index social_connections_incoming on public.social_connections(recipient_uid,created_at desc);
create index social_connections_outgoing on public.social_connections(sender_uid,created_at desc);
create function gen_private.validate_social_connection() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if tg_op='UPDATE' then
  if old.status='pending' and ((auth.uid()=old.recipient_uid and new.status in ('accepted','rejected')) or (auth.uid()=old.sender_uid and new.status='cancelled')) then null;
  elsif old.status='accepted' and auth.uid() in (old.sender_uid,old.recipient_uid) and new.status='unfriended' then null;
  else raise exception 'Invalid connection transition' using errcode='42501';end if;
  new.updated_at:=now();
 elsif (select count(*) from public.social_connections where sender_uid=auth.uid() and created_at>now()-interval '1 day')>=50 then
  raise exception 'Daily friend request limit reached' using errcode='42501';
 end if;
 return new;
end $$;
revoke all on function gen_private.validate_social_connection() from public,anon,authenticated;
create trigger validate_social_connection before insert or update on public.social_connections for each row execute function gen_private.validate_social_connection();
alter table public.social_connections enable row level security;
revoke all on public.social_connections from public,anon,authenticated;
grant select on public.social_connections to authenticated;
grant insert(recipient_uid,sender_channel,recipient_channel) on public.social_connections to authenticated;
grant update(status) on public.social_connections to authenticated;
create policy connection_read on public.social_connections for select to authenticated using ((select auth.uid()) in (sender_uid,recipient_uid));
create policy connection_insert on public.social_connections for insert to authenticated with check (
 sender_uid=(select auth.uid()) and recipient_uid<>sender_uid and status='pending' and
 exists(select 1 from public.gen_documents c where c.path='channels/'||sender_channel and c.data->>'owner_uid'=sender_uid::text) and
 exists(select 1 from public.gen_documents c where c.path='channels/'||recipient_channel and c.data->>'owner_uid'=recipient_uid::text)
);
create policy connection_update on public.social_connections for update to authenticated using ((select auth.uid()) in (sender_uid,recipient_uid)) with check ((select auth.uid()) in (sender_uid,recipient_uid));
commit;
