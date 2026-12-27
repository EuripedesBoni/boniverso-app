-- BoniVerso: isolated monthly plans and server-graded question bank.
-- Existing essays, grades, subscriptions and learning resources are read-only inputs.
create table private.bv_monthly_plan (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 course_id uuid not null references public.courses(id) on delete cascade, month date not null,
 evidence_count int not null, diagnostic jsonb not null, tasks jsonb not null,
 completed text[] not null default '{}', created_at timestamptz not null default now(),
 unique(user_id,course_id,month)
);
create table private.bv_question_release (
 course_id uuid primary key references public.courses(id) on delete cascade,
 enabled boolean not null default true
);
create table private.bv_question_bank (
 id uuid primary key default gen_random_uuid(), slug text unique not null, topic text not null,
 difficulty text not null check(difficulty in ('Básico','Intermediário','Avançado')),
 board text not null, exam_year int not null check(exam_year between 2000 and 2100),
 origin text not null check(origin in ('Autoral','Oficial','Luna')), prompt text not null,
 options jsonb not null check(jsonb_typeof(options)='array' and jsonb_array_length(options) between 4 and 5),
 correct_index int not null check(correct_index>=0 and correct_index<jsonb_array_length(options)),
 explanations jsonb not null check(jsonb_typeof(explanations)='array' and jsonb_array_length(explanations)=jsonb_array_length(options)),
 source_url text, key_url text, published boolean not null default false,
 created_by uuid references auth.users(id) on delete set null, created_at timestamptz not null default now()
);
create table private.bv_question_attempt (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 course_id uuid not null references public.courses(id) on delete cascade, mode text not null check(mode in ('treino','simulado','erros')),
 questions jsonb not null, answers jsonb not null default '{}', created_at timestamptz not null default now(), finished_at timestamptz
);
create index bv_question_attempt_user_course_idx on private.bv_question_attempt(user_id,course_id,created_at desc);
create table private.bv_question_ai_usage (
 id uuid primary key default gen_random_uuid(), user_id uuid not null references auth.users(id) on delete cascade,
 created_at timestamptz not null default now()
);
alter table private.bv_monthly_plan enable row level security;
alter table private.bv_question_release enable row level security;
alter table private.bv_question_bank enable row level security;
alter table private.bv_question_attempt enable row level security;
alter table private.bv_question_ai_usage enable row level security;
revoke all on private.bv_monthly_plan,private.bv_question_release,private.bv_question_bank,private.bv_question_attempt,private.bv_question_ai_usage from public,anon,authenticated;
insert into private.bv_question_release(course_id) select id from public.courses where deleted_at is null and (category='Redação' or title ilike '%Aparecida de Goiânia%') on conflict do nothing;

create function private.bv_study_month() returns date language sql stable set search_path='' as $$select date_trunc('month',now() at time zone 'America/Sao_Paulo')::date$$;
create function private.bv_study_course_allowed(c uuid) returns boolean language sql stable set search_path='' as $$
 select auth.uid() is not null and private.bv_account_access_allowed_v1()
 and not private.bv_my_course_only()
 and exists(select 1 from public.courses where id=c and deleted_at is null and published)
 and private.has_course_access(c)
 and exists(select 1 from private.bv_question_release where course_id=c and enabled)
