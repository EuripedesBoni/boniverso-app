CREATE OR REPLACE FUNCTION public.bv_fin_due()
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare result jsonb;
begin
 update public.subscriptions s set status='expired' from private.bv_mp_checkout_intents i where i.id=s.id and i.environment='production' and s.status='active' and s.valid_until<=now();
 update private.bv_mp_checkout_intents i set state='expired',updated_at=now() from public.subscriptions s where i.id=s.id and i.environment='production' and i.consent_version='pix-v1' and i.state='paid' and s.status='expired';
 with due as (select payment from private.bv_fin_payments where next_check<=now() and (state='pending' or released_at>now()-interval '40 days') order by next_check limit 4 for update skip locked),
 picked as (update private.bv_fin_payments set next_check=now()+interval '5 minutes' where payment in (select payment from due) returning *)
 select coalesce(jsonb_agg(jsonb_build_object('environment','production','scheduled',true,'topic',case when invoice like 'pix_%' then 'payment' else 'subscription_authorized_payment' end,'resource_id',case when invoice like 'pix_%' then payment else invoice end)),'[]') into result from picked;
 -- Recover a Pix even if the response to the original order was lost. No charge is created here.
 with waiting as (select id from private.bv_mp_checkout_intents where environment='production' and state='pending' and consent_version='pix-v1' and provider_subscription_id is null and created_at<now()-interval '30 seconds' and created_at>now()-interval '24 hours' order by updated_at limit 1 for update skip locked),
 rotated as (update private.bv_mp_checkout_intents set updated_at=now() where id in(select id from waiting) returning id,user_id,agreed_price_cents)
 select result || coalesce(jsonb_agg(jsonb_build_object('environment','production','scheduled',true,'topic','pix_lookup',
 'resource_id',i.id,'owner',i.user_id,'price',i.agreed_price_cents)),'[]'::jsonb) into result from rotated i;
 return result;
end $function$
;
