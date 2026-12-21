begin;
do $test$
declare u uuid; s uuid; l uuid; sig jsonb; ref jsonb; cid uuid; fail bool;
begin
 if exists(select from public.plans where is_active) then raise exception 'prelaunch only';end if;
 select user_id into strict u from private.staff_members where role='admin' limit 1;
 select p.id into strict s from public.profiles p join auth.users a on p.id=a.id where a.email_confirmed_at is not null and a.deleted_at is null and p.id<>u and length(trim(p.full_name))>1 and not exists(select from private.bv_student_account_control_v1 b where b.user_id=p.id and b.status in ('blocked','deleted')) limit 1;
 insert into private.bv_signer_links_v1(student,signer,kind,verified_by,valid_until) values(s,u,'teen',u,current_date+1) returning id into l;
 sig:=jsonb_build_object('name','Responsável Teste','link',l,'price',4990,'plan','basic','method','pix-v1','version','BV-2026-12-21.1','hash','7a12735362fc2a480a0c65dd58ff2339fa0af2654aa26a2acc1427e3d0df4127','notice',true,'accept',true,'responsible',true);
 update private.bv_mp_plan_mapping set checkout_enabled=true where environment='production' and plan_id='basic';
 update public.plans set is_active=true where id='basic';
 update private.bv_terms_v1 set active=false where version='BV-2026-12-21.1';
 for k in 1..6 loop
 if k=2 then update private.bv_terms_v1 set active=true where version='BV-2026-12-21.1';end if;
 fail:=false;
 begin
 perform public.bv_legal_reserve_v1(case when k=2 then s else u end,'basic',4990,'pix-v1',case k when 3 then sig-'responsible' when 4 then sig-'notice' when 5 then sig-'accept' when 6 then sig-'hash' else sig end);
 exception when others then fail:=true;end;
 if not fail then raise exception 'wrong acceptance %',k;end if;
 end loop;
 ref:=public.bv_legal_reserve_v1(u,'basic',4990,'pix-v1',sig);
 cid:=(ref->>'id')::uuid;
 if cid is null or not exists(select from private.bv_mp_checkout_intents where id=cid and user_id=s) then raise exception 'beneficiary';end if;
 if not exists(select from private.bv_signed_v1 where checkout=cid and signer=u and evidence->>'role'='teen') then raise exception 'missing signature';end if;
 if public.bv_fin_contract(cid,s) is not null or public.bv_fin_contract(cid,u) is null then raise exception 'ownership';end if;
 if exists(select from public.subscriptions where id=cid) then raise exception 'premature access';end if;
end $test$;
select 'passed' result;
rollback;