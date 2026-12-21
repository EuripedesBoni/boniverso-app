do $guard$
begin
 if exists(select from public.plans where is_active) or exists(select from private.bv_mp_plan_mapping where environment='production' and checkout_enabled) or exists(select from private.bv_terms_v1 where active) then raise exception 'check rollout';end if;
 update private.bv_terms_v1 set active=true where version='BV-2026-12-20.3' and fingerprint='82c782a9384935f8161469b3e0645df2396d7b97b023b61da40fbac92defe781' and encode(sha256(convert_to(body,'UTF8')),'hex')=fingerprint;
 if not found then raise exception 'version mismatch';end if;
end $guard$;
create table private.bv_review_annual_v3(
 checkout uuid primary key references private.bv_signed_v1(checkout), reviewer uuid not null, reviewed timestamptz not null default now(),
 fee integer not null check (fee>=0), refund integer not null check(refund>=0),reason text not null, justification text not null
);
alter table private.bv_review_annual_v3 enable row level security;
revoke all on private.bv_review_annual_v3 from public,anon,authenticated;
create function public.bv_review_annual_v3(p_id uuid,p_reason text,p_fee integer,p_note text)
returns boolean language plpgsql security definer set search_path='' as $fn$
declare q jsonb; price int;
begin
 if private.current_staff_role() is distinct from 'admin' then raise exception 'admin_required';end if;
 if p_reason is null or p_reason not in ('voluntary','waiver','full') or p_fee is null or p_fee<0 or coalesce(length(trim(p_note)),0) not between 10 and 400 then raise exception 'invalid_review';end if;
 select i.agreed_price_cents, private.bv_quote_annual_v3(i.agreed_price_cents,f.released_at,w.requested,true) into strict price,q
 from private.bv_mp_checkout_intents i join private.bv_signed_v1 a on a.checkout=i.id join private.bv_withdrawals_v1 w on w.checkout=i.id
 join private.bv_fin_payments f on f.checkout=i.id
 where i.id=p_id and i.environment='production' and i.consent_version='annual12-v1' and a.version='BV-2026-12-20.3' and a.evidence->'fidelity12'='true'::jsonb and a.evidence->>'feePercent'='10'
 and a.signer<>auth.uid() and i.user_id<>auth.uid() and f.state='approved' and f.released_at is not null for update of f;
 if p_fee>(case when p_reason='voluntary' then (q->>'maxFee')::int else 0 end) then raise exception 'invalid_fee';end if;
 insert into private.bv_review_annual_v3(checkout,reviewer,fee,refund,reason,justification)
 values(p_id,auth.uid(),p_fee,(case when p_reason='full' then price else (q->>'balance')::int end)-p_fee,p_reason,trim(p_note));
 return true;
end $fn$;
revoke all on function public.bv_review_annual_v3(uuid,text,integer,text) from public,anon;
grant execute on function public.bv_review_annual_v3(uuid,text,integer,text) to authenticated;
CREATE OR REPLACE FUNCTION public.bv_fin_dashboard()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare me uuid:=auth.uid(); admin_ok boolean:=coalesce(private.current_staff_role()='admin',false);
begin
 if me is null or private.bv_account_access_allowed_v1() is not true then raise exception 'no access'; end if;
 return jsonb_build_object('admin',admin_ok,'legal_ready',exists(select 1 from private.bv_terms_v1 where active and version='BV-2026-12-20.3'),'sales_ready',exists(select 1 from private.bv_mp_plan_mapping m join public.plans p on p.id=m.plan_id where p.is_active and m.environment='production' and m.checkout_enabled),'students',(
 select coalesce(jsonb_agg(to_jsonb(q) order by q.name),'[]') from (
 select p.id,coalesce(nullif(p.full_name,''),p.display_name,'Estudante') as name,p.id=me as own,
 (select jsonb_agg(jsonb_build_object('title',c.title,'source',e.source,'until',e.valid_until)) from public.enrollments e join public.courses c on e.course_id=c.id where e.user_id=p.id and c.deleted_at is null) courses,
 (select jsonb_agg(jsonb_build_object('id',i.id,'signed',a.checkout is not null,'manage',coalesce(a.signer,i.user_id)=me,'student',a.evidence->>'beneficiary','review',(select jsonb_build_object('fee',r.fee,'refund',r.refund,'time',r.reviewed,'reason',r.reason) from private.bv_review_annual_v3 r where r.checkout=i.id),'withdrawal',w.protocol,'requested',w.requested,'quote',case when i.consent_version='annual12-v1' then
 (select private.bv_quote_annual_v3(i.agreed_price_cents,f.released_at,coalesce(w.requested,now()),a.version='BV-2026-12-20.3' and a.evidence->'fidelity12'='true'::jsonb)
 from private.bv_fin_payments f where f.checkout=i.id and f.released_at is not null and f.state='approved' limit 1) end,'plan',i.plan_id,'price',i.agreed_price_cents,'state',i.state,'method',i.consent_version,'until',s.valid_until,'active',coalesce(s.status='active' and s.valid_until>now(),false),'created',i.created_at,
 'payments',(select jsonb_agg(jsonb_build_object('receipt',f.receipt,'state',f.state,'paid',coalesce(c.approved_at,f.approved_at),'until',c.paid_until,'mail',f.mail_state,'released',f.released_at) order by f.updated desc) from private.bv_fin_payments f left join private.bv_mp_cycles_v3 c on c.checkout=f.checkout and c.environment='production' and c.payment=f.payment where f.checkout=i.id))
 order by i.created_at desc) from private.bv_mp_checkout_intents i left join private.bv_signed_v1 a on a.checkout=i.id left join private.bv_withdrawals_v1 w on w.checkout=i.id left join public.subscriptions s on s.id=i.id where ((admin_ok and p.id<>me and i.user_id=p.id) or (p.id=me and coalesce(a.signer,i.user_id)=me)) and i.environment='production') contracts
 from public.profiles p where p.id=me or (admin_ok and (exists(select 1 from public.enrollments where user_id=p.id) or exists(select 1 from private.bv_mp_checkout_intents where user_id=p.id and environment='production')))
 ) q));
end $function$
;