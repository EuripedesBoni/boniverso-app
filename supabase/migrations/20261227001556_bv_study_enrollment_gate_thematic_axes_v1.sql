-- Explicit entitlement required, even for a free catalog course.
create function private.bv_study_entitled(u uuid,c uuid) returns boolean language sql stable set search_path='' as $$
 select exists(select 1 from public.courses co where co.id=c and co.published and co.deleted_at is null and (
  exists(select 1 from public.enrollments e where e.user_id=u and e.course_id=c and (e.valid_until is null or e.valid_until>now()))
  or (co.visibility<>'private' and co.required_plan is not null and exists(
    select 1 from public.subscriptions s join public.plans purchased on purchased.id=s.plan_id join public.plans required on required.id=co.required_plan
    where s.user_id=u and s.status='active' and s.valid_until>now() and (purchased.id=required.id or purchased.id='prime')))
  or (co.visibility<>'private' and co.is_free and exists(
   select 1 from public.classroom_memberships cm join public.classrooms cl on cl.id=cm.classroom_id
   where cm.user_id=u and cm.status='active' and cl.is_active and cl.deleted_at is null
   and (cl.paid_course_id=c or exists(select 1 from public.assignments a where a.course_id=c and a.classroom_id=cl.id and a.archived_at is null and a.published and (a.section_id is null or a.section_id=cm.section_id)))))
 ))
$$;
revoke all on function private.bv_study_entitled(uuid,uuid) from public,anon,authenticated;
create or replace function private.bv_study_course_allowed(c uuid) returns boolean language sql stable set search_path='' as $$
 select auth.uid() is not null and private.bv_account_access_allowed_v1() and not private.bv_my_course_only()
 and exists(select 1 from public.courses where id=c and deleted_at is null and published)
 and exists(select 1 from private.bv_question_release where course_id=c and enabled)
 and (case when private.current_staff_role() is not null then coalesce(private.bv_weekly_staff_scope(c),false) else private.bv_study_entitled(auth.uid(),c) end)
$$;
alter table private.bv_question_bank add column axis text not null default 'Técnica de escrita'
 check(axis in ('Técnica de escrita','Educação','Tecnologia e mídia','Meio ambiente','Saúde','Cidadania e direitos','Cultura e sociedade','Trabalho e economia'));
update private.bv_question_bank set axis=case
 when slug in ('bv-2026-001','bv-2026-003','bv-2026-011','bv-2026-020','bv-2026-024','verbena-carmo-2026-05') then 'Tecnologia e mídia'
 when slug='bv-2026-002' then 'Meio ambiente'
 when slug in ('bv-2026-006','bv-2026-012','bv-2026-018') then 'Educação'
 when slug in ('bv-2026-014','bv-2026-021') then 'Cidadania e direitos'
 when slug='bv-2026-017' then 'Cultura e sociedade' else axis end;

