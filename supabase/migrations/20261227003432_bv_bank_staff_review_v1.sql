alter table private.bv_question_bank add column reviewed_at timestamptz,add column reviewed_by uuid references auth.users(id) on delete set null;
create function private.bv_bank_review(action text,p jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
 declare u uuid:=auth.uid(); staff text; qid uuid; q private.bv_question_bank%rowtype; f text; t text; search text; start_at int; lim int=20;
 begin
 if u is null or not private.bv_account_access_allowed_v1() or private.bv_my_course_only() then raise exception 'Acesso não autorizado.' using errcode='42501';end if;
 staff:=private.current_staff_role();
 if coalesce(staff,'') not in ('admin','teacher') then raise exception 'Acesso docente necessário.' using errcode='42501';end if;
 if action='list' then
  f:=nullif(p->>'format',''); t:=nullif(p->>'topic','');search:=nullif(trim(left(p->>'search',100)),'');start_at:=greatest(0,least(50000,coalesce((p->>'offset')::int,0)));
  return jsonb_build_object('total',(select count(*) from private.bv_question_bank b where (f is null or b.format=f) and (t is null or b.topic=t) and (search is null or b.prompt ilike '%'||search||'%' or b.slug ilike '%'||search||'%')),
    'items',coalesce((select jsonb_agg(to_jsonb(x) order by x.slug) from (select id,slug,topic,axis,format,stimulus,prompt,options,correct_index,explanations,origin,board,exam_year,difficulty,published,reviewed_at,source_url,key_url from private.bv_question_bank b where (f is null or b.format=f) and (t is null or b.topic=t) and (search is null or b.prompt ilike '%'||search||'%' or b.slug ilike '%'||search||'%') order by b.slug offset start_at limit lim) x),'[]'::jsonb));
 end if;
 qid:=(p->>'id')::uuid;select * into q from private.bv_question_bank where id=qid for update;
 if not found then raise exception 'Questão não encontrada';end if;
 if action='review' then
 update private.bv_question_bank set reviewed_at=now(),reviewed_by=u where id=qid;return jsonb_build_object('ok',true);
 elsif action='withdraw' then
 if staff<>'admin' then raise exception 'Acesso administrativo necessário.' using errcode='42501';end if;
 update private.bv_question_bank set published=false where id=qid;return jsonb_build_object('ok',true);
 elsif action='edit' then
 if staff<>'admin' then raise exception 'Acesso administrativo necessário.' using errcode='42501';end if;
 if length(trim(p->>'prompt')) not between 15 and 2500 or p->>'prompt' is null or jsonb_typeof(p->'options') is distinct from 'array' or jsonb_typeof(p->'explanations') is distinct from 'array'
 or jsonb_array_length(p->'options') not between 4 and 5 or jsonb_array_length(p->'explanations')<>jsonb_array_length(p->'options')
 or (p->>'correct_index')::int not between 0 and jsonb_array_length(p->'options')-1 or p->>'correct_index' is null
 or exists(select 1 from jsonb_array_elements(p->'options') v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 1 and 900)
 or exists(select 1 from jsonb_array_elements(p->'explanations') v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 8 and 1000)
 or (select count(distinct lower(trim(v#>>'{}'))) from jsonb_array_elements(p->'options') v)<>jsonb_array_length(p->'options')
 then raise exception 'Confira enunciado, alternativas e justificativas.';end if;
 -- For published official items, retain the exact reference and final answer key.
 if q.origin='Oficial' then raise exception 'Questões oficiais devem ser substituídas por nova referência validada, não alteradas.';end if;
 update private.bv_question_bank set prompt=trim(p->>'prompt'),options=p->'options',explanations=p->'explanations',correct_index=(p->>'correct_index')::int,reviewed_at=now(),reviewed_by=u where id=qid;
 return jsonb_build_object('ok',true);
 end if;
 raise exception 'Ação inválida';
 end $$;
create function public.bv_bank_review_v1(action text,p jsonb default '{}'::jsonb) returns jsonb language sql set search_path='' as $$select private.bv_bank_review(action,p)$$;
revoke all on function private.bv_bank_review(text,jsonb),public.bv_bank_review_v1(text,jsonb) from public,anon,authenticated;
grant execute on function private.bv_bank_review(text,jsonb),public.bv_bank_review_v1(text,jsonb) to authenticated;
