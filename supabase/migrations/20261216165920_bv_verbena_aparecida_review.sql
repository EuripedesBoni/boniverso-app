-- Instituto Verbena/UFG, Edital de Abertura 01/2026 (consolidado), itens 8.1 e 8.2.
create function private.bv_verbena_review_total(criteria jsonb)
returns integer
language plpgsql immutable security invoker set search_path = ''
as $$
declare
  idx integer;
  item jsonb;
  max_points integer;
  points numeric;
  total integer := 0;
begin
  if criteria->>'_rubric' is distinct from 'verbena-aparecida-01-2026'
     or (criteria->>'_zero_reason') is null
     or criteria->>'_zero_reason' not in ('','fuga_tema','sem_texto','letra_ilegivel','identificacao')
     or (criteria - array['_rubric','_zero_reason','c1','c2','c3','c4']) <> '{}'::jsonb then
    raise exception 'Salve uma revisão nos quatro critérios do Edital Verbena/UFG.';
  end if;
  for idx in 1..4 loop
    item := criteria->('c'||idx);
    max_points := case when idx=4 then 40 else 20 end;
    if jsonb_typeof(item->'score') is distinct from 'number' or
       jsonb_typeof(item->'comment') is distinct from 'string' or
       length(btrim(item->>'comment')) < 8 then
      raise exception 'Complete a nota e a justificativa do critério %.',idx;
    end if;
    points := (item->>'score')::numeric;
    if points < 0 or points > max_points or points <> trunc(points)
       or (criteria->>'_zero_reason' <> '' and points <> 0) then
      raise exception 'Nota fora da faixa do edital no critério %.',idx;
    end if;
    total := total + points::integer;
  end loop;
  return total;
end;
$$;

revoke execute on function private.bv_verbena_review_total(jsonb) from public, anon, authenticated;
grant execute on function private.bv_verbena_review_total(jsonb) to authenticated;

CREATE OR REPLACE FUNCTION public.publish_ai_review(p_submission_id uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
 d public.ai_review_drafts%rowtype;
 k text;
 n integer;
 i integer;
 total integer:=0;
 user_feedback text:='';
 tag text;
 genre text;
 criterion_label text;
 is_verbena boolean;
 max_score integer;
 score_cap integer;
 verbena_labels constant text[] := array['Adequação à modalidade escrita','Adequação ao gênero textual','Coerência e coesão','Adequação ao tema'];
 zero_reason text;
 zero_label text;
 suggested_score numeric;
 begin
  if not (select private.is_staff()) then
   raise exception 'Apenas professores autorizados podem publicar correcoes.';
  end if;
  select * into d from public.ai_review_drafts
   where submission_id=p_submission_id and review_state='draft' for update;
  if not found then raise exception 'Salve primeiro um rascunho privado.'; end if;
  select a.writing_genre, a.max_points,
    coalesce(a.course_id = '20bf2f22-6eb8-4537-a8b0-59e0163b1988'
      and a.classroom_id = '23ad2e79-e08e-4124-83c5-7912f5f66457' and a.writing_genre = 'dissertacao',false)
    into genre, max_score, is_verbena from public.assignments a
   join public.submissions s on s.assignment_id=a.id
   where s.id=p_submission_id;
  if genre is null then raise exception 'Proposta nao encontrada.'; end if;
  if is_verbena then
    total := private.bv_verbena_review_total(d.competencies);
    zero_reason := d.competencies->>'_zero_reason';
    zero_label := case zero_reason
      when 'fuga_tema' then 'Fuga total ao tema'
      when 'sem_texto' then 'Ausência de texto'
      when 'letra_ilegivel' then 'Letra ilegível'
      when 'identificacao' then 'Identificação indevida no texto da prova'
    end;
    for i in 1..4 loop
      k := 'c'||i;
      score_cap := case when i=4 then 40 else 20 end;
      user_feedback := user_feedback||verbena_labels[i]||' ('||(d.competencies->k->>'score')||'/'||score_cap||'): '||
        left(d.competencies->k->>'comment',320)||E'\n';
    end loop;
    tag := 'Correção revisada e aprovada pelo professor.'||E'\n'||
      'Instituto Verbena/UFG · Edital 01/2026 · '||total||'/100.'||
      case when zero_label is null then '' else E'\nMotivo da nota zero: '||zero_label||'.' end;
    suggested_score := round(total::numeric * max_score / 100,2);
  else
    if d.competencies->>'_rubric' = 'verbena-aparecida-01-2026' then
      raise exception 'A rubrica Verbena está vinculada à turma de Aparecida.';
    end if;
    criterion_label:=case when genre='enem' then 'Competencia ' else 'Criterio pedagogico ' end;
    for i in 1..5 loop
     k:='c'||i;
     if jsonb_typeof(d.competencies->k)!='object'
      or jsonb_typeof(d.competencies->k->'score')!='number'
      or length(trim(coalesce(d.competencies->k->>'comment','')))<8
     then raise exception 'Complete os cinco criterios de avaliacao.'; end if;
     n:=(d.competencies->k->>'score')::integer;
     if n not in (0,40,80,120,160,200) and not (genre='dissertacao' and n=140) then
      raise exception 'Use as notas permitidas para o genero da proposta.'; end if;
     total:=total+n;
     user_feedback:=user_feedback||criterion_label||i||' ('||(case when genre='dissertacao' then replace(to_char(n::numeric/100,'FM0.0'),'.',',')||'/2,0' else n::text||'/200' end)||'): '||
         left(d.competencies->k->>'comment',320)||E'\n';
    end loop;
    tag:=case when d.origin='gpt-6-luna'
     then 'Correção revisada e aprovada pelo professor.'
     else 'Correção revisada e aprovada pelo professor.' end;
    if genre<>'enem' then
     tag:=tag||E'\nCriterios adaptados ao genero '||genre||'; NAO se trata da escala oficial do ENEM.';
    end if;
  suggested_score := case when genre='dissertacao' then total::numeric/100 else total end;
  end if;
  if length(trim(coalesce(d.general_feedback,'')))<15 then
   raise exception 'Complete o parecer geral.'; end if;
  user_feedback:=left(tag||E'\n\nNOTAS E COMENTARIOS:\n'||user_feedback||
   E'\nPARECER GERAL:\n'||left(d.general_feedback,2000)||
   E'\n\nRECOMENDACOES:\n'||left(coalesce(d.improvements,''),850),5000);
  update public.submissions set status='graded',score=suggested_score,
   feedback=user_feedback,competencies=d.competencies,graded_at=now()
   where id=p_submission_id and status='submitted';
  if not found then raise exception 'Redacao nao encontrada ou ja corrigida.'; end if;
  update public.ai_review_drafts set review_state='published',updated_at=now()
   where submission_id=p_submission_id;
  return total;
end
$function$;
