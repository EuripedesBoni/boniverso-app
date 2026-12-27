do $test$
declare u uuid;c uuid;sid uuid;x jsonb;y jsonb;sim uuid;fut uuid;q jsonb;d date;aid uuid; 
begin
 if has_table_privilege('authenticated','private.bv_weekly_sim','SELECT') or has_function_privilege('anon','public.bv_weekly_sim_v1(text,jsonb)','execute') then raise exception 'Permissão insegura';end if;
 for u,c,sid in select p.user_id,p.course_id,s.id from private.bv_monthly_plan p join auth.sessions s on s.user_id=p.user_id and (s.not_after is null or s.not_after>now()) order by s.created_at desc loop
  perform set_config('request.jwt.claims',jsonb_build_object('sub',u,'role','authenticated','aal','aal1','session_id',sid)::text,true);
  exit when private.bv_study_course_allowed(c) and private.current_staff_role() is null;
 end loop;
 if not coalesce(private.bv_study_course_allowed(c),false) then raise exception 'Nenhuma sessão piloto elegível';end if;
 select to_jsonb(b) into q from private.bv_question_bank b where published limit 1;
 d:=(now() at time zone 'America/Sao_Paulo')::date-extract(dow from (now() at time zone 'America/Sao_Paulo'))::int;
 insert into private.bv_weekly_sim(course_id,sunday,title,questions,approved_at) values(c,d,'Teste rollback',jsonb_build_array(q),now()) returning id into sim;
 insert into private.bv_weekly_sim(course_id,sunday,title,questions,approved_at) values(c,d+7,'Teste futuro rollback',jsonb_build_array(q),now()) returning id into fut;
 begin perform public.bv_weekly_sim_v1('start',jsonb_build_object('course_id',c,'id',fut));raise exception 'LIBEROU_ANTES';exception when others then if sqlerrm='LIBEROU_ANTES' then raise;end if;end;
 x:=public.bv_weekly_sim_v1('list',jsonb_build_object('course_id',c));if jsonb_array_length(x)<2 then raise exception 'Listagem falhou';end if;
 x:=public.bv_weekly_sim_v1('start',jsonb_build_object('course_id',c,'id',sim));
 if x->'questions'->0?'correct_index' or x->'questions'->0?'explanations' or x->>'score' is not null then raise exception 'Gabarito antecipado';end if;
 select id into aid from private.bv_weekly_sim_attempt where sim_id=sim and user_id=u;
 if not exists(select 1 from private.bv_weekly_sim_attempt where id=aid and deadline-started_at=interval '1 hour') then raise exception 'Prazo incorreto';end if;
 y:=public.bv_weekly_sim_v1('start',jsonb_build_object('course_id',c,'id',sim));if x->>'deadline'<>y->>'deadline' then raise exception 'Prazo reiniciou';end if;
 y:=public.bv_weekly_sim_v1('answer',jsonb_build_object('course_id',c,'id',sim,'question_id',q->>'id','chosen_index',(q->>'correct_index')::int));
 if y->'questions'->0?'correct_index' or y->>'score' is not null then raise exception 'Resposta vazou gabarito';end if;
 update private.bv_weekly_sim_attempt set deadline=now()-interval '1 second' where id=aid;
 perform private.bv_weekly_expire();
 y:=public.bv_weekly_sim_v1('resume',jsonb_build_object('course_id',c,'id',sim));if not (y->>'finished')::boolean or (y->>'score')::numeric<>10 or not (y->'questions'->0?'correct_index') then raise exception 'Expiração/nota falhou';end if;
 y:=public.bv_weekly_sim_v1('answer',jsonb_build_object('course_id',c,'id',sim,'question_id',q->>'id','chosen_index',((q->>'correct_index')::int+1)%4));if (y->>'score')::numeric<>10 then raise exception 'Nota alterada após expirar';end if;
 begin perform public.bv_weekly_sim_v1('approve',jsonb_build_object('course_id',c,'id',sim));raise exception 'ALUNO_APROVOU';exception when others then if sqlerrm='ALUNO_APROVOU' then raise;end if;end;
 raise exception 'BV_TEST_ROLLBACK' using errcode='P9999';
 exception when sqlstate 'P9999' then raise notice 'PASS weekly release, one hour, immutable deadline, protected answer key, server auto grade, blocked student approval; rollback.';
 end $test$;
