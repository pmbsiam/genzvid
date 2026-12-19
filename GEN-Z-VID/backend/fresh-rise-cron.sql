create extension if not exists pg_cron;
select cron.schedule('fresh-rise-resurrect','*/15 * * * *','select gen_private.refresh_feed_resurrect();');
