-- Aggregate-only question bank cost metrics; same admin/verified MFA gate as infrastructure.
create or replace function private.bv_question_cost_metrics(p_month date default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare
  m date:=coalesce(p_month, date_trunc('month',now() at time zone 'America/Sao_Paulo')::date);
  start_at timestamptz; end_at timestamptz; today_at timestamptz;
  ext jsonb; ai jsonb;
begin
  if auth.uid() is null or public.current_staff_role() is distinct from 'admin' or (auth.jwt()->>'aal') is distinct from 'aal2' then
    raise exception 'Acesso administrativo com 2FA necessário' using errcode='42501';
  end if;
  if m<>date_trunc('month',m)::date or m>date_trunc('month',now() at time zone 'America/Sao_Paulo')::date or m<'2026-01-01'::date then
    raise exception 'Mês inválido' using errcode='22023';
  end if;
  start_at:=m::timestamp at time zone 'America/Sao_Paulo';
  end_at:=(m+interval '1 month')::timestamp at time zone 'America/Sao_Paulo';
  today_at:=date_trunc('day',now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo';
  select jsonb_build_object('units',coalesce(sum(units),0),'daily_units',coalesce(sum(units) filter(where ts>=today_at),0),'questions',coalesce(sum(qty) filter(where not pending),0),'reserved_pending',coalesce(sum(qty) filter(where pending),0),'records',count(*))
    into ext from private.bv_ext_usage where ts>=start_at and ts<end_at;
  select jsonb_build_object('student_requests',count(*) filter(where course_id is not null),'student_reserved',coalesce(sum(question_count) filter(where course_id is not null),0),'student_saved',coalesce(sum(question_count) filter(where course_id is not null and consumed),0),'staff_requests',count(*) filter(where course_id is null))
    into ai from private.bv_question_ai_usage where created_at>=start_at and created_at<end_at;
  return jsonb_build_object('month',to_char(m,'YYYY-MM'),'checked_at',now(),'external',ext,'luna',ai,
    'published_questions',(select count(*) from private.bv_question_bank where published and withdrawn_at is null),
    'active_enrolled_students',(select count(distinct e.user_id) from public.enrollments e
      join public.courses c on c.id=e.course_id and c.published and c.deleted_at is null
      join private.bv_question_release qr on qr.course_id=c.id and qr.enabled
      where (e.valid_until is null or e.valid_until>now()) and not exists(select 1 from private.staff_members s where s.user_id=e.user_id)
      and not exists(select 1 from private.bv_student_account_control_v1 a where a.user_id=e.user_id and a.status in ('blocked','deleted'))
      and not exists(select 1 from private.bv_course_only_accounts a where a.user_id=e.user_id)));
end $$;
revoke all on function private.bv_question_cost_metrics(date) from public, anon, authenticated;
grant execute on function private.bv_question_cost_metrics(date) to authenticated;
create or replace function public.bv_question_cost_metrics(p_month date default null)
returns jsonb language sql stable security invoker set search_path='' as $$select private.bv_question_cost_metrics(p_month)$$;
revoke all on function public.bv_question_cost_metrics(date) from public, anon, authenticated;
grant execute on function public.bv_question_cost_metrics(date) to authenticated;
