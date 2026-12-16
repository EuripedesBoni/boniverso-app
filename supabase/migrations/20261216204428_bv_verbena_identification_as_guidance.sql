CREATE OR REPLACE FUNCTION private.bv_verbena_review_total(criteria jsonb)
 RETURNS integer
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare
  idx integer;
  item jsonb;
  max_points integer;
  points numeric;
  total integer := 0;
begin
  if criteria->>'_rubric' is distinct from 'verbena-aparecida-01-2026'
     or (criteria->>'_zero_reason') is null
     or criteria->>'_zero_reason' not in ('','fuga_tema','sem_texto','letra_ilegivel')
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
$function$;
