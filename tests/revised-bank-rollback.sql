do $test$
declare u uuid;c uuid;sid uuid;x jsonb;y jsonb;q jsonb;aid text;n int;sz int;nt int;unique_titles int;questions jsonb;
begin
 if has_function_privilege('anon','public.bv_study_question_v1(text,jsonb)','EXECUTE') or has_table_privilege('authenticated','private.bv_question_bank','SELECT') then raise exception 'Grant inseguro';end if;
 for u,c,sid in select p.user_id,p.course_id,s.id from private.bv_monthly_plan p join auth.sessions s on s.user_id=p.user_id and (s.not_after is null or s.not_after>now()) order by s.created_at desc loop
  perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated','aal','aal1','session_id',sid)::text,true);
  exit when private.bv_study_course_allowed(c) and private.current_staff_role() is null;
 end loop;
 if not coalesce(private.bv_study_course_allowed(c),false) then raise exception 'Nenhuma sessão piloto elegível';end if;
 x:=public.bv_study_question_v1('catalog','{}'); if (x->>'total')::int<>1000 then raise exception 'Catálogo incorreto';end if;
 foreach n in array array[5,10,15,20] loop
  x:=public.bv_study_question_v1('start',jsonb_build_object('course_id',c,'mode','treino','count',n,'inline_stimulus',true));aid:=x->>'id';questions:=x->'questions';sz:=jsonb_array_length(questions);
  select count(distinct coalesce(nullif(v->'stimulus'->>'title',''),v->>'id')) into unique_titles from jsonb_array_elements(questions) v;
  if sz<>n or unique_titles<>n then raise exception 'Falha no sorteio: % / %',sz,unique_titles;end if;
  if exists(select 1 from jsonb_array_elements(questions) v where v?'correct_index' or v?'explanations' or v?'key_url' or v?'source_url' or v?'stimulus_rank' or v?'tier') then raise exception 'Campos privados expostos';end if;
  q:=questions->(n-1); y:=public.bv_study_question_v1('answer',jsonb_build_object('course_id',c,'attempt_id',aid,'question_id',q->>'id','chosen_index',0));
  if not(y?'correct_index') or jsonb_array_length(y->'explanations')<>jsonb_array_length(q->'options') then raise exception 'Feedback incompleto';end if;
  y:=public.bv_study_question_v1('resume',jsonb_build_object('course_id',c,'attempt_id',aid,'inline_stimulus',true)); if not(y->'answers'?(q->>'id')) then raise exception 'Falha na retomada';end if;
 end loop;
 x:=public.bv_study_question_v1('start',jsonb_build_object('course_id',c,'mode','treino','format','Infográfico','count',20,'inline_stimulus',true));
 questions:=x->'questions';if jsonb_array_length(questions)<>20 then raise exception 'Filtro infográfico incorreto';end if;
 if exists(select 1 from jsonb_array_elements(questions) v where v->>'format'<>'Infográfico' or v->'stimulus' is null or v->>'prompt' ~* 'qual (a soma|diferença|o total)|calcule|quantos a mais') then raise exception 'Infográfico inválido';end if;
 raise exception 'BV_TEST_ROLLBACK' using errcode='P9999';
 exception when sqlstate 'P9999' then raise notice 'PASS: 1000, treinos 5/10/15/20 sem repetição de suporte, campos privados protegidos, feedback, navegação, filtro de infográfico, rollback.';
end $test$;
select 'TESTE CONCLUÍDO, dados de teste revertidos' as resultado;