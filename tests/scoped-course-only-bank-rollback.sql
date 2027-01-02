-- Exercises an existing individual grant; all practice and submission writes roll back.
begin;
do $test$
declare u uuid;c uuid;sid uuid;a uuid;prev uuid;cat jsonb;quiz jsonb;item jsonb;result jsonb;
begin
 if has_table_privilege('authenticated','private.bv_course_only_question_grants','SELECT') or has_function_privilege('anon','public.bv_my_course_only_question_access()','EXECUTE') then raise exception 'Insecure grants';end if;
 select g.user_id,g.course_id,s.id,r.assignment_id,r.previous_submission_id into strict u,c,sid,a,prev
 from private.bv_course_only_question_grants g join auth.sessions s on s.user_id=g.user_id
 join private.bv_essay_retries r on r.user_id=g.user_id and r.used_at is null
 join public.assignments ass on ass.id=r.assignment_id and ass.course_id=g.course_id
 where s.not_after is null or s.not_after>now() order by s.created_at desc limit 1;
 perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated','aal','aal1','session_id',sid)::text,true);
 if not public.bv_my_course_only() or not public.bv_my_course_only_question_access() then raise exception 'Scope unavailable';end if;
 cat:=public.bv_study_question_v1('catalog','{}');
 if jsonb_array_length(cat->'courses')<>1 or (cat->'courses'->0->>'id')::uuid<>c then raise exception 'Unexpected courses';end if;
 if not exists(select 1 from public.bv_my_essay_retries() where assignment_id=a and available) then raise exception 'Missing retry';end if;
 result:=public.bv_published_essay_report_v1(prev);
 if not (result->>'archived_for_retry')::boolean then raise exception 'Prior submission not preserved';end if;
 begin perform public.bv_study_question_v1('plan',jsonb_build_object('course_id',c));raise exception 'Plan allowed';exception when insufficient_privilege then null;end;
 begin perform public.bv_student_ai_quota_v1(c);raise exception 'AI allowed';exception when insufficient_privilege then null;end;
 begin perform public.bv_study_question_v1('history',jsonb_build_object('course_id',gen_random_uuid()));raise exception 'Unrelated course allowed';exception when insufficient_privilege then null;end;
 quiz:=public.bv_study_question_v1('start',jsonb_build_object('course_id',c,'mode','treino','count',5,'inline_stimulus',true));
 if jsonb_array_length(quiz->'questions')<>5 or quiz->'questions'->0?'correct_index' then raise exception 'Invalid bank';end if;
 for item in select value from jsonb_array_elements(quiz->'questions') loop
   result:=public.bv_study_question_v1('answer',jsonb_build_object('course_id',c,'attempt_id',quiz->>'id','question_id',item->>'id','chosen_index',0));
   if not result?'correct_index' then raise exception 'No feedback';end if;
 end loop;
 result:=public.bv_study_question_v1('finish',jsonb_build_object('course_id',c,'attempt_id',quiz->>'id'));
 if (result->>'total')::int<>5 then raise exception 'Missing results';end if;
end $test$;
rollback;
