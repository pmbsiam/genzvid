begin;
create index if not exists feed_metrics_served_page on gen_private.feed_metrics(last_served asc nulls first,id);
create index if not exists feed_metrics_created_page on gen_private.feed_metrics(created desc,id);
commit;
