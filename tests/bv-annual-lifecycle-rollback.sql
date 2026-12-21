-- Transactional integration checks. Never commit test changes or send email.
begin;
do $test$
declare
 who uuid; plan record; cid uuid; pay text; handle text;
 stamp timestamptz:=now()-interval '1 minute'; due timestamptz; done int:=0;
begin
 if exists(select 1 from private.bv_fin_payments) or exists(select 1 from public.plans where is_active) then raise exception 'isolated prelaunch fixture only';end if;
 select user_id into strict who from private.staff_members where role='admin' limit 1;
 for plan in select m.plan_id,m.provider_plan_id,(m.price_cents*95/100)*12 as price_cents from private.bv_mp_plan_mapping m join public.plans p on p.id=m.plan_id and m.price_cents=p.monthly_price_cents
 where m.environment='production' and (m.plan_id,m.price_cents) in (('basic',4990),('plus',5990),('prime',8990)) loop
  update private.bv_mp_plan_mapping set checkout_enabled=true where environment='production' and plan_id=plan.plan_id;
  update public.plans set is_active=true where id=plan.plan_id;
  pay:='99110'||plan.price_cents;handle:='annual_'||pay;
  cid:=public.bv_mp_reserve_checkout_v2(who,plan.plan_id,'production',plan.price_cents,'annual12-v1');
  if cid is null or not public.bv_fin_annual_bind(cid,who,pay) then raise exception 'binding';end if;
  if public.bv_fin_record(cid,handle,plan.provider_plan_id,plan.price_cents+1,handle,pay,'approved',stamp,stamp,stamp) then raise exception 'price mismatch';end if;
  if public.bv_fin_record(cid,handle,plan.provider_plan_id,plan.price_cents,handle,pay,'approved',stamp,stamp,null) then raise exception 'release missing';end if;
  if not public.bv_fin_record(cid,handle,plan.provider_plan_id,plan.price_cents,handle,pay,'pending',stamp,null,null) then raise exception 'pending';end if;
  if exists(select 1 from public.subscriptions where id=cid) or jsonb_array_length(public.bv_fin_receipts())<>0 then raise exception 'premature'; end if;
  for k in 1..2 loop
   if not public.bv_fin_record(cid,handle,plan.provider_plan_id,plan.price_cents,handle,pay,'approved',stamp,stamp,stamp) then raise exception 'approved';end if;
  end loop;
  select valid_until into strict due from public.subscriptions where id=cid and user_id=who and plan_id=plan.plan_id and status='active';
  if due<>stamp+interval '12 months' then raise exception 'term'; end if;
  if public.bv_mp_reserve_checkout_v2(who,plan.plan_id,'production',plan.price_cents,'annual12-v1') is not null then raise exception 'duplicate';end if;
  if jsonb_array_length(public.bv_fin_receipts())<>1 then raise exception 'receipt'; end if;
  if jsonb_array_length(public.bv_fin_receipts())<>0 then raise exception 'duplicate receipt';end if;
  update public.subscriptions set valid_until=now()-interval '1 second' where id=cid;
  perform public.bv_fin_due();
  if not exists(select 1 from public.subscriptions where id=cid and status='expired') then raise exception 'expiry'; end if;
  cid:=public.bv_mp_reserve_checkout_v2(who,plan.plan_id,'production',plan.price_cents,'annual12-v1');
  pay:='99111'||plan.price_cents;handle:='annual_'||pay;
  if cid is null or not public.bv_fin_annual_bind(cid,who,pay) then raise exception 'renew';end if;
  if not public.bv_fin_record(cid,handle,plan.provider_plan_id,plan.price_cents,handle,pay,'approved',stamp,stamp,stamp) then raise exception 'renew approval';end if;
  if not exists(select 1 from public.subscriptions where id=cid and status='active') then raise exception 'reactivation';end if;
  if not public.bv_fin_record(cid,handle,plan.provider_plan_id,plan.price_cents,handle,pay,'refunded',now(),stamp,null) then raise exception 'refund'; end if;
  if exists(select 1 from public.subscriptions where id=cid and status='active') then raise exception 'refund active';end if;
  done:=done+1;
 end loop;
 if done<>3 then raise exception 'missing plan';end if;
end $test$;
select 'passed' as lifecycle, count(*) as cycles from private.bv_fin_payments;
rollback;