$$;
-- Normalize only known scales; unknown/invalid criteria never invent a diagnosis.
create function private.bv_study_diagnostic(u uuid,c uuid,m date) returns jsonb language sql stable set search_path='' as $$
 with graded as (
 select s.id,s.competencies,s.graded_at
 from public.submissions s join public.assignments a on a.id=s.assignment_id
 where s.user_id=u and a.course_id=c and s.status='graded' and s.archived_at is null and a.archived_at is null
 and s.graded_at >= (m - interval '3 months')::timestamp at time zone 'America/Sao_Paulo'
 and s.graded_at < least(now(),(m+interval '1 month')::timestamp at time zone 'America/Sao_Paulo')
 and a.writing_genre='dissertacao' and jsonb_typeof(s.competencies)='object'
 ), criteria as (
 select g.id,g.graded_at,g.competencies->>'_zero_reason' zero_reason, x.topic,x.max_points,g.competencies->x.key->'score' val
 from graded g cross join lateral (
 select * from (values
 ('c1','Norma-padrão',20),('c2','Tese e estrutura',20),('c3','Coesão e coerência',20),('c4','Interpretação do tema',40)
 ) v(key,topic,max_points) where g.competencies->>'_rubric'='verbena-aparecida-01-2026'
 union all select * from (values
 ('c1','Norma-padrão',200),('c2','Interpretação do tema',200),('c3','Argumentação e repertório',200),('c4','Coesão e coerência',200),('c5','Proposta de intervenção',200)
 ) v(key,topic,max_points) where g.competencies->>'_rubric' is null and g.competencies ? 'c5'
 ) x
 ), normalized as (
 select id,graded_at,topic, (val::text::numeric)*100/max_points pct
 from criteria where jsonb_typeof(val)='number' and val::text::numeric between 0 and max_points and coalesce(zero_reason,'')=''
 union all
 select distinct id,graded_at,'Interpretação do tema',0::numeric from criteria where zero_reason='fuga_tema'
 ), summary as (
 select topic,round(avg(pct))::int baseline,count(distinct id)::int samples from normalized group by topic
 ), ranked as (
 select topic,baseline,least(100,baseline+10) target,samples from summary order by baseline,topic limit 2
 )
 select jsonb_build_object('evidence_count',(select count(distinct id) from normalized),
 'priorities',coalesce((select jsonb_agg(to_jsonb(r) order by baseline,topic) from ranked r),'[]'::jsonb),
 'zero_flags',coalesce((select jsonb_agg(distinct competencies->>'_zero_reason') from graded where nullif(competencies->>'_zero_reason','') is not null),'[]'::jsonb))
$$;
create function private.bv_make_monthly_plan(u uuid,c uuid,m date) returns uuid language plpgsql set search_path='' as $$
 declare pid uuid; d jsonb; p jsonb; tasklist jsonb='[]'; topic text; idx int=0; n int;
 begin
 select id into pid from private.bv_monthly_plan where user_id=u and course_id=c and month=m;
 if pid is not null then return pid; end if;
 d:=private.bv_study_diagnostic(u,c,m); n:=(d->>'evidence_count')::int;
 for p in select value from jsonb_array_elements(d->'priorities') loop
  idx:=idx+1; topic:=p->>'topic';
  tasklist:=tasklist||jsonb_build_array(
   jsonb_build_object('id','p'||idx||'a','week',1,'topic',topic,'title','Releia a correção e anote 3 pontos de melhoria em '||topic,'goal','3 registros'),
   jsonb_build_object('id','p'||idx||'b','week',2,'topic',topic,'title','Resolva questões de '||topic||' e revise os erros','goal','5 questões'),
   jsonb_build_object('id','p'||idx||'c','week',3,'topic',topic,'title','Reescreva o trecho que mais precisa melhorar em '||topic,'goal','1 reescrita'));
 end loop;
 if idx=0 then
  tasklist:=jsonb_build_array(jsonb_build_object('id','diag','week',1,'topic','Interpretação do tema','title','Faça uma redação diagnóstica e aguarde a correção do professor','goal','1 redação'),
   jsonb_build_object('id','base','week',2,'topic','Tese e estrutura','title','Treine a identificação de tese e o planejamento de parágrafos','goal','5 questões'));
 end if;
 if jsonb_array_length(d->'zero_flags')>0 then tasklist:=tasklist||jsonb_build_array(jsonb_build_object('id','zero','week',1,'topic','Interpretação do tema','title','Reveja com o professor o motivo de zeramento e as orientações específicas da prova','goal','1 revisão')); end if;
 tasklist:=tasklist||jsonb_build_array(jsonb_build_object('id','essay','week',4,'topic','Redação','title','Produza uma nova redação aplicando os pontos revisados','goal','1 redação'),jsonb_build_object('id','review','week',4,'topic','Redação','title','Compare a devolutiva com o objetivo do mês e registre o que ainda precisa de prática','goal','1 autoavaliação'));
 insert into private.bv_monthly_plan(user_id,course_id,month,evidence_count,diagnostic,tasks) values(u,c,m,n,d,tasklist) on conflict(user_id,course_id,month) do nothing returning id into pid;
 if pid is null then select id into pid from private.bv_monthly_plan where user_id=u and course_id=c and month=m; end if;
 return pid;
 end $$;
