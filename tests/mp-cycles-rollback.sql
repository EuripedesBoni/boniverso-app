-- Isolated test database only, with a seeded admin and inactive commercial plans.
begin;
do $test$
declare uid uuid; cid uuid; mp text; env text; dt timestamptz:=now()-interval '1 day'; v timestamptz; ok boolean;
begin
 select user_id into strict uid from private.staff_members where role='admin' limit 1;
 foreach env in array array['test','production'] loop
 begin
 cid:=gen_random_uuid();
 select provider_plan_id into strict mp from private.bv_mp_plan_mapping where plan_id='basic' and environment=env;
 insert into private.bv_mp_checkout_intents(id,user_id,environment,plan_id,state,provider_subscription_id,agreed_price_cents,consent_at,consent_version)
 values(cid,uid,env,'basic','authorized','fixture-'||cid,4990,dt-interval '3 months','monthly-v1');
 if public.bv_mp_apply_cycle_v3(env,cid,'fixture-'||cid,mp,5990,'a','111','approved',dt,dt) then raise exception 'price';end if;
 if env='production' then
   if public.bv_mp_apply_cycle_v3(env,cid,'fixture-'||cid,mp,4990,'a','111','approved',dt,dt) then raise exception 'sales closed'; end if;
   update private.bv_mp_plan_mapping set checkout_enabled=true where environment=env and plan_id='basic';
   update public.plans set is_active=true where id='basic';
 perform public.bv_fin_record(cid,'fixture-'||cid,mp,4990,'a','111','approved',dt,dt,dt);
 end if;
 if not public.bv_mp_apply_cycle_v3(env,cid,'fixture-'||cid,mp,4990,'a','111','approved',dt,dt) then raise exception 'cycle';end if;
 if env='test' and exists(select from public.subscriptions where id=cid) then raise exception 'test leakage';end if;
 if env='production' then
 select valid_until into strict v from public.subscriptions where id=cid and status='active';
 perform public.bv_mp_apply_cycle_v3(env,cid,'fixture-'||cid,mp,4990,'a','111','approved',dt,dt);
 if (select valid_until from public.subscriptions where id=cid)<>v then raise exception 'replay';end if;
 perform public.bv_mp_apply_cycle_v3(env,cid,'fixture-'||cid,mp,4990,'a','111','refunded',now(),dt);
 perform public.bv_mp_apply_cycle_v3(env,cid,'fixture-'||cid,mp,4990,'a','111','approved',dt,dt);
 if not exists(select from public.subscriptions where id=cid and status='past_due') then raise exception 'refund';end if;
 perform public.bv_fin_record(cid,'fixture-'||cid,mp,4990,'b','222','approved',now(),now(),now());
 if not exists(select from public.subscriptions where id=cid and status='active' and valid_until>v) then raise exception 'reactivation';end if;
 update public.subscriptions set valid_until=now()-interval '1 second' where id=cid;
 perform public.bv_fin_due();
 if not exists(select from public.subscriptions where id=cid and status='expired') then raise exception 'expiry';end if;
 end if;
 raise exception using errcode='Z0099',message='rollback fixture';
 exception when sqlstate 'Z0099' then null; end;
 end loop;
end $test$;
rollback;