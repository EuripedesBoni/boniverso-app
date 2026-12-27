create or replace function private.bv_weekly_api(action text,p jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
 #variable_conflict use_variable
 declare u uuid:=auth.uid(); c uuid; sid uuid; aid uuid;
 s private.bv_weekly_sim%rowtype; a private.bv_weekly_sim_attempt%rowtype;
 q jsonb; questions jsonb='[]'; dt date; idx int; n int; staff boolean; result jsonb;
 begin
 if u is null or not private.bv_account_access_allowed_v1() or private.bv_my_course_only() then raise exception 'Acesso indisponível.' using errcode='42501';end if;
 c:=(p->>'course_id')::uuid;staff:=coalesce(private.bv_weekly_staff_scope(c),false);
 if action='manage_list' then
  if not staff then raise exception 'Acesso docente ao curso necessário.' using errcode='42501';end if;
  return coalesce((select jsonb_agg(to_jsonb(x) order by x.sunday desc) from (select id,title,sunday,approved_at,questions,exists(select 1 from private.bv_weekly_sim_attempt a where a.sim_id=sv.id) as has_attempts,(sunday::timestamp at time zone 'America/Sao_Paulo'>now()) as future_release from private.bv_weekly_sim sv where course_id=c order by sunday desc limit 20) x),'[]'::jsonb);
 elsif action='save' then
  if not staff then raise exception 'Acesso docente ao curso necessário.' using errcode='42501';end if;
  dt:=(p->>'sunday')::date;
  if dt is null or extract(dow from dt)<>0 or dt<(now() at time zone 'America/Sao_Paulo')::date then raise exception 'Escolha um domingo futuro ou de hoje.';end if;
  if length(trim(p->>'title')) not between 3 and 160 or p->>'title' is null or jsonb_typeof(p->'questions') is distinct from 'array' or jsonb_array_length(p->'questions') not between 1 and 30 then raise exception 'Preencha título e questões.';end if;
  for q in select value from jsonb_array_elements(p->'questions') loop
   if q->>'prompt' is null or length(trim(q->>'prompt')) not between 15 and 2500 or q->>'topic' is null or length(trim(q->>'topic')) not between 2 and 100
    or jsonb_typeof(q->'options') is distinct from 'array' or jsonb_array_length(q->'options') not between 4 and 5
    or jsonb_typeof(q->'explanations') is distinct from 'array' or jsonb_array_length(q->'explanations')<>jsonb_array_length(q->'options')
    or q->>'correct_index' is null or (q->>'correct_index')::int not between 0 and jsonb_array_length(q->'options')-1
    or exists(select 1 from jsonb_array_elements(q->'options') v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 1 and 900)
    or exists(select 1 from jsonb_array_elements(q->'explanations') v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 8 and 1000)
    or (select count(distinct lower(trim(v#>>'{}'))) from jsonb_array_elements(q->'options') v)<>jsonb_array_length(q->'options')
    then raise exception 'Questão inválida: revise enunciado, gabarito e justificativas.';end if;
   questions:=questions||jsonb_build_array(jsonb_build_object('id',gen_random_uuid(),'topic',trim(q->>'topic'),'prompt',trim(q->>'prompt'),'options',q->'options','correct_index',(q->>'correct_index')::int,'explanations',q->'explanations','origin',case when q->>'origin'='Luna' then 'Luna revisada' else 'Autoral' end));
  end loop;
  insert into private.bv_weekly_sim(course_id,sunday,title,questions,created_by) values(c,dt,trim(p->>'title'),questions,u)
   on conflict(course_id,sunday) do update set title=excluded.title,questions=excluded.questions
   where private.bv_weekly_sim.approved_at is null returning id into sid;
  if sid is null then raise exception 'Simulado já aprovado: não é permitido substituir.';end if;
  return jsonb_build_object('id',sid);
 elsif action='approve' then
  if not staff then raise exception 'Acesso docente ao curso necessário.' using errcode='42501';end if;
  update private.bv_weekly_sim set approved_at=now(),approved_by=u where id=(p->>'id')::uuid and course_id=c and approved_at is null and sunday>=(now() at time zone 'America/Sao_Paulo')::date returning * into s;
  if not found then raise exception 'Rascunho indisponível ou domingo já passou.';end if;
  return jsonb_build_object('ok',true,'release_at',s.sunday::timestamp at time zone 'America/Sao_Paulo');
 elsif action in ('unapprove','delete_draft') then
  if not staff then raise exception 'Acesso docente ao curso necessário.' using errcode='42501';end if;
  select * into s from private.bv_weekly_sim where id=(p->>'id')::uuid and course_id=c for update;
  if not found then raise exception 'Simulado indisponível';end if;
  if exists(select 1 from private.bv_weekly_sim_attempt where sim_id=s.id) then raise exception 'Simulado com tentativa registrada: o histórico deve ser preservado.';end if;
  if action='unapprove' then
   if s.approved_at is null or s.sunday::timestamp at time zone 'America/Sao_Paulo'<=now() then raise exception 'Só é possível cancelar uma publicação futura.';end if;
   update private.bv_weekly_sim set approved_at=null,approved_by=null where id=s.id;
  else
   if s.approved_at is not null then raise exception 'Cancele o agendamento antes de excluir.';end if;
   delete from private.bv_weekly_sim where id=s.id;
  end if;
  return jsonb_build_object('ok',true);
 elsif action='grades' then
  if not staff then raise exception 'Acesso docente ao curso necessário.' using errcode='42501';end if;
  select * into s from private.bv_weekly_sim where id=(p->>'id')::uuid and course_id=c;
  if not found then raise exception 'Simulado indisponível';end if;
  return coalesce((select jsonb_agg(jsonb_build_object('student',coalesce(pr.full_name,pr.display_name,'Aluno'),'score',a1.score,'correct',a1.correct_count,'total',jsonb_array_length(s.questions),'finished_at',a1.finished_at) order by coalesce(pr.full_name,pr.display_name)) from private.bv_weekly_sim_attempt a1 left join public.profiles pr on pr.id=a1.user_id
   where a1.sim_id=s.id and a1.finished_at is not null and (private.current_staff_role()='admin' or exists(select 1 from public.classroom_memberships m join public.assignments asg on asg.classroom_id=m.classroom_id and asg.course_id=c where m.user_id=a1.user_id and m.status='active' and private.bv_staff_classroom_scope_v1(m.classroom_id)))),'[]'::jsonb);
 end if;
 if not private.bv_study_course_allowed(c) or private.current_staff_role() is not null then raise exception 'Acesso de aluno ao curso necessário.' using errcode='42501';end if;
 if action='list' then
  return coalesce((select jsonb_agg(jsonb_build_object('id',v.id,'title',v.title,'sunday',v.sunday,'available',v.sunday::timestamp at time zone 'America/Sao_Paulo'<=now(),'total',jsonb_array_length(v.questions),'attempt_id',a1.id,'finished',a1.finished_at is not null,'score',a1.score,'deadline',a1.deadline) order by v.sunday desc)
   from private.bv_weekly_sim v left join private.bv_weekly_sim_attempt a1 on a1.sim_id=v.id and a1.user_id=u where v.course_id=c and v.approved_at is not null and (v.sunday >= (now() at time zone 'America/Sao_Paulo')::date-90 or a1.id is not null)),'[]'::jsonb);
 end if;
 sid:=(p->>'id')::uuid;select * into s from private.bv_weekly_sim where id=sid and course_id=c and approved_at is not null and sunday::timestamp at time zone 'America/Sao_Paulo'<=now();
 if not found then raise exception 'Simulado ainda não liberado.' using errcode='42501';end if;
 if action='start' then
  -- A released sim stays startable during its Sunday-to-Saturday window. Existing attempts resume even later.
  select * into a from private.bv_weekly_sim_attempt where sim_id=s.id and user_id=u;
  if not found then
   if (now() at time zone 'America/Sao_Paulo')::date>=s.sunday+7 then raise exception 'Prazo de início do simulado encerrado.';end if;
   insert into private.bv_weekly_sim_attempt(sim_id,user_id,deadline) values(s.id,u,now()+interval '1 hour') on conflict(sim_id,user_id) do nothing;
  end if;
 end if;
 select * into a from private.bv_weekly_sim_attempt where sim_id=s.id and user_id=u for update;
 if not found then raise exception 'Inicie a avaliação.';end if;
 if a.finished_at is null and a.deadline<=now() then a:=private.bv_weekly_grade(a.id);end if;
 if action='answer' and a.finished_at is null then
  select v into q from jsonb_array_elements(s.questions) v where v->>'id'=p->>'question_id';
  idx:=(p->>'chosen_index')::int;
  if q is null or idx is null or idx<0 or idx>=jsonb_array_length(q->'options') then raise exception 'Alternativa inválida.';end if;
  update private.bv_weekly_sim_attempt set answers=answers||jsonb_build_object(q->>'id',idx) where id=a.id returning * into a;
 elsif action='finish' and a.finished_at is null then a:=private.bv_weekly_grade(a.id);
 elsif action not in ('start','resume','answer','finish') then raise exception 'Ação inválida';end if;
 return jsonb_build_object('id',s.id,'title',s.title,'deadline',a.deadline,'server_now',clock_timestamp(),'answers',a.answers,'finished',a.finished_at is not null,'score',a.score,'correct',a.correct_count,
  'questions',case when a.finished_at is null then (select jsonb_agg(v-'correct_index'-'explanations') from jsonb_array_elements(s.questions) v) else s.questions end);
 end $$;
