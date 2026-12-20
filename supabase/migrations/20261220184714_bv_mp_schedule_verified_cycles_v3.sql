select cron.schedule('bv-mp-verified-cycles-v3','*/2 * * * *',$job$
update public.subscriptions s set status='past_due' from private.bv_mp_checkout_intents i
where i.id=s.id and i.user_id=s.user_id and i.plan_id=s.plan_id and i.environment='production' and i.state='paid'
and s.status='active' and s.valid_until<=now();
select net.http_post(url:='https://opzchnufngyegggkpdcn.supabase.co/functions/v1/boniverso-mp-reconcile-audit',headers:=jsonb_build_object('Content-Type','application/json','x-bv-cron',decrypted_secret),body:='{}'::jsonb,timeout_milliseconds:=120000) as request_id from vault.decrypted_secrets where name='bv_external_cron_v1' and exists(select 1 from private.bv_mp_webhook_inbox where topic in ('payment','subscription_authorized_payment','subscription_preapproval') and processing_status in ('pending','retry') and attempts<10 and next_try_at<=now());
$job$);