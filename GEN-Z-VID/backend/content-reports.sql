-- Focused UGC reporting feature. Does not replace existing authorization functions.
begin;
create table public.content_reports (
 id uuid primary key default gen_random_uuid(),
 reporter_uid uuid not null default auth.uid() references auth.users(id) on delete cascade,
 content_id text not null check(content_id ~ '^[A-Za-z0-9_@.-]{1,210}$'),
 reason text not null check(reason in ('Child safety','Sexual content','Violence or dangerous acts','Hate or harassment','Privacy','Spam or scam','Copyright','Other')),
 details text not null default '' check(length(details)<=2000),
 created_at timestamptz not null default now(),
 status text not null default 'pending' check(status in ('pending','reviewing','resolved','dismissed')),
 moderator_note text not null default '' check(length(moderator_note)<=2000),
 unique(reporter_uid,content_id)
);
create index content_reports_queue on public.content_reports(status,created_at desc);
-- The existing admin helper is intentionally not executable by clients.
-- This narrow private predicate exposes only the boolean needed by report RLS.
create function gen_private.report_admin() returns boolean language sql stable security definer set search_path='' as $$select auth.uid() is not null and gen_private.admin()$$;
revoke all on function gen_private.report_admin() from public,anon;
grant usage on schema gen_private to authenticated;
grant execute on function gen_private.report_admin() to authenticated;
alter table public.content_reports enable row level security;
revoke all on public.content_reports from public,anon,authenticated;
grant select on public.content_reports to authenticated;
grant insert(content_id,reason,details) on public.content_reports to authenticated;
grant update(status,moderator_note) on public.content_reports to authenticated;
create policy reports_read on public.content_reports for select to authenticated using (reporter_uid=(select auth.uid()) or (select gen_private.report_admin()));
create policy reports_submit on public.content_reports for insert to authenticated with check (
 reporter_uid=(select auth.uid()) and status='pending' and moderator_note='' and
 exists(select 1 from public.gen_documents d where d.path='content/'||content_id)
);
create policy reports_moderate on public.content_reports for update to authenticated using ((select gen_private.report_admin())) with check ((select gen_private.report_admin()));
commit;
