-- Paid access is independent from administrative enrollments.
create table private.bv_fin_payments(
 payment text primary key, checkout uuid not null references private.bv_mp_checkout_intents(id), invoice text unique not null,
 approved_at timestamptz, state text not null, updated timestamptz not null, released_at timestamptz, next_check timestamptz,
 mail_state text default 'waiting', tries int default 0, mail_after timestamptz default now(), receipt uuid unique default gen_random_uuid());
alter table private.bv_fin_payments enable row level security;
revoke all on private.bv_fin_payments from public,anon,authenticated;
grant select,update,insert on private.bv_fin_payments to service_role;

CREATE OR REPLACE FUNCTION public.bv_mp_apply_cycle_v3(p_env text, p_checkout uuid, p_sub text, p_plan text, p_amount integer, p_invoice text, p_payment text, p_state text, p_updated timestamp with time zone, p_approved timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 SET search_path TO ''
 SET "TimeZone" TO 'America/Sao_Paulo'
AS $function$
declare i private.bv_mp_checkout_intents%rowtype; until_at timestamptz; target text;
begin
 if p_env is null or p_env not in ('test','production') or p_state is null or p_state not in ('approved','refunded','charged_back','in_mediation','rejected','cancelled','pending','in_process')
 or coalesce(p_invoice,'') !~ '^[a-zA-Z0-9_-]{1,128}$' or coalesce(p_payment,'') !~ '^[0-9]{1,32}$'
 or p_updated is null or not isfinite(p_updated) or p_updated>now()+interval '5 minutes' then return false;end if;
 select a.* into i from private.bv_mp_checkout_intents a join private.bv_mp_plan_mapping m on m.plan_id=a.plan_id and m.environment=a.environment
 join public.plans b on b.id=a.plan_id
 where a.id=p_checkout and a.environment=p_env and a.provider_subscription_id=p_sub and a.state in ('authorized','paid','cancelled','expired')
 and a.consent_at is not null and (a.consent_version='monthly-v1' or (a.consent_version='pix-v1' and a.provider_subscription_id='pix_'||p_payment)) and a.agreed_price_cents=p_amount and m.price_cents=p_amount and m.provider_plan_id=p_plan
 and (p_env='test' or a.state in ('paid','cancelled','expired') or (m.checkout_enabled and b.is_active)) for update of a;
 if not found then return false; end if;
 if p_env='production' and p_state='approved' and not exists(
 select 1 from private.bv_fin_payments f where f.payment=p_payment and f.checkout=i.id and f.invoice=p_invoice and f.state='approved' and f.released_at<=now() and f.updated=p_updated) then return false; end if;
 if p_state='approved' and (p_approved is null or not isfinite(p_approved) or p_approved<i.consent_at-interval '5 minutes' or p_approved>p_updated) then return false;end if;
 insert into private.bv_mp_cycles_v3 as c(environment,invoice,payment,checkout,payment_state,provider_updated,approved_at,paid_until)
 values(p_env,p_invoice,p_payment,i.id,p_state,p_updated,p_approved,case when p_state='approved' then (case when p_env='test' then p_approved else (select released_at from private.bv_fin_payments where payment=p_payment) end)+interval '1 month' end)
 on conflict(environment,invoice) do update set payment_state=excluded.payment_state,provider_updated=excluded.provider_updated,approved_at=excluded.approved_at,paid_until=excluded.paid_until
 where c.checkout=excluded.checkout and c.payment=excluded.payment and (c.provider_updated<excluded.provider_updated or
 (c.provider_updated=excluded.provider_updated and excluded.payment_state in ('refunded','charged_back') and c.payment_state='approved'))
 and c.payment_state not in ('refunded','charged_back');
 if not found then return exists(select 1 from private.bv_mp_cycles_v3 where environment=p_env and invoice=p_invoice and payment=p_payment and checkout=i.id); end if;
 if p_env='test' then return true;end if;
 select max(paid_until) into until_at from private.bv_mp_cycles_v3 where checkout=i.id and environment='production' and payment_state='approved';
 if until_at>now() then target:='active';
 elsif i.state in ('paid','cancelled','expired') then target:='past_due';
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
end $function$
;

create function public.bv_fin_record(p_checkout uuid,p_sub text,p_plan text,p_amount int,p_invoice text,p_payment text,p_state text,p_updated timestamptz,p_approved timestamptz,p_release timestamptz)
returns boolean language plpgsql set search_path='' as $$
declare i private.bv_mp_checkout_intents%rowtype;
begin
 select a.* into i from private.bv_mp_checkout_intents a join private.bv_mp_plan_mapping m on m.environment=a.environment and m.plan_id=a.plan_id
 where a.environment='production' and a.id=p_checkout and a.provider_subscription_id=p_sub and a.agreed_price_cents=p_amount and m.price_cents=p_amount and m.provider_plan_id=p_plan for update of a;
 if not found or p_payment !~ '^[0-9]{1,32}$' or p_updated>now()+interval '5 minutes' then return false;end if;
 if p_state='approved' and (p_release is null or p_release>now() or p_release<p_approved or not isfinite(p_release)) then return false;end if;
 insert into private.bv_fin_payments as f(payment,checkout,invoice,state,updated,released_at,approved_at,next_check)
 values(p_payment,p_checkout,p_invoice,p_state,p_updated,p_release,p_approved,case when p_state='pending' then now()+interval '5 minutes' when p_state='approved' then now()+interval '1 day' end)
 on conflict(payment) do update set state=excluded.state,approved_at=excluded.approved_at,updated=excluded.updated,released_at=coalesce(f.released_at,excluded.released_at),next_check=excluded.next_check
 where f.checkout=p_checkout and f.invoice=p_invoice and f.state not in ('refunded','charged_back') and (f.updated<p_updated or
 (f.updated=p_updated and (f.state in ('pending',p_state) or p_state in ('refunded','charged_back','in_mediation'))));
 if not found then return false;end if;
 if p_state='pending' then return true;end if;
 if not public.bv_mp_apply_cycle_v3('production',p_checkout,p_sub,p_plan,p_amount,p_invoice,p_payment,p_state,p_updated,p_approved) then raise exception 'invalid cycle';end if;
 if i.consent_version='pix-v1' and p_state in ('cancelled','rejected','refunded','charged_back') then
 update private.bv_mp_checkout_intents set state='cancelled',updated_at=now() where id=i.id;end if;
 return true;
end $$;

create function public.bv_fin_due() returns jsonb language plpgsql set search_path='' as $$
declare result jsonb;
begin
 update public.subscriptions s set status='expired' from private.bv_mp_checkout_intents i where i.id=s.id and i.environment='production' and s.status='active' and s.valid_until<=now();
 update private.bv_mp_checkout_intents i set state='expired',updated_at=now() from public.subscriptions s where i.id=s.id and i.environment='production' and i.consent_version='pix-v1' and i.state='paid' and s.status='expired';
 with due as (select payment from private.bv_fin_payments where next_check<=now() and (state='pending' or released_at>now()-interval '40 days') order by next_check limit 4 for update skip locked),
 picked as (update private.bv_fin_payments set next_check=now()+interval '5 minutes' where payment in (select payment from due) returning *)
 select coalesce(jsonb_agg(jsonb_build_object('environment','production','scheduled',true,'topic',case when invoice like 'pix_%' then 'payment' else 'subscription_authorized_payment' end,'resource_id',case when invoice like 'pix_%' then payment else invoice end)),'[]') into result from picked;
 return result;
end $$;

create function public.bv_fin_contract(p_id uuid,p_user uuid) returns jsonb language sql stable set search_path='' as $$
 select jsonb_build_object('id',i.id,'sub',i.provider_subscription_id,'price',i.agreed_price_cents,'plan',m.provider_plan_id,'kind',i.consent_version,'state',i.state)
 from private.bv_mp_checkout_intents i join private.bv_mp_plan_mapping m on m.environment=i.environment and m.plan_id=i.plan_id
 where i.id=p_id and i.environment='production' and (p_user is null or i.user_id=p_user)
$$;
create function public.bv_fin_cancel(p_id uuid,p_sub text) returns boolean language plpgsql set search_path='' as $$
begin
 update private.bv_mp_checkout_intents set state='cancelled',updated_at=now() where id=p_id and environment='production' and provider_subscription_id=p_sub and consent_version='monthly-v1' and state in ('authorized','paid','cancelled');
 return found;
end $$;

create function public.bv_fin_pix_bind(p_id uuid,p_user uuid,p_payment text) returns boolean language plpgsql set search_path='' as $$
begin
 if p_payment !~ '^[0-9]{1,32}$' then return false; end if;
 update private.bv_mp_checkout_intents set provider_subscription_id='pix_'||p_payment,state='authorized',updated_at=now()
 where id=p_id and user_id=p_user and environment='production' and state='pending' and consent_version='pix-v1';
 if not found then return false;end if;
 insert into private.bv_fin_payments(payment,checkout,invoice,state,updated,next_check) values(p_payment,p_id,'pix_'||p_payment,'pending','-infinity',now());
 return true;
end $$;
CREATE OR REPLACE FUNCTION public.bv_mp_reserve_checkout_v2(p_user uuid, p_plan text, p_environment text, p_price integer, p_consent_version text)
 RETURNS uuid
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE v_id uuid;
BEGIN
 IF p_consent_version is null or (p_consent_version<>'monthly-v1' and not (p_consent_version='pix-v1' and p_environment='production')) THEN RAISE EXCEPTION 'consent_required'; END IF;
 -- Confirmed email is validated by the authenticated Edge Function via Auth API.
 IF NOT EXISTS(SELECT 1 FROM private.bv_mp_plan_mapping m JOIN public.plans p ON p.id=m.plan_id WHERE m.environment=p_environment AND m.plan_id=p_plan AND m.checkout_enabled AND (p_environment='test' OR p.is_active) AND p.monthly_price_cents=m.price_cents AND m.price_cents=p_price) THEN RAISE EXCEPTION 'checkout_disabled'; END IF;
 perform pg_advisory_xact_lock(hashtextextended(p_user::text,7));
 if p_environment='production' and exists(select 1 from public.subscriptions where user_id=p_user and status='active' and valid_until>now()) then return null;end if;
 INSERT INTO private.bv_mp_checkout_intents(user_id,plan_id,environment,agreed_price_cents,consent_at,consent_version) VALUES(p_user,p_plan,p_environment,p_price,now(),p_consent_version) ON CONFLICT DO NOTHING RETURNING id INTO v_id;
 RETURN v_id;
END $function$
;

create function public.bv_fin_receipts() returns jsonb language sql security definer set search_path='' as $$
 with due as (select f.payment from private.bv_fin_payments f join private.bv_mp_cycles_v3 c on c.payment=f.payment and c.environment='production' and c.checkout=f.checkout
 where f.state='approved' and c.payment_state='approved' and f.mail_state in ('waiting','sending') and f.mail_after<=now() and f.tries<6 order by f.mail_after limit 4 for update of f skip locked),
 picked as (update private.bv_fin_payments set mail_state='sending',tries=tries+1,mail_after=now()+interval '10 minutes' where payment in (select payment from due) returning *)
 select coalesce(jsonb_agg(jsonb_build_object('receipt',f.receipt,'email',u.email,'plan',p.name,'price',i.agreed_price_cents,'paid',c.approved_at,'until',c.paid_until,'method',i.consent_version)),'[]')
 from picked f join private.bv_mp_checkout_intents i on i.id=f.checkout and i.environment='production'
 join private.bv_mp_cycles_v3 c on c.payment=f.payment and c.environment='production' and c.checkout=f.checkout
 join auth.users u on i.user_id=u.id and u.email_confirmed_at is not null join public.plans p on p.id=i.plan_id
$$;
create function public.bv_fin_delivered(p_receipt uuid) returns void language sql set search_path='' as $$
 update private.bv_fin_payments set mail_state='sent' where receipt=p_receipt and mail_state='sending'
$$;
create function public.bv_fin_dashboard() returns jsonb language plpgsql stable security definer set search_path='' as $$
declare me uuid:=auth.uid(); admin_ok boolean:=coalesce(private.current_staff_role()='admin',false);
begin
 if me is null or private.bv_account_access_allowed_v1() is not true then raise exception 'no access'; end if;
 return jsonb_build_object('admin',admin_ok,'students',(
 select coalesce(jsonb_agg(to_jsonb(q) order by q.name),'[]') from (
 select p.id,coalesce(nullif(p.full_name,''),p.display_name,'Estudante') as name,p.id=me as own,
 (select jsonb_agg(jsonb_build_object('title',c.title,'source',e.source,'until',e.valid_until)) from public.enrollments e join public.courses c on e.course_id=c.id where e.user_id=p.id and c.deleted_at is null) courses,
 (select jsonb_agg(jsonb_build_object('id',i.id,'plan',i.plan_id,'price',i.agreed_price_cents,'state',i.state,'method',i.consent_version,'until',s.valid_until,'active',coalesce(s.status='active' and s.valid_until>now(),false),'created',i.created_at,
 'payments',(select jsonb_agg(jsonb_build_object('receipt',f.receipt,'state',f.state,'paid',coalesce(c.approved_at,f.approved_at),'until',c.paid_until,'mail',f.mail_state,'released',f.released_at) order by f.updated desc) from private.bv_fin_payments f left join private.bv_mp_cycles_v3 c on c.checkout=f.checkout and c.environment='production' and c.payment=f.payment where f.checkout=i.id))
 order by i.created_at desc) from private.bv_mp_checkout_intents i left join public.subscriptions s on s.id=i.id where i.user_id=p.id and i.environment='production') contracts
 from public.profiles p where p.id=me or (admin_ok and (exists(select 1 from public.enrollments where user_id=p.id) or exists(select 1 from private.bv_mp_checkout_intents where user_id=p.id and environment='production')))
 ) q));
end $$;
revoke all on function public.bv_fin_record(uuid,text,text,int,text,text,text,timestamptz,timestamptz,timestamptz) from public,anon,authenticated;
grant execute on function public.bv_fin_record(uuid,text,text,int,text,text,text,timestamptz,timestamptz,timestamptz) to service_role;
revoke all on function public.bv_fin_due() from public,anon,authenticated;
grant execute on function public.bv_fin_due() to service_role;
revoke all on function public.bv_fin_contract(uuid,uuid) from public,anon,authenticated;
grant execute on function public.bv_fin_contract(uuid,uuid) to service_role;
revoke all on function public.bv_fin_cancel(uuid,text) from public,anon,authenticated;
grant execute on function public.bv_fin_cancel(uuid,text) to service_role;
revoke all on function public.bv_fin_pix_bind(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.bv_fin_pix_bind(uuid,uuid,text) to service_role;
revoke all on function public.bv_fin_receipts() from public,anon,authenticated;
grant execute on function public.bv_fin_receipts() to service_role;
revoke all on function public.bv_fin_delivered(uuid) from public,anon,authenticated;
grant execute on function public.bv_fin_delivered(uuid) to service_role;
revoke all on function public.bv_fin_dashboard() from public,anon,authenticated;
grant execute on function public.bv_fin_dashboard() to authenticated;
