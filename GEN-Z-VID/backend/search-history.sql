begin;
create table public.search_history (
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 term text not null check(length(trim(term)) between 1 and 200),
 updated_at timestamptz not null default now(),primary key(user_id,term)
);
create index search_history_recent on public.search_history(user_id,updated_at desc);
alter table public.search_history enable row level security;
revoke all on public.search_history from public,anon,authenticated;
grant select,delete on public.search_history to authenticated;
grant insert(term,updated_at),update(term,updated_at) on public.search_history to authenticated;
create policy history_read on public.search_history for select to authenticated using(user_id=(select auth.uid()));
create policy history_insert on public.search_history for insert to authenticated with check(user_id=(select auth.uid()) and updated_at between now()-interval '5 minutes' and now()+interval '1 minute');
create policy history_update on public.search_history for update to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()) and updated_at between now()-interval '5 minutes' and now()+interval '1 minute');
create policy history_delete on public.search_history for delete to authenticated using(user_id=(select auth.uid()));
commit;
