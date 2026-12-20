-- Reconcile only provider-verified charges. Sandbox never writes student entitlements.
alter table private.bv_mp_webhook_inbox add column attempts integer not null default 0, add column next_try_at timestamptz not null default now();
create index bv_mp_due_v3 on private.bv_mp_webhook_inbox(next_try_at) where processing_status in ('pending','retry');
create table private.bv_mp_cycles_v3(
 environment text not null check(environment in ('test','production')),
 invoice text not null, payment text not null, checkout uuid not null references private.bv_mp_checkout_intents(id),
 payment_state text not null, provider_updated timestamptz not null, approved_at timestamptz, paid_until timestamptz,
 primary key(environment,invoice), unique(environment,payment));
alter table private.bv_mp_cycles_v3 enable row level security;
revoke all on private.bv_mp_cycles_v3 from public,anon,authenticated;
grant select,insert,update on private.bv_mp_cycles_v3 to service_role;
create index bv_mp_cycles_checkout_v3 on private.bv_mp_cycles_v3(checkout);
create or replace function public.bv_mp_pending_observations()
returns table(environment text,request_id text,resource_id text,topic text) language sql volatile set search_path='' as $$
 with due as (select w.ctid from private.bv_mp_webhook_inbox w
 where w.processing_status in ('pending','retry') and w.attempts<10 and w.next_try_at<=now()
 and w.topic in ('subscription_authorized_payment','subscription_preapproval','payment')
 order by w.next_try_at,w.received_at limit 5 for update skip locked)
 update private.bv_mp_webhook_inbox w set attempts=w.attempts+1,next_try_at=now()+interval '5 minutes',processing_status='pending' from due where w.ctid=due.ctid returning w.environment,w.request_id,w.resource_id,w.topic
$$;
create or replace function public.bv_mp_finish_observation(p_environment text,p_request_id text,p_resource_id text,p_success boolean)
returns void language sql set search_path='' as $$
 update private.bv_mp_webhook_inbox set processing_status=case when p_success then 'processed' else 'retry' end,
 next_try_at=now()+make_interval(mins=>least(240,1<<least(attempts,8)))
 where environment=p_environment and request_id=p_request_id and resource_id=p_resource_id and processing_status='pending'
$$;
create function public.bv_mp_invoice_for_payment_v3(p_env text,p_payment text) returns text language sql stable set search_path='' as $$
 select invoice from private.bv_mp_cycles_v3 where environment=p_env and payment=p_payment
$$;
create function public.bv_mp_apply_cycle_v3(p_env text,p_checkout uuid,p_sub text,p_plan text,p_amount integer,p_invoice text,p_payment text,p_state text,p_updated timestamptz,p_approved timestamptz)
returns boolean language plpgsql set search_path='' set timezone='America/Sao_Paulo' as $$
declare i private.bv_mp_checkout_intents%rowtype; until_at timestamptz; target text;
begin
 if p_env is null or p_env not in ('test','production') or p_state is null or p_state not in ('approved','refunded','charged_back','in_mediation','rejected','cancelled','pending','in_process')
 or coalesce(p_invoice,'') !~ '^[a-zA-Z0-9_-]{1,128}$' or coalesce(p_payment,'') !~ '^[0-9]{1,32}$'
 or p_updated is null or not isfinite(p_updated) or p_updated>now()+interval '5 minutes' then return false;end if;
 select a.* into i from private.bv_mp_checkout_intents a join private.bv_mp_plan_mapping m on m.plan_id=a.plan_id and m.environment=a.environment
 join public.plans b on b.id=a.plan_id
 where a.id=p_checkout and a.environment=p_env and a.provider_subscription_id=p_sub and a.state in ('authorized','paid')
 and a.consent_at is not null and a.consent_version='monthly-v1' and a.agreed_price_cents=p_amount and m.price_cents=p_amount and m.provider_plan_id=p_plan
 and (p_env='test' or a.state='paid' or (m.checkout_enabled and b.is_active)) for update of a;
 if not found then return false; end if;
 if p_state='approved' and (p_approved is null or not isfinite(p_approved) or p_approved<i.consent_at-interval '5 minutes' or p_approved>p_updated) then return false;end if;
 insert into private.bv_mp_cycles_v3 as c(environment,invoice,payment,checkout,payment_state,provider_updated,approved_at,paid_until)
 values(p_env,p_invoice,p_payment,i.id,p_state,p_updated,p_approved,case when p_state='approved' then p_approved+interval '1 month' end)
 on conflict(environment,invoice) do update set payment_state=excluded.payment_state,provider_updated=excluded.provider_updated,approved_at=excluded.approved_at,paid_until=excluded.paid_until
 where c.checkout=excluded.checkout and c.payment=excluded.payment and (c.provider_updated<excluded.provider_updated or
 (c.provider_updated=excluded.provider_updated and excluded.payment_state in ('refunded','charged_back') and c.payment_state='approved'))
 and c.payment_state not in ('refunded','charged_back');
 if not found then return exists(select 1 from private.bv_mp_cycles_v3 where environment=p_env and invoice=p_invoice and payment=p_payment and checkout=i.id); end if;
 if p_env='test' then return true;end if;
 select max(paid_until) into until_at from private.bv_mp_cycles_v3 where checkout=i.id and environment='production' and payment_state='approved';
 if until_at>now() then target:='active';
 elsif i.state='paid' then target:='past_due';
 else return true; end if;
 if target='active' then
   insert into public.subscriptions as s(id,user_id,plan_id,status,valid_until) values(i.id,i.user_id,i.plan_id,target,until_at)
   on conflict(id) do update set status=excluded.status,valid_until=excluded.valid_until
   where s.user_id=i.user_id and s.plan_id=i.plan_id and s.status in ('active','past_due','expired') and (s.status,s.valid_until) is distinct from (excluded.status,excluded.valid_until);
   update private.bv_mp_checkout_intents set state='paid',updated_at=now() where id=i.id and state='authorized';
 else
   update public.subscriptions set status=target,valid_until=least(now(),until_at) where id=i.id and user_id=i.user_id and plan_id=i.plan_id and status='active';
 end if;
 return true;
end $$;
revoke all on function public.bv_mp_apply_cycle_v3(text,uuid,text,text,integer,text,text,text,timestamptz,timestamptz),public.bv_mp_invoice_for_payment_v3(text,text),public.bv_mp_pending_observations(),public.bv_mp_finish_observation(text,text,text,boolean) from public,anon,authenticated;
grant execute on function public.bv_mp_apply_cycle_v3(text,uuid,text,text,integer,text,text,text,timestamptz,timestamptz),public.bv_mp_invoice_for_payment_v3(text,text),public.bv_mp_pending_observations(),public.bv_mp_finish_observation(text,text,text,boolean) to service_role;