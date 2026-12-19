-- Additive Events and private Support Center APIs. Existing document-store rules are untouched.
begin;
create table public.community_events (
 id uuid primary key default gen_random_uuid(),owner_uid uuid not null default auth.uid() references auth.users(id) on delete cascade,
 channel_id text not null check(channel_id ~ '^[A-Za-z0-9_@.-]{1,210}$'),
 title text not null check(length(trim(title)) between 1 and 140),description text not null default '' check(length(description)<=5000),
 starts_at timestamptz not null,ends_at timestamptz not null,location text not null default '' check(length(location)<=300),
 visibility text not null default 'public' check(visibility in ('public','private')),cancelled boolean not null default false,
 created_at timestamptz not null default now(),check(ends_at>starts_at and ends_at<=starts_at+interval '31 days')
);
create index community_events_start on public.community_events(starts_at,id);
create index community_events_owner on public.community_events(owner_uid,starts_at);
create table public.event_guests (
 event_id uuid not null references public.community_events(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 response text not null default 'invited' check(response in ('invited','going','interested','not_going')),
 created_at timestamptz not null default now(),primary key(event_id,user_id)
);
create index event_guests_user on public.event_guests(user_id,event_id);
create table public.event_discussions (
 id uuid primary key default gen_random_uuid(),event_id uuid not null references public.community_events(id) on delete cascade,
 author_uid uuid not null default auth.uid() references auth.users(id) on delete cascade,
 body text not null check(length(trim(body)) between 1 and 3000),created_at timestamptz not null default now()
);
create index event_discussions_event on public.event_discussions(event_id,created_at,id);
-- These private predicates bypass only recursive RLS lookups and return no private event fields.
create function gen_private.event_owner(eid uuid) returns boolean language sql stable security definer set search_path='' as $$select auth.uid() is not null and exists(select 1 from public.community_events e where e.id=eid and e.owner_uid=auth.uid())$$;
create function gen_private.event_access(eid uuid) returns boolean language sql stable security definer set search_path='' as $$select exists(select 1 from public.community_events e where e.id=eid and (e.visibility='public' or e.owner_uid=auth.uid() or exists(select 1 from public.event_guests g where g.event_id=eid and g.user_id=auth.uid())))$$;
revoke all on function gen_private.event_owner(uuid),gen_private.event_access(uuid) from public,anon,authenticated;
grant usage on schema gen_private to anon,authenticated;
grant execute on function gen_private.event_access(uuid) to anon,authenticated;
grant execute on function gen_private.event_owner(uuid) to authenticated;
alter table public.community_events enable row level security;alter table public.event_guests enable row level security;alter table public.event_discussions enable row level security;
revoke all on public.community_events,public.event_guests,public.event_discussions from public,anon,authenticated;
grant select on public.community_events,public.event_discussions to anon,authenticated;
grant insert(channel_id,title,description,starts_at,ends_at,location,visibility) on public.community_events to authenticated;
grant update(title,description,starts_at,ends_at,location,visibility,cancelled) on public.community_events to authenticated;
grant select on public.event_guests to authenticated;
grant insert(event_id,user_id,response) on public.event_guests to authenticated;
grant update(response),delete on public.event_guests to authenticated;
grant insert(event_id,body) on public.event_discussions to authenticated;
grant update(body),delete on public.event_discussions to authenticated;
create policy event_read on public.community_events for select to anon,authenticated using(visibility='public' or owner_uid=(select auth.uid()) or gen_private.event_access(id));
create policy event_create on public.community_events for insert to authenticated with check(owner_uid=(select auth.uid()) and exists(select 1 from public.gen_documents c where c.path='channels/'||channel_id and c.data->>'owner_uid'=auth.uid()::text));
create policy event_edit on public.community_events for update to authenticated using(owner_uid=(select auth.uid())) with check(owner_uid=(select auth.uid()));
create policy guests_read on public.event_guests for select to authenticated using(user_id=(select auth.uid()) or gen_private.event_owner(event_id));
create policy guests_add on public.event_guests for insert to authenticated with check((gen_private.event_owner(event_id) and response='invited') or (user_id=(select auth.uid()) and response in ('going','interested','not_going') and (gen_private.event_owner(event_id) or exists(select 1 from public.community_events e where e.id=event_id and e.visibility='public' and not e.cancelled))));
create policy guests_respond on public.event_guests for update to authenticated using(user_id=(select auth.uid()) and gen_private.event_access(event_id)) with check(user_id=(select auth.uid()) and response in ('going','interested','not_going') and gen_private.event_access(event_id));
create policy guests_remove on public.event_guests for delete to authenticated using(gen_private.event_owner(event_id) or user_id=(select auth.uid()));
create policy discussion_read on public.event_discussions for select to anon,authenticated using(gen_private.event_access(event_id));
create policy discussion_create on public.event_discussions for insert to authenticated with check(author_uid=(select auth.uid()) and gen_private.event_access(event_id) and exists(select 1 from public.community_events e where e.id=event_id and not e.cancelled));
create policy discussion_edit on public.event_discussions for update to authenticated using(author_uid=(select auth.uid()) and gen_private.event_access(event_id)) with check(author_uid=(select auth.uid()) and gen_private.event_access(event_id));
create policy discussion_remove on public.event_discussions for delete to authenticated using((author_uid=(select auth.uid()) or gen_private.event_owner(event_id)) and gen_private.event_access(event_id));

create table public.support_tickets (
 id uuid primary key default gen_random_uuid(),owner_uid uuid not null default auth.uid() references auth.users(id) on delete cascade,
 category text not null check(category in ('bug','feedback','feature_request','appeal','deletion_request','safety')),
 subject text not null check(length(trim(subject)) between 1 and 140),body text not null check(length(trim(body)) between 1 and 5000),
 status text not null default 'open' check(status in ('open','reviewing','resolved','closed')),
 created_at timestamptz not null default now()
);
create index support_tickets_owner on public.support_tickets(owner_uid,created_at desc);
create index support_tickets_queue on public.support_tickets(status,created_at desc);
create table public.support_replies (
 id uuid primary key default gen_random_uuid(),ticket_id uuid not null references public.support_tickets(id) on delete cascade,
 author_uid uuid not null default auth.uid() references auth.users(id) on delete cascade,
 body text not null check(length(trim(body)) between 1 and 5000),created_at timestamptz not null default now()
);
create index support_replies_ticket on public.support_replies(ticket_id,created_at,id);
alter table public.support_tickets enable row level security;alter table public.support_replies enable row level security;
revoke all on public.support_tickets,public.support_replies from public,anon,authenticated;
grant select on public.support_tickets,public.support_replies to authenticated;
grant insert(category,subject,body) on public.support_tickets to authenticated;
grant update(status) on public.support_tickets to authenticated;
grant insert(ticket_id,body) on public.support_replies to authenticated;
create policy ticket_read on public.support_tickets for select to authenticated using(owner_uid=(select auth.uid()) or (select gen_private.report_admin()));
create policy ticket_create on public.support_tickets for insert to authenticated with check(owner_uid=(select auth.uid()) and status='open');
create policy ticket_review on public.support_tickets for update to authenticated using((select gen_private.report_admin())) with check((select gen_private.report_admin()));
create policy replies_read on public.support_replies for select to authenticated using((select gen_private.report_admin()) or exists(select 1 from public.support_tickets t where t.id=ticket_id and t.owner_uid=(select auth.uid())));
create policy replies_create on public.support_replies for insert to authenticated with check(author_uid=(select auth.uid()) and exists(select 1 from public.support_tickets t where t.id=ticket_id and t.status<>'closed' and (t.owner_uid=(select auth.uid()) or (select gen_private.report_admin()))));
-- Per-account quotas share database state rather than an Edge worker's in-memory Map.
create function gen_private.community_quota() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 if auth.uid() is null then raise exception 'Sign in required' using errcode='42501';end if;
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(auth.uid()::text||tg_table_name,0));
 if tg_table_name='community_events' and (select count(*) from public.community_events where owner_uid=auth.uid() and created_at>now()-interval '1 day')>=20 then raise exception 'Event daily limit reached' using errcode='42501';
 elsif tg_table_name='support_tickets' and (select count(*) from public.support_tickets where owner_uid=auth.uid() and created_at>now()-interval '1 day')>=10 then raise exception 'Ticket daily limit reached' using errcode='42501';
 elsif tg_table_name='support_replies' and (select count(*) from public.support_replies where author_uid=auth.uid() and created_at>now()-interval '1 hour')>=60 then raise exception 'Reply hourly limit reached' using errcode='42501';
 elsif tg_table_name='event_discussions' and (select count(*) from public.event_discussions where author_uid=auth.uid() and created_at>now()-interval '1 hour')>=60 then raise exception 'Discussion hourly limit reached' using errcode='42501';end if;
 return new;
end $$;
revoke all on function gen_private.community_quota() from public,anon,authenticated;
create trigger events_quota before insert on public.community_events for each row execute function gen_private.community_quota();
create trigger tickets_quota before insert on public.support_tickets for each row execute function gen_private.community_quota();
create trigger replies_quota before insert on public.support_replies for each row execute function gen_private.community_quota();
create trigger discussion_quota before insert on public.event_discussions for each row execute function gen_private.community_quota();
commit;
