-- Run only after the latest worker code has been deployed and acceptance tests pass.
-- The worker URL, publishable API key and random bearer token are stored in Supabase Vault.
do $schedule$
begin
  if exists(select 1 from cron.job where jobname='genzvid-account-deletion-worker') then
    raise notice 'Deletion worker schedule already exists; no change made.';
  else
    perform cron.schedule(
      'genzvid-account-deletion-worker',
      '*/10 * * * *',
      $command$
        select net.http_post(
          url := (select decrypted_secret from vault.decrypted_secrets where name='genzvid-deletion-worker-url'),
          headers := jsonb_build_object(
            'Content-Type','application/json',
            'apikey',(select decrypted_secret from vault.decrypted_secrets where name='genzvid-deletion-worker-apikey'),
            'Authorization','Bearer '||(select decrypted_secret from vault.decrypted_secrets where name='genzvid-deletion-worker-token')
          ),
          body := jsonb_build_object('trigger','cron')
        );
      $command$
    );
  end if;
end
$schedule$;
