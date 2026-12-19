-- Additive optional emoji on the existing private status receipt. No extra identity exposure.
begin;
alter table public.status_read_receipts add column emoji text not null default '' check(emoji in ('','❤️','🔥','😂','👍','😍','😮','👏','🎉'));
grant update(emoji) on public.status_read_receipts to authenticated;
create policy receipt_emoji_update on public.status_read_receipts for update to authenticated
 using(viewer_uid=(select auth.uid()) and expires_at>now())
 with check(viewer_uid=(select auth.uid()) and expires_at>now() and gen_private.status_receipt_context(status_id) is not null);
commit;
