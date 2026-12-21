begin;
do $test$
declare u uuid; s uuid; l uuid; sig jsonb; ref jsonb; cid uuid; fail bool;
begin
 if exists(select from public.plans where is_active) then raise exception 'prelaunch only';end if;
 select user_id into strict u from private.staff_members where role='admin' and exists(select from auth.mfa_factors f where f.user_id=staff_members.user_id and f.status='verified') limit 1;
 select p.id into strict s from public.profiles p join auth.users a on p.id=a.id where a.email_confirmed_at is not null and a.deleted_at is null and p.id<>u and length(trim(p.full_name))>1 and not exists(select from private.bv_student_account_control_v1 b where b.user_id=p.id and b.status in ('blocked','deleted')) limit 1;
 insert into private.bv_signer_links_v1(student,signer,kind,verified_by,valid_until) values(s,s,'adult',u,current_date+1) returning id into l;
 sig:=jsonb_build_object('name','Responsável Teste','link',l,'price',47880,'plan','basic','method','annual12-v1','version','BV-2026-12-20.3','hash','82c782a9384935f8161469b3e0645df2396d7b97b023b61da40fbac92defe781','notice',true,'accept',true,'responsible',true,'installments',12,'interestFree',true,'unit',3990,'fidelity12',true,'feePercent',10);
 update private.bv_mp_plan_mapping set checkout_enabled=true where environment='production' and plan_id='basic';
 update public.plans set is_active=true where id='basic';


 ref:=public.bv_legal_reserve_v1(s,'basic',47880,'annual12-v1',sig);
 cid:=(ref->>'id')::uuid;
 if not public.bv_fin_annual_bind(cid,s,'99881234') then raise exception 'bind';end if;
 perform set_config('request.jwt.claim.sub',s::text,true);
 insert into private.bv_withdrawals_v1(checkout,actor) values(cid,s);
 update private.bv_fin_payments set state='approved',released_at=now()-interval '90 days',approved_at=now()-interval '90 days' where checkout=cid;
 perform set_config('request.jwt.claim.sub',u::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'aal','aal2')::text,true);
 for k in 1..2 loop
 begin
 perform public.bv_review_annual_v3(cid,case k when 1 then 'waiver' else 'voluntary' end,case k when 1 then 1 else 47881 end,'Teste de limite');
 raise exception 'unexpected fee';
 exception when others then if sqlerrm<>'invalid_fee' then raise;end if;end;
 end loop;
 perform public.bv_review_annual_v3(cid,'voluntary',100,'Teste de revisão');
 if not exists(select from private.bv_review_annual_v3 where checkout=cid and fee=100 and refund=private.bv_annual_refund(47880,now()-interval '90 days',now())-100) then raise exception 'review mismatch';end if;
 begin
 perform public.bv_review_annual_v3(cid,'full',0,'Teste de duplicidade');
 raise exception 'duplicate';
 exception when unique_violation then null;end;
end $test$;
select 'passed' result;
rollback;