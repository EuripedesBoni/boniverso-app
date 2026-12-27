alter table private.bv_question_ai_usage add column course_id uuid references public.courses(id) on delete cascade,
 add column question_count int not null default 1 check(question_count between 1 and 5),
 add column consumed boolean not null default false;
create function private.bv_student_ai_reserve(c uuid,n int) returns jsonb language plpgsql security definer set search_path='' as $$
 declare u uuid:=auth.uid(); used int; rid uuid; week_start timestamptz;
 begin
 if not private.bv_study_course_allowed(c) or private.current_staff_role() is not null then raise exception 'Acesso de aluno necessário.' using errcode='42501';end if;
 if n is null or n<1 or n>5 then raise exception 'Solicite de 1 a 5 questões por vez.';end if;
 week_start:=date_trunc('week',now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo';
 perform pg_advisory_xact_lock(hashtextextended(u::text,20261226));
 select coalesce(sum(question_count),0) into used from private.bv_question_ai_usage where user_id=u and course_id is not null and created_at>=week_start;
 if used+n>10 then raise exception 'Limite semanal de 10 questões atingido. Restam % questões.',greatest(0,10-used);end if;
 insert into private.bv_question_ai_usage(user_id,course_id,question_count) values(u,c,n) returning id into rid;
 return jsonb_build_object('reservation',rid,'remaining',10-used-n);
 end $$;
create function public.bv_student_ai_reserve_v1(c uuid,n int) returns jsonb language sql set search_path='' as $$select private.bv_student_ai_reserve(c,n)$$;
create function private.bv_student_ai_quota(c uuid) returns int language plpgsql stable security definer set search_path='' as $$
 begin
 if not private.bv_study_course_allowed(c) then raise exception 'Acesso não disponível.' using errcode='42501';end if;
 return greatest(0,10-(select coalesce(sum(question_count),0) from private.bv_question_ai_usage where user_id=auth.uid() and course_id is not null and created_at>=date_trunc('week',now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo'))::int;
 end $$;
create function public.bv_student_ai_quota_v1(c uuid) returns int language sql stable set search_path='' as $$select private.bv_student_ai_quota(c)$$;
revoke all on function private.bv_student_ai_reserve(uuid,int),public.bv_student_ai_reserve_v1(uuid,int),private.bv_student_ai_quota(uuid),public.bv_student_ai_quota_v1(uuid) from public,anon,authenticated;
grant execute on function private.bv_student_ai_reserve(uuid,int),public.bv_student_ai_reserve_v1(uuid,int),private.bv_student_ai_quota(uuid),public.bv_student_ai_quota_v1(uuid) to authenticated;
-- The service role alone attaches validated generated items to a reserved, private attempt.
create function private.bv_student_ai_commit(r uuid,u uuid,c uuid,items jsonb) returns jsonb language plpgsql set search_path='' as $$
 declare expected int; q jsonb; questions jsonb='[]'; aid uuid;
 begin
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
  questions:=questions||jsonb_build_array(jsonb_build_object('id',gen_random_uuid(),'topic',q->>'topic','difficulty',q->>'difficulty','board','Luna','exam_year',extract(year from now() at time zone 'America/Sao_Paulo')::int,'origin','Luna','prompt',q->>'prompt','options',q->'options','correct_index',(q->>'correct_index')::int,'explanations',q->'explanations','source_url',null,'key_url',null));
 end loop;
 update private.bv_question_ai_usage set consumed=true where id=r;
 insert into private.bv_question_attempt(user_id,course_id,mode,questions) values(u,c,'treino',questions) returning id into aid;
 return jsonb_build_object('id',aid,'questions',(select jsonb_agg(v-'correct_index'-'explanations'-'key_url') from jsonb_array_elements(questions) v));
 end $$;
create function public.bv_student_ai_commit_v1(r uuid,u uuid,c uuid,items jsonb) returns jsonb language sql set search_path='' as $$select private.bv_student_ai_commit(r,u,c,items)$$;
revoke all on function private.bv_student_ai_commit(uuid,uuid,uuid,jsonb),public.bv_student_ai_commit_v1(uuid,uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function private.bv_student_ai_commit(uuid,uuid,uuid,jsonb),public.bv_student_ai_commit_v1(uuid,uuid,uuid,jsonb) to service_role;
-- Failure reservations remain in the quota to prevent repeated billable provider retries.
