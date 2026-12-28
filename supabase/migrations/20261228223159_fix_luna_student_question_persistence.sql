alter table private.bv_question_ai_usage add column if not exists attempt_id uuid references private.bv_question_attempt(id) on delete set null;
alter table private.bv_question_ai_usage drop constraint bv_question_ai_usage_question_count_check;
alter table private.bv_question_ai_usage add constraint bv_question_ai_usage_question_count_check check (question_count between 1 and 10);
CREATE OR REPLACE FUNCTION private.bv_student_ai_commit(r uuid, u uuid, c uuid, items jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER
 SET search_path TO ''
AS $function$
 declare expected int; q jsonb; questions jsonb='[]'; aid uuid; already boolean;
 begin
 if not private.bv_study_entitled(u,c) or not exists(select 1 from private.bv_question_release where course_id=c and enabled) or exists(select 1 from private.bv_student_account_control_v1 where user_id=u and status in ('blocked','deleted')) or exists(select 1 from private.bv_course_only_accounts where user_id=u) then raise exception 'Acesso ao curso expirou.';end if;
 select question_count,consumed,attempt_id into expected,already,aid from private.bv_question_ai_usage where id=r and user_id=u and course_id=c and created_at>now()-interval '15 minutes' for update;
 if already and aid is not null then
  select a.questions into questions from private.bv_question_attempt a where a.id=aid and a.user_id=u and a.course_id=c and a.questions->0->>'origin'='Luna';
  if questions is null then raise exception 'Treino não encontrado.';end if;
  return jsonb_build_object('id',aid,'questions',(select jsonb_agg(v-'correct_index'-'explanations'-'key_url' order by n) from jsonb_array_elements(questions) with ordinality t(v,n)));
 end if;
 if already then raise exception 'Reserva já utilizada.';end if;
 if expected is null or jsonb_typeof(items) is distinct from 'array' or jsonb_array_length(items)<>expected then raise exception 'Reserva inválida ou expirada.'; end if;
 for q in select value from jsonb_array_elements(items) loop
  if length(trim(q->>'prompt')) not between 15 and 2500 or q->>'topic' not in ('Norma-padrão','Interpretação do tema','Tese e estrutura','Coesão e coerência','Argumentação e repertório','Proposta de intervenção','Gêneros textuais','Interpretação e compreensão textual','Gêneros e tipologias textuais','Semântica e intertextualidade','Variação linguística e funções da linguagem','Gramática aplicada ao texto','Literatura')
   or q->>'difficulty' not in ('Básico','Intermediário','Avançado')
   or jsonb_typeof(q->'options') is distinct from 'array' or jsonb_array_length(q->'options')<>4
   or jsonb_typeof(q->'explanations') is distinct from 'array' or jsonb_array_length(q->'explanations')<>4
   or (q->>'correct_index')::int not between 0 and 3
   or exists(select 1 from jsonb_array_elements(q->'options') v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 1 and 900)
   or exists(select 1 from jsonb_array_elements(q->'explanations') v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 8 and 1000)
   or (select count(distinct lower(trim(v#>>'{}'))) from jsonb_array_elements(q->'options') v)<>4
   or q->>'prompt' is null or q->>'topic' is null or q->>'difficulty' is null or q->>'correct_index' is null then raise exception 'Questão inválida.';end if;
  questions:=questions||jsonb_build_array(jsonb_build_object('id',gen_random_uuid(),'topic',q->>'topic','axis',coalesce(q->>'axis','Técnica de escrita'),'format','Questão contextualizada','difficulty',q->>'difficulty','board','Luna','exam_year',extract(year from now() at time zone 'America/Sao_Paulo')::int,'origin','Luna','prompt',q->>'prompt','options',q->'options','correct_index',(q->>'correct_index')::int,'explanations',q->'explanations','source_url',null,'key_url',null));
 end loop;
 insert into private.bv_question_attempt(user_id,course_id,mode,questions) values(u,c,'treino',questions) returning id into aid;
 update private.bv_question_ai_usage set consumed=true,attempt_id=aid where id=r;
 return jsonb_build_object('id',aid,'questions',(select jsonb_agg(v-'correct_index'-'explanations'-'key_url') from jsonb_array_elements(questions) v));
 end $function$
;
revoke all on function private.bv_student_ai_commit(uuid,uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function private.bv_student_ai_commit(uuid,uuid,uuid,jsonb) to service_role;
revoke all on function public.bv_student_ai_commit_v1(uuid,uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.bv_student_ai_commit_v1(uuid,uuid,uuid,jsonb) to service_role;
CREATE OR REPLACE FUNCTION private.bv_student_ai_reserve(c uuid, n integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
 declare u uuid:=auth.uid(); used int; rid uuid; week_start timestamptz;
 begin
 if not private.bv_study_course_allowed(c) or private.current_staff_role() is not null then raise exception 'Acesso de aluno necessário.' using errcode='42501';end if;
 if n is null or n<1 or n>10 then raise exception 'Solicite de 1 a 10 questões por vez.';end if;
 week_start:=date_trunc('week',now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo';
 perform pg_advisory_xact_lock(hashtextextended(u::text,20261226));
 select coalesce(sum(question_count),0) into used from private.bv_question_ai_usage where user_id=u and course_id is not null and created_at>=week_start;
 if used+n>10 then raise exception 'Limite semanal de 10 questões atingido. Restam % questões.',greatest(0,10-used);end if;
 insert into private.bv_question_ai_usage(user_id,course_id,question_count) values(u,c,n) returning id into rid;
 return jsonb_build_object('reservation',rid,'remaining',10-used-n);
 end $function$
;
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
 if u is null or not private.bv_account_access_allowed_v1() or private.bv_my_course_only() then raise exception 'Acesso não disponível para esta conta.' using errcode='42501'; end if;
 staff:=private.current_staff_role();
 if action='catalog' then
  return jsonb_build_object('role',coalesce(staff,'student'),'courses',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'enabled',coalesce(r.enabled,false),'published',x.published) order by x.title)
  from public.courses x left join private.bv_question_release r on r.course_id=x.id
  where x.deleted_at is null and ((staff='admin') or (r.enabled and x.published and private.bv_study_course_allowed(x.id)))),'[]'::jsonb),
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
 if not private.bv_study_course_allowed(c) then raise exception 'Curso não liberado ou matrícula sem acesso.' using errcode='42501'; end if;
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