create or replace function private.bv_study_question_api(action text,p jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
#variable_conflict use_variable
 declare u uuid:=auth.uid(); c uuid; aid uuid; a private.bv_question_attempt%rowtype;
 q jsonb; item jsonb; i int; result jsonb; plan_id uuid; selected_month date; staff text;
 topic text; axis_filter text; board text; difficulty text; src text; yr int; lim int; mode text; draft_id uuid;
 begin
 if u is null or not private.bv_account_access_allowed_v1() or private.bv_my_course_only() then raise exception 'Acesso não disponível para esta conta.' using errcode='42501'; end if;
 staff:=private.current_staff_role();
 if action='catalog' then
  return jsonb_build_object('role',coalesce(staff,'student'),'courses',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'enabled',coalesce(r.enabled,false),'published',x.published) order by x.title)
  from public.courses x left join private.bv_question_release r on r.course_id=x.id
  where x.deleted_at is null and ((staff='admin') or (r.enabled and x.published and private.bv_study_course_allowed(x.id)))),'[]'::jsonb),
  'topics',(select jsonb_agg(distinct b.topic) from private.bv_question_bank b where b.published),
  'axes',(select jsonb_agg(distinct b.axis) from private.bv_question_bank b where b.published),
  'boards',(select jsonb_agg(distinct b.board) from private.bv_question_bank b where b.published),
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
  return coalesce((select jsonb_agg(to_jsonb(d) order by d.created_at desc) from (select * from private.bv_question_bank b where not b.published and (staff='admin' or b.created_by=u) order by b.created_at desc limit 100) d),'[]'::jsonb);
 elsif action='publish' then
  if staff is distinct from 'admin' then raise exception 'Acesso administrativo necessário.' using errcode='42501'; end if;
  update private.bv_question_bank set published=true where id=(p->>'id')::uuid and not published;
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
  mode:=coalesce(p->>'mode','treino'); topic:=nullif(p->>'topic','');axis_filter:=nullif(p->>'axis','');board:=nullif(p->>'board','');difficulty:=nullif(p->>'difficulty','');src:=nullif(p->>'origin','');yr:=nullif(p->>'year','')::int;lim:=least(30,greatest(1,coalesce((p->>'count')::int,10)));
  if mode not in ('treino','simulado','erros') then raise exception 'Modo inválido';end if;
  if (select count(*) from private.bv_question_attempt where user_id=u and created_at>now()-interval '24 hours')>=60 then raise exception 'Limite diário de quizzes atingido.';end if;
  select jsonb_agg(to_jsonb(b)) into result from (
   select b.id,b.topic,b.axis,b.difficulty,b.board,b.exam_year,b.origin,b.prompt,b.options,b.correct_index,b.explanations,b.source_url,b.key_url
   from private.bv_question_bank b where b.published
    and (topic is null or b.topic=topic) and (axis_filter is null or b.axis=axis_filter) and (board is null or b.board=board)
    and (difficulty is null or b.difficulty=difficulty) and (src is null or b.origin=src) and (yr is null or b.exam_year=yr)
    and (mode<>'erros' or exists(select 1 from private.bv_question_attempt prior where prior.user_id=u and prior.course_id=c and prior.answers ? b.id::text and (prior.answers->b.id::text->>'correct')::boolean=false))
   order by random() limit lim
  ) b;
  if result is null then return jsonb_build_object('empty',true); end if;
  insert into private.bv_question_attempt(user_id,course_id,mode,questions) values(u,c,mode,result) returning id into aid;
  return jsonb_build_object('id',aid,'questions',(select jsonb_agg(v-'correct_index'-'explanations'-'key_url') from jsonb_array_elements(result) v));
 elsif action='history' then
  return coalesce((select jsonb_agg(jsonb_build_object('id',a1.id,'mode',a1.mode,'date',a1.created_at,'finished',a1.finished_at is not null,'total',jsonb_array_length(a1.questions),'answered',(select count(*) from jsonb_each(a1.answers)),'correct',(select count(*) from jsonb_each(a1.answers) e where (e.value->>'correct')::boolean)) order by a1.created_at desc) from (select * from private.bv_question_attempt where user_id=u and course_id=c order by created_at desc limit 30) a1),'[]'::jsonb);
 end if;
 aid:=(p->>'attempt_id')::uuid;
 select * into a from private.bv_question_attempt where id=aid and user_id=u and course_id=c for update;
 if not found then raise exception 'Tentativa não encontrada.' using errcode='42501'; end if;
 if action='answer' then
  select v into q from jsonb_array_elements(a.questions) v where v->>'id'=p->>'question_id';
  if q is null then raise exception 'Questão não pertence à tentativa.';end if;
  if a.answers ? (q->>'id') then return a.answers->(q->>'id');end if;
  if a.finished_at is not null then raise exception 'Tentativa já finalizada.';end if;
  i:=(p->>'chosen_index')::int; if i is null or i<0 or i>=jsonb_array_length(q->'options') then raise exception 'Alternativa inválida';end if;
  result:=jsonb_build_object('chosen_index',i,'correct_index',(q->>'correct_index')::int,'correct',i=(q->>'correct_index')::int,'explanations',q->'explanations','key_url',q->'key_url');
  update private.bv_question_attempt set answers=answers||jsonb_build_object(q->>'id',result) where id=aid;
  return result;
 elsif action='resume' then
  return jsonb_build_object('id',a.id,'mode',a.mode,'questions',(select jsonb_agg(v-'correct_index'-'explanations'-'key_url') from jsonb_array_elements(a.questions) v),'answers',a.answers,'finished',a.finished_at is not null);
 elsif action='finish' then
  if (select count(*) from jsonb_each(a.answers))<>jsonb_array_length(a.questions) then raise exception 'Responda todas as questões antes de finalizar.';end if;
  update private.bv_question_attempt set finished_at=coalesce(finished_at,now()) where id=aid;
  return jsonb_build_object('total',jsonb_array_length(a.questions),'correct',(select count(*) from jsonb_each(a.answers) e where (e.value->>'correct')::boolean),
    'by_topic',(select jsonb_agg(to_jsonb(s)) from (select v->>'topic' as topic,count(*) as total,count(*) filter(where (a.answers->(v->>'id')->>'correct')::boolean) as correct from jsonb_array_elements(a.questions) v group by 1) s),
    'questions',a.questions,'answers',a.answers);
 end if;
 raise exception 'Ação inválida';
 end $$;

