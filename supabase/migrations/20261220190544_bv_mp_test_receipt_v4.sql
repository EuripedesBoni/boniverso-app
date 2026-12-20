-- Recover only missing first receipts for recent test authorizations.
select cron.schedule('bv-mp-test-receipt-v4','*/5 * * * *',$job$
 select net.http_post(
   url:='https://opzchnufngyegggkpdcn.supabase.co/functions/v1/boniverso-mp-test-receipt',
   headers:=jsonb_build_object('Content-Type','application/json','x-bv-cron',v.decrypted_secret),
   body:=jsonb_build_object('subscription',i.provider_subscription_id,'checkout',i.id,'record',true),
   timeout_milliseconds:=50000)
 from private.bv_mp_checkout_intents i cross join vault.decrypted_secrets v
 where v.name='bv_external_cron_v1' and i.environment='test' and i.state='authorized'
   and i.provider_subscription_id is not null and i.created_at>now()-interval '24 hours'
   and not exists(select 1 from private.bv_mp_cycles_v3 c where c.environment='test' and c.checkout=i.id)
 order by i.created_at desc limit 5;
$job$);