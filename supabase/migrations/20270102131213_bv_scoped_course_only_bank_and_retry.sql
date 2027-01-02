-- Scope-limited own-bank practice for selected course-only students.
-- No student identifiers are included; personal grants are provisioned privately.
create table private.bv_course_only_question_grants (
  user_id uuid primary key references private.bv_course_only_writing_access(user_id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  granted_at timestamptz not null default now(),
  granted_by uuid not null references auth.users(id) on delete restrict
);
alter table private.bv_course_only_question_grants enable row level security;
revoke all on private.bv_course_only_question_grants from public, anon, authenticated, service_role;
create index bv_course_only_question_grants_course_idx on private.bv_course_only_question_grants(course_id);
create index bv_course_only_question_grants_actor_idx on private.bv_course_only_question_grants(granted_by);

create function private.bv_course_only_question_allowed(p_course uuid)
returns boolean language sql stable security definer set search_path=''
as $$
 select auth.uid() is not null and private.bv_my_course_only() and exists (
  select 1 from private.bv_course_only_question_grants g
  join private.bv_my_course_only_writing_scope() s on s.course_id=g.course_id
  join private.bv_question_release r on r.course_id=g.course_id and r.enabled
  where g.user_id=auth.uid() and (p_course is null or g.course_id=p_course)
    and exists(select 1 from auth.users u where u.id=g.user_id and u.email_confirmed_at is not null and u.deleted_at is null and coalesce(u.banned_until,'-infinity'::timestamptz)<now())
 );
$$;
create function public.bv_my_course_only_question_access()
returns boolean language sql stable set search_path=''
as $$ select private.bv_course_only_question_allowed(null::uuid); $$;
revoke execute on function private.bv_course_only_question_allowed(uuid),public.bv_my_course_only_question_access() from public,anon,authenticated,service_role;
grant execute on function private.bv_course_only_question_allowed(uuid),public.bv_my_course_only_question_access() to authenticated;

-- The existing administrator-only retry mechanism can authorize one new
-- attempt within an explicitly provisioned writing scope, not outside it.
CREATE OR REPLACE FUNCTION private.bv_essay_retry_target_allowed(p_user uuid, p_assignment uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  select exists (
    select 1 from auth.users u
    join public.assignments a on a.id = p_assignment
    join public.courses c on c.id = a.course_id and c.published and c.deleted_at is null
    where u.id = p_user and u.deleted_at is null and u.email_confirmed_at is not null
      and nullif(btrim(u.email), '') is not null
      and coalesce(u.banned_until, '-infinity'::timestamptz) < now()
      and a.published and a.archived_at is null
      and not exists (select 1 from private.staff_members sm where sm.user_id = u.id)
      and (not exists (select 1 from private.bv_course_only_accounts ca where ca.user_id = u.id)
      or exists (
        select 1 from private.bv_course_only_writing_access g
        where g.user_id = u.id and g.classroom_id = a.classroom_id and g.course_id = a.course_id
          and exists (select 1 from public.classrooms cl where cl.id=g.classroom_id and cl.paid_course_id=g.course_id)
          and exists (select 1 from public.enrollments e where e.user_id=u.id and e.course_id=g.course_id and (e.valid_until is null or e.valid_until>now()))
      ))
      and not exists (
        select 1 from private.bv_student_account_control_v1 ac
        where ac.user_id = u.id and ac.status in ('blocked', 'deleted')
      )
      and case when a.classroom_id is null then private.bv_essay_retry_course_access(u.id, a.course_id)
      else exists (
        select 1 from public.classrooms cl
        join public.classroom_memberships m on m.classroom_id = cl.id and m.user_id = u.id
        where cl.id = a.classroom_id and cl.is_active and cl.deleted_at is null and m.status = 'active'
          and (cl.paid_course_id is null or private.bv_essay_retry_course_access(u.id, cl.paid_course_id))
          and (a.section_id is null or (m.section_id = a.section_id and exists (
            select 1 from public.classroom_sections sec where sec.id = a.section_id and sec.is_active
          )))
      ) end
  );
$function$
;
CREATE OR REPLACE FUNCTION private.bv_my_essay_retries()
 RETURNS TABLE(assignment_id uuid, previous_submission_id uuid, used_at timestamp with time zone, available boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select r.assignment_id, r.previous_submission_id, r.used_at,
    r.used_at is null and private.bv_essay_retry_available(r.assignment_id)
  from private.bv_essay_retries r
  where r.user_id = (select auth.uid()) and (select private.bv_account_access_allowed_v1())
    and (not (select private.bv_my_course_only()) or private.bv_essay_retry_target_allowed(r.user_id,r.assignment_id))
  order by r.opened_at desc, r.id desc;
$function$
;
alter policy bv_course_only_writing_pdf_upload on storage.objects
  with check (
    bucket_id <> 'boniverso-essays'
    or not (select private.bv_my_course_only())
    or (
      (storage.foldername(name))[1] = (select auth.uid())::text
      and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}[.]pdf$'
      and exists (
        select 1 from public.assignments a
        where a.id::text = (storage.foldername(objects.name))[2]
          and (a.due_at is null or a.due_at > now() or private.bv_essay_retry_available(a.id))
      )
    )
  );
CREATE OR REPLACE FUNCTION private.bv_published_essay_report_v1(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  s record;
  d record;
  actor uuid := auth.uid();
begin
  if actor is null or not private.bv_account_access_allowed_v1() then
    raise exception 'Acesso não autorizado' using errcode = '42501';
  end if;

  select sub.id, sub.user_id, sub.status, sub.archived_for_retry, sub.score, sub.feedback,
    sub.competencies, sub.graded_at, sub.submitted_at, sub.body, sub.attachment_path,
    sub.attachment_name, a.title, a.writing_genre, a.max_points, c.title as course_title, p.display_name
  into s
  from public.submissions sub
  join public.assignments a on a.id = sub.assignment_id
  join public.courses c on c.id = a.course_id
  left join public.profiles p on p.id = sub.user_id
  where sub.id = p_submission_id
    and (sub.archived_at is null or sub.archived_for_retry)
    and (sub.user_id = actor or private.bv_staff_classroom_scope_v1(a.classroom_id))
    and (
      not private.bv_my_course_only()
      or (sub.user_id = actor and (sub.archived_at is null or (sub.archived_for_retry and private.bv_essay_retry_target_allowed(actor,a.id))) and a.published and a.archived_at is null
        and exists (
          select 1 from private.bv_my_course_only_writing_scope() scope
          where scope.classroom_id = a.classroom_id and scope.course_id = a.course_id
            and (a.section_id is null or scope.section_id = a.section_id)
        ))
    );

  if not found then
    raise exception 'Entrega indisponível' using errcode = '42501';
  end if;
  if s.status = 'graded' then
    select general_feedback, improvements into d
    from public.ai_review_drafts
    where submission_id = s.id and review_state = 'published' and competencies = s.competencies;
    return to_jsonb(s) || jsonb_build_object('general_feedback', d.general_feedback, 'improvements', d.improvements);
  end if;
  return to_jsonb(s) - 'score' - 'feedback' - 'competencies' - 'graded_at';
end;
$function$
;
-- Do not modify bv_study_course_allowed: its consumers (paid AI, provider,
-- weekly assessments and planning) must remain unavailable to course-only accounts.
CREATE OR REPLACE FUNCTION private.bv_study_question_api(action text, p jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
#variable_conflict use_variable
 declare u uuid:=auth.uid(); c uuid; aid uuid; a private.bv_question_attempt%rowtype;
 q jsonb; item jsonb; i int; result jsonb; plan_id uuid; selected_month date; staff text;
 topic text; axis_filter text; format_filter text; board text; difficulty text; src text; yr int; lim int; mode text; draft_id uuid;
 begin
 if u is null or not private.bv_account_access_allowed_v1() or (private.bv_my_course_only() and (not private.bv_course_only_question_allowed(null) or action not in ('catalog','start','history','resume','answer','finish'))) then raise exception 'Acesso não disponível para esta conta.' using errcode='42501'; end if;
 staff:=private.current_staff_role();
 if action='catalog' then
  return jsonb_build_object('role',coalesce(staff,'student'),'restricted_bank',private.bv_my_course_only(),'courses',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'enabled',coalesce(r.enabled,false),'published',x.published) order by x.title)
  from public.courses x left join private.bv_question_release r on r.course_id=x.id
  where x.deleted_at is null and ((staff='admin') or (r.enabled and x.published and (private.bv_study_course_allowed(x.id) or private.bv_course_only_question_allowed(x.id))))),'[]'::jsonb),
  'facets',(select jsonb_agg(jsonb_build_array(topic_name,axis_name,fmt,model,yr_text,level_name,src_name,n)) from (select b.topic topic_name,b.axis axis_name,b.format fmt,case when b.board in ('ENEM/INEP','BoniVerso · modelo ENEM') then 'ENEM/INEP · inclui modelo' else b.board end model,b.exam_year::text yr_text,b.difficulty level_name,b.origin src_name,count(*) n from private.bv_question_bank b where b.published and b.format<>'Caderno oficial' group by 1,2,3,4,5,6,7) counts),
  'total',(select count(*) from private.bv_question_bank b where b.published),'revised_total',(select count(*) from private.bv_question_bank b where b.published and b.slug like 'bv-revisado-%'),'curated_total',(select count(*) from private.bv_question_bank b where b.published and b.slug like 'bv-curadoria-%'),'topics',(select jsonb_agg(distinct b.topic) from private.bv_question_bank b where b.published),
  'formats',(select jsonb_agg(distinct b.format) from private.bv_question_bank b where b.published),
  'axes',(select jsonb_agg(distinct b.axis) from private.bv_question_bank b where b.published),
  'boards',(select jsonb_agg(distinct case when b.board in ('ENEM/INEP','BoniVerso · modelo ENEM') then 'ENEM/INEP · inclui modelo' else b.board end) from private.bv_question_bank b where b.published),
  'years',(select jsonb_agg(distinct b.exam_year order by b.exam_year desc) from private.bv_question_bank b where b.published));
 elsif action='release' then
  if staff is distinct from 'admin' then raise exception 'Acesso administrativo necessário.' using errcode='42501'; end if;
  c:=(p->>'course_id')::uuid;
  if not exists(select 1 from public.courses where id=c and deleted_at is null) then raise exception 'Curso inválido'; end if;
  insert into private.bv_question_release(course_id,enabled) values(c,(p->>'enabled')::boolean) on conflict(course_id) do update set enabled=excluded.enabled;
  return jsonb_build_object('ok',true);
 elsif action='ai_reserve' then
  if coalesce(staff,'') not in ('admin','teacher') then raise exception 'Acesso docente necessário.' using errcode='42501';end if;
  perform pg_advisory_xact_lock(204261226);
  if (select count(*) from private.bv_question_ai_usage where created_at>=now()-interval '24 hours')>=10
   or (select count(*) from private.bv_question_ai_usage where user_id=u and created_at>=now()-interval '24 hours')>=3 then raise exception 'Limite diário da Luna atingido.';end if;
  insert into private.bv_question_ai_usage(user_id) values(u);
  return jsonb_build_object('ok',true);
 elsif action='draft_create' then
  if coalesce(staff,'') not in ('admin','teacher') then raise exception 'Acesso docente necessário.' using errcode='42501'; end if;
  if length(trim(p->>'prompt')) not between 15 and 2500 or length(trim(p->>'topic')) not between 2 and 100
   or jsonb_typeof(p->'options') is distinct from 'array' or jsonb_typeof(p->'explanations') is distinct from 'array'
   or exists(select 1 from jsonb_array_elements(p->'options') v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 1 and 900)
   or exists(select 1 from jsonb_array_elements(p->'explanations') v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 8 and 1000)
   or (select count(distinct lower(trim(v#>>'{}'))) from jsonb_array_elements(p->'options') v)<>jsonb_array_length(p->'options')
   then raise exception 'Revise o enunciado, as alternativas e todas as justificativas.'; end if;
  insert into private.bv_question_bank(slug,topic,axis,difficulty,board,exam_year,origin,prompt,options,correct_index,explanations,created_by)
  values(gen_random_uuid()::text,trim(p->>'topic'),coalesce(nullif(p->>'axis',''),'Técnica de escrita'),p->>'difficulty','BoniVerso',extract(year from now() at time zone 'America/Sao_Paulo')::int,
   case when p->>'origin'='Luna' then 'Luna' else 'Autoral' end,trim(p->>'prompt'),p->'options',(p->>'correct_index')::int,p->'explanations',u)
  returning id into draft_id;
  return jsonb_build_object('id',draft_id);
 elsif action='drafts' then
  if coalesce(staff,'') not in ('admin','teacher') then raise exception 'Acesso docente necessário.' using errcode='42501';end if;
  return coalesce((select jsonb_agg(to_jsonb(d) order by d.created_at desc) from (select * from private.bv_question_bank b where not b.published and b.withdrawn_at is null and (staff='admin' or b.created_by=u) order by b.created_at desc limit 100) d),'[]'::jsonb);
 elsif action='publish' then
  if staff is distinct from 'admin' then raise exception 'Acesso administrativo necessário.' using errcode='42501'; end if;
  update private.bv_question_bank set published=true where id=(p->>'id')::uuid and not published and withdrawn_at is null and format<>'Caderno oficial';
  return jsonb_build_object('ok',found);
 end if;
 c:=(p->>'course_id')::uuid;
 if not (private.bv_study_course_allowed(c) or (c is not null and private.bv_course_only_question_allowed(c))) then raise exception 'Curso não liberado ou matrícula sem acesso.' using errcode='42501'; end if;
 if action='plan' then
  selected_month:=coalesce((p->>'month')::date,private.bv_study_month());
  if selected_month=private.bv_study_month() then plan_id:=private.bv_make_monthly_plan(u,c,selected_month); end if;
  return jsonb_build_object('plan',(select to_jsonb(mp)-'user_id' from private.bv_monthly_plan mp where user_id=u and course_id=c and month=selected_month),
    'months',coalesce((select jsonb_agg(month order by month desc) from private.bv_monthly_plan where user_id=u and course_id=c),'[]'::jsonb));
 elsif action='task' then
  plan_id:=(p->>'plan_id')::uuid;
  update private.bv_monthly_plan mp set completed=case when (p->>'done')::boolean then array_append(array_remove(completed,p->>'task_id'),p->>'task_id') else array_remove(completed,p->>'task_id') end
  where id=plan_id and user_id=u and course_id=c and month=private.bv_study_month()
   and exists(select 1 from jsonb_array_elements(tasks) v where v->>'id'=p->>'task_id') returning to_jsonb(mp)-'user_id' into result;
  if result is null then raise exception 'Tarefa não encontrada ou plano encerrado.';end if;return result;
 elsif action='start' then
  mode:=coalesce(p->>'mode','treino'); topic:=case when p->>'topic'='Gêneros textuais' then 'Gêneros e tipologias textuais' else nullif(p->>'topic','') end;axis_filter:=nullif(p->>'axis','');format_filter:=nullif(p->>'format','');board:=nullif(p->>'board','');difficulty:=nullif(p->>'difficulty','');src:=nullif(p->>'origin','');yr:=nullif(p->>'year','')::int;lim:=coalesce((p->>'count')::int,10); if lim not in (5,10,15,20) then raise exception 'Escolha 5, 10, 15 ou 20 questões por treino.'; end if;
  if mode not in ('treino','simulado','erros') then raise exception 'Modo inválido';end if;
  if (select count(*) from private.bv_question_attempt where user_id=u and created_at>now()-interval '24 hours')>=60 then raise exception 'Limite diário de quizzes atingido.';end if;
  select jsonb_agg(to_jsonb(b)-'stimulus_rank'-'tier'-'stem_rank') into result from (
   select *,row_number() over(partition by left(prompt,38) order by stimulus_rank,random()) as stem_rank from (
   select b.id,b.topic,b.axis,b.format,b.stimulus,b.difficulty,b.board,b.exam_year,b.origin,b.prompt,b.options,b.correct_index,b.explanations,b.source_url,b.key_url,
    row_number() over(partition by coalesce(nullif(b.stimulus->>'title',''),b.id::text) order by random()) as stimulus_rank,
    case when b.slug like 'bv-curadoria-%' or b.slug like 'bv-revisado-%' or b.origin='Oficial' then 0 else 1 end as tier
   from private.bv_question_bank b where b.published and b.format<>'Caderno oficial'
    and (topic is null or b.topic=topic) and (axis_filter is null or b.axis=axis_filter) and (format_filter is null or b.format=format_filter) and (board is null or b.board=board or case when b.board in ('ENEM/INEP','BoniVerso · modelo ENEM') then 'ENEM/INEP · inclui modelo' else b.board end=board)
    and (difficulty is null or b.difficulty=difficulty) and (src is null or b.origin=src) and (yr is null or b.exam_year=yr)
    and (mode<>'erros' or exists(select 1 from private.bv_question_attempt prior where prior.user_id=u and prior.course_id=c and prior.answers ? b.id::text and (prior.answers->b.id::text->>'correct')::boolean=false))
   ) distinct_stimuli
   order by stimulus_rank,stem_rank,random() limit lim
  ) b;
  if result is null then return jsonb_build_object('empty',true); end if;
  insert into private.bv_question_attempt(user_id,course_id,mode,questions) values(u,c,mode,result) returning id into aid;
  return jsonb_build_object('id',aid,'questions',(select jsonb_agg(private.bv_question_display_v2(v,coalesce((p->>'inline_stimulus')::boolean,false))) from jsonb_array_elements(result) v));
 elsif action='history' then
  return coalesce((select jsonb_agg(jsonb_build_object('id',a1.id,'mode',a1.mode,'origin',a1.questions->0->>'origin','expired',coalesce(a1.questions->0->>'expired'='true',false) or coalesce(a1.questions->0->>'provider'='adq' and a1.created_at<=now()-interval '24 hours',false),'date',a1.created_at,'finished',a1.finished_at is not null,'total',jsonb_array_length(a1.questions),'answered',(select count(*) from jsonb_each(a1.answers)),'correct',(select count(*) from jsonb_each(a1.answers) e where (e.value->>'correct')::boolean)) order by a1.created_at desc) from (select * from private.bv_question_attempt where user_id=u and course_id=c order by created_at desc limit 30) a1),'[]'::jsonb);
 end if;
 aid:=(p->>'attempt_id')::uuid;
 select * into a from private.bv_question_attempt where id=aid and user_id=u and course_id=c for update;
 if not found then raise exception 'Tentativa não encontrada.' using errcode='42501'; end if;
 if coalesce((a.questions->0->>'expired')::boolean,false) or (a.questions->0->>'provider'='adq' and a.created_at<=now()-interval '24 hours') then raise exception 'O prazo de 24 horas terminou. O desempenho foi preservado.'; end if;
 if action='answer' then
  select v into q from jsonb_array_elements(a.questions) v where v->>'id'=p->>'question_id';
  if q is null then raise exception 'Questão não pertence à tentativa.';end if;
  if a.answers ? (q->>'id') then return (a.answers->(q->>'id'))-'key_url';end if;
  if a.finished_at is not null then raise exception 'Tentativa já finalizada.';end if;
  i:=(p->>'chosen_index')::int; if i is null or i<0 or i>=jsonb_array_length(q->'options') then raise exception 'Alternativa inválida';end if;
  result:=jsonb_build_object('chosen_index',i,'correct_index',(q->>'correct_index')::int,'correct',i=(q->>'correct_index')::int,'explanations',q->'explanations');
  update private.bv_question_attempt set answers=answers||jsonb_build_object(q->>'id',result) where id=aid;
  return result;
 elsif action='resume' then
 if a.finished_at is null and exists(select 1 from jsonb_array_elements(a.questions) v join private.bv_question_bank b on b.id::text=v->>'id' where b.slug like 'bv-ampliado-%' and not b.published) then raise exception 'Este treino pertence a uma versão anterior do banco. Inicie um novo treino no banco renovado. Suas respostas anteriores foram preservadas.';end if;
  if a.finished_at is null and exists(select 1 from jsonb_array_elements(a.questions) v where v->>'format'='Caderno oficial' or v->>'prompt' like '%Abra o caderno oficial%') then raise exception 'Este treino antigo usava caderno externo. Inicie um novo treino; seu histórico foi preservado.';end if;
  return jsonb_build_object('id',a.id,'mode',a.mode,'questions',(select jsonb_agg(private.bv_question_display_v2(v,coalesce((p->>'inline_stimulus')::boolean,false))) from jsonb_array_elements(a.questions) v),'answers',coalesce((select jsonb_object_agg(e.key,e.value-'key_url') from jsonb_each(a.answers) e),'{}'::jsonb),'finished',a.finished_at is not null);
 elsif action='finish' then
  if (select count(*) from jsonb_each(a.answers))<>jsonb_array_length(a.questions) then raise exception 'Responda todas as questões antes de finalizar.';end if;
  update private.bv_question_attempt set finished_at=coalesce(finished_at,now()) where id=aid;
  return jsonb_build_object('total',jsonb_array_length(a.questions),'correct',(select count(*) from jsonb_each(a.answers) e where (e.value->>'correct')::boolean),
    'by_topic',(select jsonb_agg(to_jsonb(s)) from (select v->>'topic' as topic,count(*) as total,count(*) filter(where (a.answers->(v->>'id')->>'correct')::boolean) as correct from jsonb_array_elements(a.questions) v group by 1) s),
    'questions',(select jsonb_agg(private.bv_question_display_v2(v,coalesce((p->>'inline_stimulus')::boolean,false),true)) from jsonb_array_elements(a.questions) v),'answers',coalesce((select jsonb_object_agg(e.key,e.value-'key_url') from jsonb_each(a.answers) e),'{}'::jsonb));
 end if;
 raise exception 'Ação inválida';
 end $function$
;
