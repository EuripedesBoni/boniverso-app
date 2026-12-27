do $test$
declare u uuid;c uuid;sid uuid; x jsonb;y jsonb;q jsonb;aid text;rid uuid;items jsonb='[]';i int;
begin
 if has_function_privilege('anon','public.bv_study_question_v1(text,jsonb)','EXECUTE') or has_table_privilege('authenticated','private.bv_question_bank','SELECT') or has_function_privilege('authenticated','public.bv_student_ai_commit_v1(uuid,uuid,uuid,jsonb)','EXECUTE') then raise exception 'Grant inseguro';end if;
 for u,c,sid in select p.user_id,p.course_id,s.id from private.bv_monthly_plan p join auth.sessions s on s.user_id=p.user_id and (s.not_after is null or s.not_after>now()) order by s.created_at desc loop
  perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated','aal','aal1','session_id',sid)::text,true);
  exit when private.bv_study_course_allowed(c) and private.current_staff_role() is null;
 end loop;
 if not coalesce(private.bv_study_course_allowed(c),false) then raise exception 'Nenhuma sessão piloto elegível';end if;
 x:=public.bv_study_question_v1('catalog','{}');if jsonb_array_length(x->'courses')=0 then raise exception 'Catálogo vazio';end if;
 x:=public.bv_study_question_v1('plan',jsonb_build_object('course_id',c)); if x->'plan' is null or jsonb_array_length(x->'plan'->'tasks')<2 then raise exception 'Plano inválido';end if;
 y:=public.bv_study_question_v1('task',jsonb_build_object('course_id',c,'plan_id',x->'plan'->>'id','task_id',x->'plan'->'tasks'->0->>'id','done',true)); if not (y->'completed' ? (x->'plan'->'tasks'->0->>'id')) then raise exception 'Checklist falhou';end if;
 x:=public.bv_study_question_v1('start',jsonb_build_object('course_id',c,'mode','treino','topic','Coesão e coerência','count',2)); aid:=x->>'id';q:=x->'questions'->0;
 if q ? 'correct_index' or q ? 'explanations' or q ? 'key_url' or q->>'topic'<>'Coesão e coerência' or jsonb_array_length(x->'questions')<>2 then raise exception 'Filtro/gabarito falhou';end if;
 y:=public.bv_study_question_v1('answer',jsonb_build_object('course_id',c,'attempt_id',aid,'question_id',q->>'id','chosen_index',0)); if not(y?'correct_index') or jsonb_array_length(y->'explanations')<>4 then raise exception 'Feedback falhou';end if;
 if y<>public.bv_study_question_v1('answer',jsonb_build_object('course_id',c,'attempt_id',aid,'question_id',q->>'id','chosen_index',1)) then raise exception 'Resposta não imutável';end if;
 q:=x->'questions'->1;
 perform public.bv_study_question_v1('answer',jsonb_build_object('course_id',c,'attempt_id',aid,'question_id',q->>'id','chosen_index',1));
 y:=public.bv_study_question_v1('finish',jsonb_build_object('course_id',c,'attempt_id',aid)); if (y->>'total')::int<>2 or not(y?'by_topic') then raise exception 'Relatório falhou';end if;
 x:=public.bv_student_ai_reserve_v1(c,5);rid:=(x->>'reservation')::uuid;
 for i in 1..5 loop items:=items||jsonb_build_array(jsonb_build_object('prompt','Questão sintética para teste '||i,'topic','Coesão e coerência','difficulty','Básico','options',jsonb_build_array('A teste','B teste','C teste','D teste'),'correct_index',2,'explanations',jsonb_build_array('Justificativa A','Justificativa B','Justificativa C','Justificativa D')));end loop;
 y:=private.bv_student_ai_commit(rid,u,c,items);
 if jsonb_array_length(y->'questions')<>5 or y->'questions'->0?'correct_index' then raise exception 'Criação de treino IA falhou';end if;
 perform public.bv_student_ai_reserve_v1(c,5);if public.bv_student_ai_quota_v1(c)<>0 then raise exception 'Cota semanal falhou';end if;
 begin perform public.bv_student_ai_reserve_v1(c,1);raise exception 'COTA_INSEGURA';exception when others then if sqlerrm='COTA_INSEGURA' then raise;end if;end;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',gen_random_uuid(),'role','authenticated','aal','aal1')::text,true);
 begin perform public.bv_study_question_v1('resume',jsonb_build_object('course_id',c,'attempt_id',aid));raise exception 'IDOR_INSEGURO';exception when others then if sqlerrm='IDOR_INSEGURO' then raise;end if;end;
 raise exception 'BV_TEST_ROLLBACK' using errcode='P9999';
 exception when sqlstate 'P9999' then raise notice 'PASS: catalog, plan, task, filter, protected keys, immutable answer, finish, private AI, quota and cross-user restriction; rollback.';
 end $test$;
