begin;
-- Small, private account preferences. Published content and conversations stay in their existing stores.
create table public.workspace_preferences (
 user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
 kind text not null check(kind in ('feed','muted_keyword','muted_channel','favorite_channel','followed_tag','starred_message','hidden_message','hidden_content','chat_preferences')),
 target text not null check(length(target) between 1 and 500 and target !~ '[[:cntrl:]]'),
 payload jsonb not null default '{}'::jsonb check(jsonb_typeof(payload)='object' and octet_length(payload::text)<=2048),
 updated_at timestamptz not null default now(),
 primary key(user_id,kind,target)
);
alter table public.workspace_preferences enable row level security;
revoke all on public.workspace_preferences from public,anon,authenticated;
grant select,delete on public.workspace_preferences to authenticated;
grant insert(user_id,kind,target,payload),update(user_id,kind,target,payload) on public.workspace_preferences to authenticated;
create policy workspace_read on public.workspace_preferences for select to authenticated using(user_id=(select auth.uid()));
create policy workspace_insert on public.workspace_preferences for insert to authenticated with check(user_id=(select auth.uid()));
create policy workspace_update on public.workspace_preferences for update to authenticated using(user_id=(select auth.uid())) with check(user_id=(select auth.uid()));
create policy workspace_delete on public.workspace_preferences for delete to authenticated using(user_id=(select auth.uid()));
create function gen_private.workspace_preference_guard() returns trigger language plpgsql security invoker set search_path='' as $$begin
 perform pg_advisory_xact_lock(hashtextextended('workspace:'||new.user_id::text,0));
 if tg_op='UPDATE' and (new.user_id,new.kind,new.target) is distinct from (old.user_id,old.kind,old.target) then raise exception 'Preference identity is immutable' using errcode='42501';end if;
 if tg_op='INSERT' and not exists(select 1 from public.workspace_preferences where user_id=new.user_id and kind=new.kind and target=new.target) and (select count(*) from public.workspace_preferences where user_id=new.user_id)>=1500 then raise exception 'Preference limit reached' using errcode='54000';end if;
 new.updated_at=now();return new;
end $$;
revoke all on function gen_private.workspace_preference_guard() from public,anon,authenticated;
create trigger workspace_preference_guard before insert or update on public.workspace_preferences for each row execute function gen_private.workspace_preference_guard();
commit;