-- Monthly job only uses already-existing students with validated correction history.
create function private.bv_refresh_monthly_plans() returns int language plpgsql set search_path='' as $$
 declare r record; n int=0; m date:=private.bv_study_month();
 begin
 for r in
  select distinct s.user_id,a.course_id from public.submissions s join public.assignments a on a.id=s.assignment_id
  join private.bv_question_release release on release.course_id=a.course_id and release.enabled
  join public.courses c on c.id=a.course_id and c.deleted_at is null and c.published
  where s.status='graded' and s.archived_at is null and a.archived_at is null
  and s.graded_at >= (m-interval '3 months')::timestamp at time zone 'America/Sao_Paulo'
  and exists(select 1 from public.enrollments e where e.user_id=s.user_id and e.course_id=a.course_id and (e.valid_until is null or e.valid_until>now()))
  and not exists(select 1 from private.bv_course_only_accounts restricted where restricted.user_id=s.user_id)
 loop
  perform private.bv_make_monthly_plan(r.user_id,r.course_id,m); n:=n+1;
 end loop; return n;
 end $$;

create function private.bv_study_question_api(action text,p jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
#variable_conflict use_variable
 declare u uuid:=auth.uid(); c uuid; aid uuid; a private.bv_question_attempt%rowtype;
 q jsonb; item jsonb; i int; result jsonb; plan_id uuid; selected_month date; staff text;
 topic text; board text; difficulty text; src text; yr int; lim int; mode text; draft_id uuid;
 begin
 if u is null or not private.bv_account_access_allowed_v1() or private.bv_my_course_only() then raise exception 'Acesso não disponível para esta conta.' using errcode='42501'; end if;
 staff:=private.current_staff_role();
 if action='catalog' then
  return jsonb_build_object('role',coalesce(staff,'student'),'courses',coalesce((select jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'enabled',coalesce(r.enabled,false),'published',x.published) order by x.title)
  from public.courses x left join private.bv_question_release r on r.course_id=x.id
  where x.deleted_at is null and ((staff='admin') or (r.enabled and x.published and private.has_course_access(x.id)))),'[]'::jsonb),
  'topics',(select jsonb_agg(distinct b.topic) from private.bv_question_bank b where b.published),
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
  insert into private.bv_question_bank(slug,topic,difficulty,board,exam_year,origin,prompt,options,correct_index,explanations,created_by)
  values(gen_random_uuid()::text,trim(p->>'topic'),p->>'difficulty','BoniVerso',extract(year from now() at time zone 'America/Sao_Paulo')::int,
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
  mode:=coalesce(p->>'mode','treino'); topic:=nullif(p->>'topic','');board:=nullif(p->>'board','');difficulty:=nullif(p->>'difficulty','');src:=nullif(p->>'origin','');yr:=nullif(p->>'year','')::int;lim:=least(30,greatest(1,coalesce((p->>'count')::int,10)));
  if mode not in ('treino','simulado','erros') then raise exception 'Modo inválido';end if;
  if (select count(*) from private.bv_question_attempt where user_id=u and created_at>now()-interval '24 hours')>=60 then raise exception 'Limite diário de quizzes atingido.';end if;
  select jsonb_agg(to_jsonb(b)) into result from (
   select b.id,b.topic,b.difficulty,b.board,b.exam_year,b.origin,b.prompt,b.options,b.correct_index,b.explanations,b.source_url,b.key_url
   from private.bv_question_bank b where b.published
    and (topic is null or b.topic=topic) and (board is null or b.board=board)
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
-- Public invoker invokes isolated private function; every action authorizes the caller.
create function public.bv_study_question_v1(action text,p jsonb default '{}'::jsonb) returns jsonb language sql set search_path='' as $$select private.bv_study_question_api(action,p)$$;
revoke all on function private.bv_study_month(),private.bv_study_course_allowed(uuid),private.bv_study_diagnostic(uuid,uuid,date),private.bv_make_monthly_plan(uuid,uuid,date),private.bv_refresh_monthly_plans(),private.bv_study_question_api(text,jsonb),public.bv_study_question_v1(text,jsonb) from public,anon,authenticated;
grant execute on function private.bv_study_question_api(text,jsonb),public.bv_study_question_v1(text,jsonb) to authenticated;
-- 09 UTC = 06h in São Paulo; idempotent monthly snapshots.
select cron.schedule('bv-monthly-study-plans-v1','0 9 1 * *',$job$select private.bv_refresh_monthly_plans();$job$);
select private.bv_refresh_monthly_plans();
insert into private.bv_question_bank(slug,topic,difficulty,board,exam_year,origin,prompt,options,correct_index,explanations,source_url,key_url,published) values
('bv-2026-001','Interpretação do tema','Básico','BoniVerso',2026,'Autoral','Tema: obstáculos à inclusão digital de idosos no Brasil. Qual recorte responde diretamente à proposta?','["A história dos computadores", "Barreiras de acesso e formação digital da população idosa", "Os benefícios dos jogos eletrônicos para crianças", "A evolução das redes sociais"]'::jsonb,1,'["Apresenta contexto tecnológico, mas não discute idosos nem obstáculos.", "Delimita o público e o problema solicitados.", "Troca a população estudada e a questão central.", "Aborda tecnologia genericamente, sem inclusão dos idosos."]'::jsonb,null,null,true),
('bv-2026-002','Interpretação do tema','Intermediário','BoniVerso',2026,'Autoral','Tema: caminhos para reduzir o desperdício de alimentos nas cidades. Qual tese evita reduzir o tema à responsabilidade individual?','["O desperdício existe porque as pessoas não querem mudar.", "Todas as cidades são iguais quanto ao desperdício.", "A prevenção requer educação dos consumidores e melhorias na logística de distribuição.", "O desperdício de alimentos é um assunto importante."]'::jsonb,2,'["Generaliza uma única causa sem evidência.", "Faz uma afirmação absoluta e não oferece tese.", "Relaciona dimensões individuais e estruturais ao tema.", "Apenas afirma relevância; não apresenta ponto de vista."]'::jsonb,null,null,true),
('bv-2026-003','Interpretação do tema','Intermediário','BoniVerso',2026,'Autoral','Proposta: desafios do combate à desinformação na escola. Qual parágrafo foge menos ao recorte?','["A alfabetização midiática pode ensinar estudantes a verificar a autoria e a evidência de uma notícia.", "A televisão passou por mudanças técnicas ao longo do século XX.", "A produção agrícola é essencial para a economia.", "A internet deve ser analisada apenas pelo seu custo financeiro."]'::jsonb,0,'["O parágrafo relaciona escola, formação crítica e desinformação.", "Não estabelece conexão com a desinformação escolar.", "O tópico é alheio à proposta.", "Limita a discussão a um aspecto sem relação demonstrada com o problema."]'::jsonb,null,null,true),
('bv-2026-004','Tese e estrutura','Básico','BoniVerso',2026,'Autoral','Em uma introdução dissertativo-argumentativa, qual elemento explicita o posicionamento que será defendido?','["Uma citação sem explicação", "Uma lista de exemplos", "Uma pergunta sem resposta", "A tese"]'::jsonb,3,'["Citações podem contextualizar, mas não substituem o posicionamento.", "Exemplos sustentam argumentos no desenvolvimento.", "Uma pergunta isolada não declara a posição do autor.", "A tese apresenta o ponto de vista que orienta os argumentos."]'::jsonb,null,null,true),
('bv-2026-005','Tese e estrutura','Intermediário','BoniVerso',2026,'Autoral','Qual sequência cria um projeto de texto coerente?','["Conclusão, argumento e apresentação desconectada do assunto", "Contextualização e tese; argumentos desenvolvidos; conclusão articulada à tese", "Lista de dados; mudança de tema; frase de efeito", "Tese repetida literalmente em todos os parágrafos"]'::jsonb,1,'["Inverte funções sem estabelecer progressão.", "Organiza as etapas em função de um posicionamento.", "Não conecta as informações ao projeto argumentativo.", "Repetição literal não constitui desenvolvimento."]'::jsonb,null,null,true),
('bv-2026-006','Tese e estrutura','Avançado','BoniVerso',2026,'Autoral','Um texto defende ampliar bibliotecas públicas. Qual tópico frasal permite desenvolver um argumento específico?','["Bibliotecas são bibliotecas.", "Hoje falaremos sobre um tema.", "A falta de espaços de leitura em bairros periféricos limita oportunidades de formação.", "Todo problema é impossível de resolver."]'::jsonb,2,'["É circular e não produz argumento.", "É genérico e não explicita a ideia central do parágrafo.", "Apresenta uma causa concreta a desenvolver com explicação e evidência.", "Generaliza de forma injustificada."]'::jsonb,null,null,true),
('bv-2026-007','Norma-padrão','Básico','BoniVerso',2026,'Autoral','Assinale a frase com concordância verbal adequada à escrita formal.','["Faltam recursos para o projeto.", "Falta recursos para o projeto.", "Os alunos precisa de orientação.", "As medidas depende do orçamento."]'::jsonb,0,'["O verbo concorda com o sujeito plural, recursos.", "O sujeito plural exige faltam.", "Alunos requer precisam.", "Medidas requer dependem."]'::jsonb,null,null,true),
('bv-2026-008','Norma-padrão','Intermediário','BoniVerso',2026,'Autoral','Qual oração apresenta emprego adequado da crase?','["Os estudantes começaram à escrever.", "O professor entregou o material à todos.", "A escola enviou o convite à cada família.", "O projeto garante acesso à biblioteca."]'::jsonb,3,'["Não ocorre crase antes de verbo.", "Todos não admite o artigo feminino necessário.", "Cada não admite artigo nessa construção.", "Acesso exige a preposição a, e biblioteca admite artigo feminino a."]'::jsonb,null,null,true),
('bv-2026-009','Norma-padrão','Intermediário','BoniVerso',2026,'Autoral','Qual versão evita separar sujeito e predicado por vírgula?','["Os programas de leitura, oferecem novas oportunidades.", "Os programas de leitura oferecem novas oportunidades.", "Os programas, de leitura oferecem novas oportunidades.", "Os programas de leitura oferecem, novas oportunidades."]'::jsonb,1,'["A vírgula separa sujeito e verbo indevidamente.", "Sujeito e predicado mantêm a ligação sintática.", "Separa indevidamente nome e complemento.", "Separa o verbo do objeto direto."]'::jsonb,null,null,true),
('bv-2026-010','Norma-padrão','Avançado','BoniVerso',2026,'Autoral','Qual construção respeita a regência formal de assistir no sentido de ver?','["Os candidatos assistiram o documentário, sendo obrigatório o uso informal.", "Os candidatos assistiram do documentário.", "Os candidatos assistiram ao documentário.", "Os candidatos assistiram pelo documentário."]'::jsonb,2,'["Na regência formal tradicional, assistir nesse sentido pede a preposição a.", "A preposição de não é a regência indicada.", "Assistir a + o documentário resulta em ao.", "A preposição por não expressa a relação exigida."]'::jsonb,null,null,true),
('bv-2026-011','Coesão e coerência','Básico','BoniVerso',2026,'Autoral','Relacione as ideias: “O acesso cresceu. Muitos usuários ainda não sabem avaliar fontes.” Qual conector evidencia contraste?','["Além disso", "Portanto", "Porque", "Entretanto"]'::jsonb,3,'["Expressa acréscimo, não contrasta as afirmações.", "Introduz consequência ou conclusão.", "Introduz causa ou explicação.", "Marca oposição entre o avanço e a dificuldade persistente."]'::jsonb,null,null,true),
('bv-2026-012','Coesão e coerência','Intermediário','BoniVerso',2026,'Autoral','Qual retomada evita repetição sem perder a referência? “A escola implantou oficinas de leitura. ___ ampliaram o tempo de contato com livros.”','["Essas atividades", "O município", "Aquelas leis", "Os resultados"]'::jsonb,0,'["Retoma semanticamente as oficinas e concorda no plural.", "Muda o referente e não concorda com o verbo.", "Leis não foram citadas e alteram a referência.", "Resultados não retomam diretamente as oficinas."]'::jsonb,null,null,true),
('bv-2026-013','Coesão e coerência','Intermediário','BoniVerso',2026,'Autoral','Em “Os bairros precisam de infraestrutura; por isso, o município deve planejar investimentos”, qual relação o conector estabelece?','["Adição", "Conclusão ou consequência", "Concessão", "Comparação"]'::jsonb,1,'["A segunda oração não é apenas somada à primeira.", "A necessidade fundamenta a medida proposta.", "Não há concessão de uma condição contrária.", "Não são estabelecidas semelhanças."]'::jsonb,null,null,true),
('bv-2026-014','Coesão e coerência','Avançado','BoniVerso',2026,'Autoral','Qual frase mantém coerência com a tese de que transporte público de qualidade favorece inclusão social?','["Todas as pessoas têm carro, logo o transporte público é dispensável.", "Um ônibus é maior que uma bicicleta.", "Ao ampliar o acesso ao trabalho e à escola, redes acessíveis de transporte podem reduzir barreiras de deslocamento.", "A culinária regional possui muitas variações."]'::jsonb,2,'["Apresenta generalização sem evidência e contraria a tese.", "Compara dimensões físicas sem argumentar sobre inclusão.", "Explicita mecanismo causal compatível com a tese.", "Muda de tema."]'::jsonb,null,null,true),
('bv-2026-015','Argumentação e repertório','Básico','BoniVerso',2026,'Autoral','Qual elemento transforma uma opinião em argumento fundamentado?','["Repetição da opinião", "Uso de letras maiúsculas", "Ataque a quem discorda", "Razões sustentadas por explicação e evidências pertinentes"]'::jsonb,3,'["Repetir não demonstra validade.", "Destaque tipográfico não sustenta uma ideia.", "Atacar pessoas não responde aos argumentos.", "Explicação e evidência permitem ao leitor avaliar a afirmação."]'::jsonb,null,null,true),
('bv-2026-016','Argumentação e repertório','Intermediário','BoniVerso',2026,'Autoral','Ao utilizar um dado estatístico na redação, qual prática é mais adequada?','["Indicar a fonte verificável e explicar como o dado sustenta a tese", "Inventar um percentual convincente", "Citar o número sem relacioná-lo ao problema", "Usar uma estatística de outro tema"]'::jsonb,0,'["Conecta informação verificável e raciocínio argumentativo.", "Inventar dados compromete a confiabilidade.", "O dado isolado não demonstra a relação com a tese.", "Informação irrelevante não sustenta o argumento."]'::jsonb,null,null,true),
('bv-2026-017','Argumentação e repertório','Avançado','BoniVerso',2026,'Autoral','Qual uso de repertório é produtivo em uma redação sobre desigualdade de acesso à cultura?','["Mencionar um filósofo famoso sem explicar a relação.", "Relacionar a ideia de capital cultural às diferentes oportunidades de acesso a bens culturais, explicando seu efeito.", "Inserir uma frase motivacional no lugar da tese.", "Usar o nome de um livro aleatoriamente."]'::jsonb,1,'["Autoridade sem conexão é decorativa.", "O conceito é articulado ao mecanismo discutido no texto.", "Substitui o posicionamento por uma frase genérica.", "O nome isolado não sustenta uma relação argumentativa."]'::jsonb,null,null,true),
('bv-2026-018','Argumentação e repertório','Intermediário','BoniVerso',2026,'Autoral','Qual passagem apresenta uma generalização indevida?','["Em determinados contextos, a falta de transporte dificulta o acesso à escola.", "Os dados devem ser interpretados considerando a amostra.", "Um estudante faltou à aula, logo todos os jovens são desinteressados.", "A questão pode ter causas econômicas e sociais."]'::jsonb,2,'["Delimita a afirmação e admite contexto.", "Reconhece os limites da evidência.", "Conclui sobre um grupo inteiro a partir de um caso isolado.", "Admite múltiplas causas sem afirmar universalidade."]'::jsonb,null,null,true),
('bv-2026-019','Proposta de intervenção','Básico','BoniVerso',2026,'Autoral','No modelo ENEM, qual componente identifica quem executará a ação?','["Efeito", "Detalhamento", "Meio", "Agente"]'::jsonb,3,'["Indica a finalidade ou resultado esperado.", "Especifica um elemento da proposta.", "Explica como a ação será realizada.", "Indica o responsável pela execução."]'::jsonb,null,null,true),
('bv-2026-020','Proposta de intervenção','Intermediário','BoniVerso',2026,'Autoral','Qual proposta apresenta ação, agente, meio e finalidade relacionados à inclusão digital?','["A secretaria de educação deve oferecer oficinas gratuitas em bibliotecas, com monitores capacitados, para ampliar a autonomia digital de idosos.", "Todos precisam usar internet.", "As pessoas devem parar de reclamar.", "É necessário resolver todos os problemas sociais."]'::jsonb,0,'["Define responsável, medida, forma de execução e objetivo.", "Não define agente responsável nem meios.", "Traz um juízo sem solução concreta.", "É amplo e não operacionaliza a medida."]'::jsonb,null,null,true),
('bv-2026-021','Proposta de intervenção','Intermediário','BoniVerso',2026,'Autoral','Qual opção respeita direitos humanos ao combater discurso discriminatório?','["Impedir que todas as pessoas utilizem redes sociais.", "Promover formação cidadã e canais acessíveis de denúncia, com apuração responsável.", "Excluir de serviços públicos quem discorda de uma opinião.", "Divulgar dados pessoais de pessoas suspeitas."]'::jsonb,1,'["É uma restrição indiscriminada e desproporcional.", "Busca prevenção e responsabilização com garantias.", "Transforma divergência em exclusão indevida.", "Viola privacidade e pode causar danos."]'::jsonb,null,null,true),
('bv-2026-022','Gêneros textuais','Básico','BoniVerso',2026,'Autoral','Qual característica distingue um artigo de opinião de uma notícia predominantemente informativa?','["A inexistência de leitor", "A ausência de um título", "Defesa explícita de um ponto de vista", "A impossibilidade de usar fatos"]'::jsonb,2,'["Ambos pressupõem leitores.", "Ambos podem apresentar título.", "O artigo organiza razões em torno de uma posição.", "Fatos podem sustentar tanto a notícia quanto argumentos."]'::jsonb,null,null,true),
('bv-2026-023','Gêneros textuais','Intermediário','BoniVerso',2026,'Autoral','Uma crônica aborda um episódio cotidiano com reflexão e estilo pessoal. Qual início é mais compatível?','["De acordo com o artigo primeiro, fica regulamentado o procedimento.", "O resultado da votação foi divulgado às 18 horas.", "Ingredientes: farinha, água e sal.", "No ônibus de hoje, um silêncio inesperado me fez pensar em como nos escutamos pouco."]'::jsonb,3,'["Apresenta linguagem normativa.", "Prioriza relato informativo, típico de notícia.", "É uma lista de receita.", "Parte de uma experiência cotidiana para uma reflexão subjetiva."]'::jsonb,null,null,true),
('bv-2026-024','Interpretação do tema','Avançado','BoniVerso',2026,'Autoral','Tema: democratização do acesso à inteligência artificial na educação. Qual argumento é mais preciso?','["A oferta de infraestrutura e formação docente pode ampliar o uso crítico da tecnologia, desde que acompanhada de proteção de dados.", "A inteligência artificial sempre resolve todas as dificuldades.", "A tecnologia deve ser usada apenas por quem já domina programação.", "Toda ferramenta nova é necessariamente perigosa."]'::jsonb,0,'["Relaciona acesso, competência e condições de uso responsável.", "Generaliza benefícios sem considerar limites.", "Reforça exclusão, sem defender democratização.", "Generaliza riscos e não enfrenta o recorte proposto."]'::jsonb,null,null,true),
('verbena-carmo-2026-01','Coesão e coerência','Intermediário','Instituto Verbena/UFG',2026,'Oficial','Carmo do Rio Verde — Professor P-III — 13/12/2026. Abra o caderno oficial e responda à questão 01 de Língua Portuguesa. Selecione a letra do caderno original.','["Alternativa A", "Alternativa B", "Alternativa C", "Alternativa D"]'::jsonb,3,'["A alternativa trata da participação do leitor na interpretação.", "Descreve a unidade de sentido, ligada à coerência.", "Remete à intertextualidade, não à coesão.", "Define a ligação linguística entre partes do texto."]'::jsonb,'https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/prova/professor%20nivel%20p%20iii.pdf#page=2','https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/gabarito_final/gabarito%20final%20professor%20nivel%20p%20iii.pdf',true),
('verbena-carmo-2026-02','Norma-padrão','Intermediário','Instituto Verbena/UFG',2026,'Oficial','Carmo do Rio Verde — Professor P-III — 13/12/2026. Abra o caderno oficial e responda à questão 02 de Língua Portuguesa. Selecione a letra do caderno original.','["Alternativa A", "Alternativa B", "Alternativa C", "Alternativa D"]'::jsonb,0,'["Polissemia é a multiplicidade de sentidos de uma mesma unidade lexical.", "Essa relação caracteriza a sinonímia.", "A descrição corresponde à paronímia.", "A oposição semântica caracteriza a antonímia."]'::jsonb,'https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/prova/professor%20nivel%20p%20iii.pdf#page=2','https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/gabarito_final/gabarito%20final%20professor%20nivel%20p%20iii.pdf',true),
('verbena-carmo-2026-03','Gêneros textuais','Intermediário','Instituto Verbena/UFG',2026,'Oficial','Carmo do Rio Verde — Professor P-III — 13/12/2026. Abra o caderno oficial e responda à questão 03 de Língua Portuguesa. Selecione a letra do caderno original.','["Alternativa A", "Alternativa B", "Alternativa C", "Alternativa D"]'::jsonb,2,'["Descreve a tipologia descritiva.", "Refere-se predominantemente à exposição.", "Injunção orienta ações por instruções ou comandos.", "Refere-se à narração."]'::jsonb,'https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/prova/professor%20nivel%20p%20iii.pdf#page=2','https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/gabarito_final/gabarito%20final%20professor%20nivel%20p%20iii.pdf',true),
('verbena-carmo-2026-05','Coesão e coerência','Intermediário','Instituto Verbena/UFG',2026,'Oficial','Carmo do Rio Verde — Professor P-III — 13/12/2026. Abra o caderno oficial e responda à questão 05 de Língua Portuguesa. Selecione a letra do caderno original.','["Alternativa A", "Alternativa B", "Alternativa C", "Alternativa D"]'::jsonb,0,'["O conector indica propósito da formação.", "Não indica um resultado decorrente.", "Não descreve a maneira da ação.", "Não apresenta o motivo causal da oração principal."]'::jsonb,'https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/prova/professor%20nivel%20p%20iii.pdf#page=2','https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/gabarito_final/gabarito%20final%20professor%20nivel%20p%20iii.pdf',true),
('verbena-carmo-2026-06','Argumentação e repertório','Intermediário','Instituto Verbena/UFG',2026,'Oficial','Carmo do Rio Verde — Professor P-III — 13/12/2026. Abra o caderno oficial e responda à questão 06 de Língua Portuguesa. Selecione a letra do caderno original.','["Alternativa A", "Alternativa B", "Alternativa C", "Alternativa D"]'::jsonb,3,'["A descrição aponta para a catacrese.", "Refere-se ao eufemismo.", "Trata de comparação explícita.", "A metáfora produz sentido figurado por associação implícita."]'::jsonb,'https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/prova/professor%20nivel%20p%20iii.pdf#page=2','https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/gabarito_final/gabarito%20final%20professor%20nivel%20p%20iii.pdf',true),
('verbena-carmo-2026-07','Gêneros textuais','Intermediário','Instituto Verbena/UFG',2026,'Oficial','Carmo do Rio Verde — Professor P-III — 13/12/2026. Abra o caderno oficial e responda à questão 07 de Língua Portuguesa. Selecione a letra do caderno original.','["Alternativa A", "Alternativa B", "Alternativa C", "Alternativa D"]'::jsonb,1,'["Narração e descrição são tipos textuais; conto é gênero.", "Os três itens são gêneros reconhecíveis por sua finalidade social.", "Os itens são tipos textuais ou modos de organização.", "Descrição é tipo textual; os demais são gêneros."]'::jsonb,'https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/prova/professor%20nivel%20p%20iii.pdf#page=3','https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/gabarito_final/gabarito%20final%20professor%20nivel%20p%20iii.pdf',true),
('verbena-carmo-2026-08','Interpretação do tema','Intermediário','Instituto Verbena/UFG',2026,'Oficial','Carmo do Rio Verde — Professor P-III — 13/12/2026. Abra o caderno oficial e responda à questão 08 de Língua Portuguesa. Selecione a letra do caderno original.','["Alternativa A", "Alternativa B", "Alternativa C", "Alternativa D"]'::jsonb,2,'["Descreve a coesão.", "Remete à intencionalidade.", "A situacionalidade vincula o texto à situação comunicativa.", "Remete à informatividade."]'::jsonb,'https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/prova/professor%20nivel%20p%20iii.pdf#page=3','https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/gabarito_final/gabarito%20final%20professor%20nivel%20p%20iii.pdf',true),
('verbena-carmo-2026-09','Norma-padrão','Intermediário','Instituto Verbena/UFG',2026,'Oficial','Carmo do Rio Verde — Professor P-III — 13/12/2026. Abra o caderno oficial e responda à questão 09 de Língua Portuguesa. Selecione a letra do caderno original.','["Alternativa A", "Alternativa B", "Alternativa C", "Alternativa D"]'::jsonb,3,'["Recebe acento diferencial.", "Aplica-se a regra do hiato.", "É proparoxítona.", "As duas palavras são oxítonas terminadas em em."]'::jsonb,'https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/prova/professor%20nivel%20p%20iii.pdf#page=3','https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/gabarito_final/gabarito%20final%20professor%20nivel%20p%20iii.pdf',true),
('verbena-carmo-2026-10','Coesão e coerência','Intermediário','Instituto Verbena/UFG',2026,'Oficial','Carmo do Rio Verde — Professor P-III — 13/12/2026. Abra o caderno oficial e responda à questão 10 de Língua Portuguesa. Selecione a letra do caderno original.','["Alternativa A", "Alternativa B", "Alternativa C", "Alternativa D"]'::jsonb,1,'["Não há relação conclusiva.", "A conjunção estabelece contraste entre esforço e resultado.", "Não expressa objetivo.", "Não introduz motivo causal."]'::jsonb,'https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/prova/professor%20nivel%20p%20iii.pdf#page=3','https://sistemas.institutoverbena.ufg.br/2026/concurso-prefeitura-carmo-do-rio-verde/sistema/provas_gabaritos/gabarito_final/gabarito%20final%20professor%20nivel%20p%20iii.pdf',true)
on conflict(slug) do nothing;
