begin;

do $$
declare u uuid;cid uuid:=gen_random_uuid(); batch jsonb;
begin
 select user_id into u from private.staff_members where role='admin' limit 1;
 insert into private.bv_mp_checkout_intents(id,user_id,plan_id,environment,agreed_price_cents,state,consent_version,consent_at,created_at)
 values(cid,u,'basic','production',4990,'pending','pix-v1',now()-interval '1 minute',now()-interval '1 minute');
 batch:=public.bv_fin_due();
 if not (batch @> jsonb_build_array(jsonb_build_object('topic','pix_lookup','resource_id',cid,'price',4990,'owner',u))) then raise exception 'lookup';end if;
 if not public.bv_fin_pix_bind(cid,u,'9907291234') then raise exception 'bind';end if;
 if public.bv_fin_pix_bind(cid,u,'9907291234') then raise exception 'duplicate';end if;
 if exists(select 1 from public.subscriptions where id=cid) then raise exception 'access';end if;
end $$;
select 'passed' ok;rollback;