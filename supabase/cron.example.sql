-- Zamanlanmış görevler (pg_cron + pg_net). Proje URL'si ve CRON_SECRET ile doldurup
-- SQL Editor'de BİR KEZ çalıştırın. Sırrı migration'a koymayın.
select cron.schedule('emuyuva-push', '* * * * *', $$
  select net.http_post(url := 'https://PROJE_REF.supabase.co/functions/v1/push-dispatch',
    headers := jsonb_build_object('x-cron-secret', 'CRON_SECRET_DEGERI'));
$$);
select cron.schedule('emuyuva-maintenance', '17 3 * * *', $$
  select net.http_post(url := 'https://PROJE_REF.supabase.co/functions/v1/maintenance',
    headers := jsonb_build_object('x-cron-secret', 'CRON_SECRET_DEGERI'));
$$);
