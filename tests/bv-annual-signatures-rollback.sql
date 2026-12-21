begin;
do $test$
declare u uuid; s uuid; l uuid; sig jsonb; ref jsonb; cid uuid; fail bool;
begin
 if exists(select from public.plans where is_active) then raise exception 'prelaunch only';end if;
 select user_id into strict u from private.staff_members where role='admin' limit 1;
 select p.id into strict s from public.profiles p join auth.users a on p.id=a.id where a.email_confirmed_at is not null and a.deleted_at is null and p.id<>u and length(trim(p.full_name))>1 and not exists(select from private.bv_student_account_control_v1 b where b.user_id=p.id and b.status in ('blocked','deleted')) limit 1;
 insert into private.bv_signer_links_v1(student,signer,kind,verified_by,valid_until) values(s,u,'teen',u,current_date+1) returning id into l;
 sig:=jsonb_build_object('name','Responsável Teste','link',l,'price',47880,'plan','basic','method','annual12-v1','version','BV-2026-12-20.3','hash','82c782a9384935f8161469b3e0645df2396d7b97b023b61da40fbac92defe781','notice',true,'accept',true,'responsible',true,'installments',12,'interestFree',true,'unit',3990,'fidelity12',true,'feePercent',10);
 update private.bv_mp_plan_mapping set checkout_enabled=true where environment='production' and plan_id='basic';
 update public.plans set is_active=true where id='basic';
 update private.bv_terms_v1 set active=false where version='BV-2026-12-20.3';
 for k in 1..12 loop
 if k=2 then update private.bv_terms_v1 set active=true where version='BV-2026-12-20.3';end if;
 fail:=false;
 begin
 perform public.bv_legal_reserve_v1(case when k=2 then s else u end,'basic',47880,'annual12-v1',case k when 3 then sig-'responsible' when 4 then sig-'notice' when 5 then sig-'accept' when 6 then sig-'hash' when 7 then sig-'unit' when 8 then sig-'interestFree' when 9 then sig-'installments' when 10 then sig-'fidelity12' when 11 then sig-'feePercent' when 12 then sig||'{"feePercent":20}'::jsonb else sig end);
 exception when others then fail:=true;end;
 if not fail then raise exception 'wrong acceptance %',k;end if;
 end loop;
 ref:=public.bv_legal_reserve_v1(u,'basic',47880,'annual12-v1',sig);
 cid:=(ref->>'id')::uuid;
 if cid is null or not exists(select from private.bv_mp_checkout_intents where id=cid and user_id=s) then raise exception 'beneficiary';end if;
 if not exists(select from private.bv_signed_v1 where checkout=cid and signer=u and evidence->>'role'='teen' and evidence->>'fidelity12'='true' and evidence->>'feePercent'='10') then raise exception 'missing signature';end if;
 if public.bv_fin_contract(cid,s) is not null or public.bv_fin_contract(cid,u) is null then raise exception 'ownership';end if;
 if exists(select from public.subscriptions where id=cid) then raise exception 'premature access';end if;
if private.bv_annual_refund(47880,'2026-01-01 12:00Z','2026-07-05 12:00Z')<>23612 or private.bv_annual_refund(47880,'2026-01-01 12:00Z','2026-01-08 12:00Z')<>47880 then raise exception 'refund';end if;
 if private.bv_quote_annual_v3(47880,'2026-01-01 12:00Z','2026-07-05 12:00Z',true) is distinct from '{"balance":23612,"maxFee":2361,"net":21251}'::jsonb or
 private.bv_quote_annual_v3(47880,'2026-01-01 12:00Z','2026-07-05 12:00Z',false)->>'net'<>'23612' or
 private.bv_quote_annual_v3(59880,null,now(),true)->>'net'<>'59880' or
 private.bv_quote_annual_v3(95880,'2026-01-01 12:00Z','2026-01-08 12:00Z',true)->>'net'<>'95880' or
 private.bv_quote_annual_v3(47880,'2026-01-01 12:00Z','2027-01-01 12:00Z',true)->>'net'<>'0' then raise exception 'quote';end if;
 perform set_config('request.jwt.claim.sub',u::text,true);
 if not public.bv_fin_annual_bind(cid,s,'99881234') then raise exception 'bind';end if;
 perform public.bv_fin_dashboard();
 perform public.bv_withdraw_v1(cid);
 if public.bv_withdraw_v1(cid) is null then raise exception 'withdraw';end if;
begin
 perform public.bv_review_annual_v3(cid,'voluntary',100,'Teste de permissões');
 raise exception 'unexpected access';
 exception when others then if sqlerrm<>'admin_required' then raise;end if;end;
end $test$;
select 'passed' result;
rollback;