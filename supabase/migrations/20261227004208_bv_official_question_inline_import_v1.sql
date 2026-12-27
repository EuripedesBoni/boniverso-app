create function private.bv_official_import(p jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid();qid uuid; s jsonb; f text; x text; opts jsonb; ex jsonb; n int; yr int;
begin
 if u is null or not private.bv_account_access_allowed_v1() or private.bv_my_course_only() or coalesce(private.current_staff_role(),'') not in ('admin','teacher') then raise exception 'Acesso docente necessário' using errcode='42501';end if;
 if coalesce((p->>'rights_confirmed')::boolean,false) is not true then raise exception 'Confirme a autorização de uso do conteúdo.';end if;
 f:=p->>'format';yr:=(p->>'year')::int;opts:=p->'options';ex:=p->'explanations';s:=p->'stimulus';
 if f not in ('Questão contextualizada','Charge','Tirinha','Infográfico','Reportagem','Trecho literário','Diálogo','Texto de circulação social') or f is null or yr not between 2000 and 2100 or yr is null
 or length(trim(p->>'board')) not between 2 and 100 or p->>'board' is null or length(trim(p->>'prompt')) not between 15 and 2500 or p->>'prompt' is null
 or length(trim(p->>'topic')) not between 2 and 100 or p->>'topic' is null or p->>'source_url' is null or length(p->>'source_url')>1200 or p->>'source_url' !~ '^https://'
 or p->>'key_url' is null or length(p->>'key_url')>1200 or p->>'key_url' !~ '^https://'
 or jsonb_typeof(opts) is distinct from 'array' or jsonb_typeof(ex) is distinct from 'array'
 then raise exception 'Preencha banca, ano, formato, enunciado, fontes e gabarito.';end if;
 n:=jsonb_array_length(opts);
 if n not between 4 and 5 or jsonb_array_length(ex)<>n or p->>'correct_index' is null or (p->>'correct_index')::int not between 0 and n-1
 or exists(select 1 from jsonb_array_elements(opts) v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 1 and 900)
 or exists(select 1 from jsonb_array_elements(ex) v where jsonb_typeof(v)<>'string' or length(trim(v#>>'{}')) not between 8 and 1000)
 or (select count(distinct lower(trim(v#>>'{}'))) from jsonb_array_elements(opts) v)<>n
 then raise exception 'Revise todas as alternativas e justificativas.';end if;
 if s is not null and s<>'null'::jsonb then
 if jsonb_typeof(s)<>'object' or s->>'type' not in ('text','image') then raise exception 'Material de apoio inválido';end if;
 if length(coalesce(s->>'body',''))>12000 then raise exception 'Texto de apoio muito extenso';end if;
 if s->>'type'='image' then x:=s->>'image';if x is null or length(x)>280000 or x !~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$' or length(trim(coalesce(s->>'alt',''))) not between 10 and 500 then raise exception 'Imagem inválida: PNG, JPG ou WebP até 200 KB e descrição acessível.';end if;end if;
 else s:=null;end if;
 if f in ('Charge','Tirinha','Infográfico') and (s is null or s->>'type'<>'image') then raise exception 'Insira a imagem original autorizada.';end if;
 insert into private.bv_question_bank(slug,topic,axis,format,difficulty,board,exam_year,origin,prompt,stimulus,options,correct_index,explanations,source_url,key_url,created_by,published)
 values(gen_random_uuid()::text,trim(p->>'topic'),p->>'axis',f,p->>'difficulty',trim(p->>'board'),yr,'Oficial',trim(p->>'prompt'),s,opts,(p->>'correct_index')::int,ex,p->>'source_url',p->>'key_url',u,false)
 returning id into qid;
 return jsonb_build_object('id',qid);
end $$;
create function public.bv_official_import_v1(p jsonb) returns jsonb language sql set search_path='' as $$select private.bv_official_import(p)$$;
revoke all on function private.bv_official_import(jsonb),public.bv_official_import_v1(jsonb) from public,anon,authenticated;
grant execute on function private.bv_official_import(jsonb),public.bv_official_import_v1(jsonb) to authenticated;

create or replace function private.bv_bank_review(action text,p jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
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
 update private.bv_question_bank set published=false,withdrawn_at=now() where id=qid;return jsonb_build_object('ok',true);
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
