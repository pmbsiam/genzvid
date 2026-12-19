begin;
create table public.content_subtitles (
 content_id text not null check(content_id ~ '^[A-Za-z0-9_@.-]{1,210}$'),
 language text not null check(language ~ '^[a-zA-Z]{2,3}(-[a-zA-Z0-9]{2,8})?$'),
 label text not null check(length(trim(label)) between 1 and 80),
 vtt text not null check(octet_length(vtt)<=102400 and vtt ~ '^WEBVTT'),
 uploaded_by uuid not null default auth.uid() references auth.users(id) on delete cascade,
 primary key(content_id,language)
);
create index content_subtitles_uploader on public.content_subtitles(uploaded_by);
alter table public.content_subtitles enable row level security;
revoke all on public.content_subtitles from public,anon,authenticated;
grant select on public.content_subtitles to anon,authenticated;
grant insert(content_id,language,label,vtt),update(label,vtt),delete on public.content_subtitles to authenticated;
create function gen_private.subtitle_editor(cid text) returns boolean language sql stable security definer set search_path='' as $$
 select auth.uid() is not null and exists(select 1 from public.gen_documents v join public.gen_documents c on c.path='channels/'||(v.data->>'channel_id') where v.path='content/'||cid and (c.data->>'owner_uid'=auth.uid()::text or coalesce(c.data->'editors','[]'::jsonb)?auth.uid()::text))
$$;
revoke all on function gen_private.subtitle_editor(text) from public,anon,authenticated;
grant execute on function gen_private.subtitle_editor(text) to authenticated;
create policy subtitles_read on public.content_subtitles for select to anon,authenticated using(exists(select 1 from public.gen_documents v where v.path='content/'||content_id));
create policy subtitles_create on public.content_subtitles for insert to authenticated with check(uploaded_by=(select auth.uid()) and gen_private.subtitle_editor(content_id));
create policy subtitles_edit on public.content_subtitles for update to authenticated using(gen_private.subtitle_editor(content_id)) with check(gen_private.subtitle_editor(content_id));
create policy subtitles_remove on public.content_subtitles for delete to authenticated using(gen_private.subtitle_editor(content_id));
create function gen_private.subtitle_limit() returns trigger language plpgsql security invoker set search_path='' as $$
begin
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(new.content_id,0));
 if (select count(*) from public.content_subtitles where content_id=new.content_id)>=20 then raise exception 'Maximum 20 subtitle tracks per content' using errcode='42501';end if;return new;
end $$;
revoke all on function gen_private.subtitle_limit() from public,anon,authenticated;
create trigger subtitle_limit before insert on public.content_subtitles for each row execute function gen_private.subtitle_limit();
commit;
