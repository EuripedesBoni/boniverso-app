-- Staff generation quota is independent of student generation.
create function private.bv_staff_ai_reserve() returns boolean language plpgsql security definer set search_path='' as $$
 declare u uuid:=auth.uid();
 begin
 if auth.uid() is null or not private.bv_account_access_allowed_v1() or coalesce(private.current_staff_role(),'') not in ('admin','teacher') then raise exception 'Acesso docente necessário.' using errcode='42501';end if;
 perform pg_advisory_xact_lock(204261226);
 if (select count(*) from private.bv_question_ai_usage where course_id is null and created_at>=now()-interval '24 hours')>=10 or (select count(*) from private.bv_question_ai_usage where user_id=u and course_id is null and created_at>=now()-interval '24 hours')>=3 then raise exception 'Limite diário de gerações docentes atingido.';end if;
 insert into private.bv_question_ai_usage(user_id) values(u);
 return true;
 end $$;
create function public.bv_staff_ai_reserve_v1() returns boolean language sql set search_path='' as $$select private.bv_staff_ai_reserve()$$;
revoke all on function private.bv_staff_ai_reserve(),public.bv_staff_ai_reserve_v1() from public,anon,authenticated;
grant execute on function private.bv_staff_ai_reserve(),public.bv_staff_ai_reserve_v1() to authenticated;
-- Every enrolled student receives a monthly snapshot; a diagnostic plan is used without usable grades.
create or replace function private.bv_refresh_monthly_plans() returns int language plpgsql set search_path='' as $$
 declare r record; n int=0; m date:=private.bv_study_month();
 begin
 for r in
  with eligible_courses as (select c.* from public.courses c join private.bv_question_release release on release.course_id=c.id and release.enabled where c.deleted_at is null and c.published),
  entitled as (
    select e.user_id,e.course_id from public.enrollments e join eligible_courses c on c.id=e.course_id where e.valid_until is null or e.valid_until>now()
    union
    select s.user_id,c.id from public.subscriptions s join eligible_courses c on c.visibility<>'private' and (s.plan_id=c.required_plan or s.plan_id='prime') where s.status='active' and s.valid_until>now()
    union
    select members.user_id,c.id from public.classroom_memberships members join public.classrooms cl on cl.id=members.classroom_id and cl.is_active and cl.deleted_at is null join eligible_courses c on c.id=cl.paid_course_id where members.status='active' and c.is_free and c.visibility<>'private'
  )
  select distinct e.user_id,e.course_id from entitled e
  where not exists(select 1 from private.bv_course_only_accounts restricted where restricted.user_id=e.user_id)
  and not exists(select 1 from private.staff_members st where st.user_id=e.user_id)
  and not exists(select 1 from private.bv_student_account_control_v1 ac where ac.user_id=e.user_id and ac.status in ('blocked','deleted'))
 loop
  perform private.bv_make_monthly_plan(r.user_id,r.course_id,m); n:=n+1;
 end loop; return n;
 end $$;
select private.bv_refresh_monthly_plans();