create or replace function private.bv_student_ai_commit(r uuid,u uuid,c uuid,items jsonb) returns jsonb language plpgsql set search_path='' as $$
 declare expected int; q jsonb; questions jsonb='[]'; aid uuid;
 begin
 if not private.bv_study_entitled(u,c) or not exists(select 1 from private.bv_question_release where course_id=c and enabled) or exists(select 1 from private.bv_student_account_control_v1 where user_id=u and status in ('blocked','deleted')) or exists(select 1 from private.bv_course_only_accounts where user_id=u) then raise exception 'Acesso ao curso expirou.';end if;
 select question_count into expected from private.bv_question_ai_usage where id=r and user_id=u and course_id=c and not consumed and created_at>now()-interval '15 minutes' for update;
 if expected is null or jsonb_typeof(items) is distinct from 'array' or jsonb_array_length(items)<>expected then raise exception 'Reserva inválida ou expirada.'; end if;
 for q in select value from jsonb_array_elements(items) loop
  if length(trim(q->>'prompt')) not between 15 and 2500 or q->>'topic' not in ('Norma-padrão','Interpretação do tema','Tese e estrutura','Coesão e coerência','Argumentação e repertório','Proposta de intervenção','Gêneros textuais')
   or q->>'difficulty' not in ('Básico','Intermediário','Avançado')
   or jsonb_typeof(q->'options') is distinct from 'array' or jsonb_array_length(q->'options')<>4
   or jsonb_typeof(q->'explanations') is distinct from 'array' or jsonb_array_length(q->'explanations')<>4
   or (q->>'correct_index')::int not between 0 and 3
   or exists(select 1 from jsonb_array_elements(q->'options') v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 1 and 900)
   or exists(select 1 from jsonb_array_elements(q->'explanations') v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 8 and 1000)
   or (select count(distinct lower(trim(v#>>'{}'))) from jsonb_array_elements(q->'options') v)<>4
   or q->>'prompt' is null or q->>'topic' is null or q->>'difficulty' is null or q->>'correct_index' is null then raise exception 'Questão inválida.';end if;
  questions:=questions||jsonb_build_array(jsonb_build_object('id',gen_random_uuid(),'topic',q->>'topic','axis',coalesce(q->>'axis','Técnica de escrita'),'difficulty',q->>'difficulty','board','Luna','exam_year',extract(year from now() at time zone 'America/Sao_Paulo')::int,'origin','Luna','prompt',q->>'prompt','options',q->'options','correct_index',(q->>'correct_index')::int,'explanations',q->'explanations','source_url',null,'key_url',null));
 end loop;
 update private.bv_question_ai_usage set consumed=true where id=r;
 insert into private.bv_question_attempt(user_id,course_id,mode,questions) values(u,c,'treino',questions) returning id into aid;
 return jsonb_build_object('id',aid,'questions',(select jsonb_agg(v-'correct_index'-'explanations'-'key_url') from jsonb_array_elements(questions) v));
 end $$;
insert into private.bv_question_bank(slug,topic,axis,difficulty,board,exam_year,origin,prompt,options,correct_index,explanations,published) values
('bv-axis-saude-01','Interpretação do tema','Saúde','Intermediário','BoniVerso',2026,'Autoral',
'Tema: desafios para promover a saúde mental no ambiente escolar. Qual recorte é mais adequado?',
'["A história dos hospitais.","A criação de espaços de escuta e o enfrentamento do estigma entre estudantes.","A fabricação de equipamentos esportivos.","As características geográficas dos municípios."]',1,
'["O assunto não responde ao ambiente escolar nem à saúde mental.","Delimita ações e barreiras relevantes no recorte solicitado.","A questão desloca o tema para a produção industrial.","Não estabelece relação com o problema."]',true),
('bv-axis-saude-02','Argumentação e repertório','Saúde','Intermediário','BoniVerso',2026,'Autoral',
'Qual argumento trata de modo fundamentado a desigualdade no acesso à saúde?',
'["A distância dos serviços e a falta de transporte podem dificultar o atendimento de moradores de áreas isoladas.","Quem não procura atendimento não se importa com a saúde.","Todas as doenças possuem uma única causa.","O assunto não precisa de explicação."]',0,
'["Identifica obstáculos concretos e uma relação pertinente à desigualdade.","Atribui culpa individual sem considerar barreiras estruturais.","É generalização indevida.","Recusa o desenvolvimento argumentativo."]',true),
('bv-axis-trabalho-01','Tese e estrutura','Trabalho e economia','Intermediário','BoniVerso',2026,'Autoral',
'Tema: desafios da qualificação profissional diante da automação. Qual tese orienta melhor uma dissertação?',
'["O futuro está chegando.","A automação é um termo muito conhecido.","A formação continuada e políticas de acesso à capacitação podem reduzir desigualdades nas transições profissionais.","Todos os empregos acabarão."]',2,
'["É genérica e não apresenta posicionamento.","Apenas contextualiza uma palavra.","Apresenta uma posição delimitada que permite o desenvolvimento de argumentos.","Predição absoluta sem sustentação."]',true),
('bv-axis-ambiente-01','Argumentação e repertório','Meio ambiente','Intermediário','BoniVerso',2026,'Autoral',
'Qual argumento explica uma barreira para a separação de resíduos sólidos em centros urbanos?',
'["Todo resíduo é idêntico.","A coleta seletiva depende exclusivamente de boa vontade individual.","A gestão de resíduos não tem relação com infraestrutura.","A ausência de pontos de entrega e informação acessível pode dificultar a adesão dos moradores."]',3,
'["Desconsidera diferenças entre materiais.","Reduz uma questão coletiva ao comportamento individual.","Nega uma relação relevante sem fundamento.","Explica como oferta de serviços e informação influenciam a adesão."]',true),
('bv-axis-cultura-01','Interpretação do tema','Cultura e sociedade','Intermediário','BoniVerso',2026,'Autoral',
'Tema: preservação das manifestações culturais locais. Qual desenvolvimento permanece no tema?',
'["A formação de arquivos comunitários e o financiamento de iniciativas culturais ajudam a transmitir saberes entre gerações.","A comparação de diferentes modelos de automóveis.","A importância da alimentação para atletas.","A evolução genérica das taxas de juros."]',0,
'["Relaciona memória, políticas culturais e transmissão de saberes.","Não discute patrimônio cultural.","Não apresenta vínculo com o recorte.","Muda o eixo para economia sem articulação."]',true),
('bv-axis-cidadania-01','Proposta de intervenção','Cidadania e direitos','Intermediário','BoniVerso',2026,'Autoral',
'Em uma redação ENEM sobre acessibilidade urbana, qual intervenção é mais específica?',
'["A sociedade deve pensar melhor.","A prefeitura deve mapear obstáculos nas rotas de pedestres e executar adaptações com consulta a pessoas com deficiência para ampliar a autonomia de deslocamento.","É preciso impedir que pessoas com deficiência circulem.","A cidade deveria ser perfeita."]',1,
'["Não define medidas concretas.","Especifica agente, ação, meios e finalidade, respeitando direitos.","A medida viola direitos e reforça a exclusão.","É uma aspiração sem execução definida."]',true)
on conflict(slug) do nothing;
