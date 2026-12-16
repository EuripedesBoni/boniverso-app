create table private.bv_verbena_calibration (
  submission_id uuid primary key references public.submissions(id) on delete cascade,
  reviewer_id uuid not null references auth.users(id),
  teacher_scores integer[] not null check (cardinality(teacher_scores)=4 and array_position(teacher_scores,null) is null
    and teacher_scores[1] between 0 and 20 and teacher_scores[2] between 0 and 20
    and teacher_scores[3] between 0 and 20 and teacher_scores[4] between 0 and 40),
  teacher_notes text not null,
  sample_group text not null check (sample_group in ('calibration','validation','monitoring')),
  ai_state text not null default 'waiting' check (ai_state in ('waiting','running','ready','failed')),
  ai_competencies jsonb,
  ai_notes text,
  ai_attempted_at timestamptz,
  created_at timestamptz not null default clock_timestamp()
);
alter table private.bv_verbena_calibration enable row level security;
revoke all on private.bv_verbena_calibration from public, anon, authenticated, service_role;

create function private.bv_verbena_calibration_review(
  p_action text, p_id uuid, p_scores integer[], p_notes text, p_independent boolean
) returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  actor uuid := auth.uid();
  item record;
  review private.bv_verbena_calibration%rowtype;
  sample_count integer;
begin
  if actor is null or not private.is_staff() then
    raise exception 'Acesso exclusivo da equipe docente.' using errcode='42501';
  end if;

  if p_action='list' then
    return coalesce((select jsonb_agg(to_jsonb(x) order by x.submitted_at,x.id) from (
      select s.id,a.title,s.submitted_at,s.status,
        v.submission_id is not null as teacher_saved,
        v.ai_state,v.sample_group,v.teacher_scores,v.ai_competencies
      from public.submissions s
      join public.assignments a on a.id=s.assignment_id
      left join private.bv_verbena_calibration v on v.submission_id=s.id
      where a.course_id='20bf2f22-6eb8-4537-a8b0-59e0163b1988'
        and a.classroom_id='23ad2e79-e08e-4124-83c5-7912f5f66457' and a.writing_genre='dissertacao'
        and a.published and a.archived_at is null and s.archived_at is null
        and (s.status='submitted' or v.submission_id is not null)
    ) x),'[]'::jsonb);
  end if;

  select s.id,s.body,s.status,s.attachment_path,a.id as assignment_id,a.title,
    a.instructions,a.proposal_theme,a.collection_pdf_path into item
  from public.submissions s join public.assignments a on a.id=s.assignment_id
  where s.id=p_id and s.archived_at is null and a.published and a.archived_at is null
    and a.course_id='20bf2f22-6eb8-4537-a8b0-59e0163b1988'
    and a.classroom_id='23ad2e79-e08e-4124-83c5-7912f5f66457' and a.writing_genre='dissertacao';
  if not found then raise exception 'Redação indisponível para esta calibração.'; end if;

  if p_action='save_teacher' then
    if item.status<>'submitted' then raise exception 'Registre a avaliação antes da publicação.'; end if;
    perform 1 from public.submissions where id=p_id and status='submitted' and archived_at is null for update;
    if not found then raise exception 'Registre a avaliação antes da publicação.'; end if;
    if p_independent is distinct from true or p_scores is null or cardinality(p_scores)<>4
       or array_position(p_scores,null) is not null or p_scores[1] not between 0 and 20
       or p_scores[2] not between 0 and 20 or p_scores[3] not between 0 and 20 or p_scores[4] not between 0 and 40
       or length(btrim(coalesce(p_notes,''))) not between 20 and 6000 then
      raise exception 'Preencha as quatro notas, a justificativa e a declaração de independência.';
    end if;
    perform pg_advisory_xact_lock(20261216,52);
    select count(*) into sample_count from private.bv_verbena_calibration;
    insert into private.bv_verbena_calibration(submission_id,reviewer_id,teacher_scores,teacher_notes,sample_group)
    values(p_id,actor,p_scores,btrim(p_notes),
      case when sample_count<5 then 'calibration' when sample_count<25 then 'validation' else 'monitoring' end)
    on conflict (submission_id) do nothing;
  elsif p_action<>'detail' then
    raise exception 'Ação inválida.';
  end if;

  -- Reuse only the initial AI snapshot of the same rubric, independently of edits to the draft.
  update private.bv_verbena_calibration v
  set ai_state='ready',ai_competencies=snap.competencies,ai_notes=snap.general_feedback
  from private.bv_luna_real_snapshot_v1 snap
  where v.submission_id=p_id and snap.submission_id=p_id and v.ai_state='waiting'
    and snap.competencies->>'_rubric'='verbena-aparecida-01-2026';
  select * into review from private.bv_verbena_calibration where submission_id=p_id;
  if item.status<>'submitted' and review.submission_id is null then
    raise exception 'As notas já publicadas ficam no histórico de correções.';
  end if;
  return jsonb_build_object('submission',to_jsonb(item),'review',
    case when review.submission_id is not null then to_jsonb(review)-'reviewer_id'
      || jsonb_build_object('can_generate',review.reviewer_id=actor) end);
end;
$$;

create function public.bv_verbena_calibration_review(
  p_action text, p_id uuid default null, p_scores integer[] default null,
  p_notes text default null, p_independent boolean default false
) returns jsonb language sql security invoker set search_path = ''
as $$select private.bv_verbena_calibration_review(p_action,p_id,p_scores,p_notes,p_independent)$$;

revoke execute on function private.bv_verbena_calibration_review(text,uuid,integer[],text,boolean),
  public.bv_verbena_calibration_review(text,uuid,integer[],text,boolean) from public, anon, authenticated;
grant execute on function private.bv_verbena_calibration_review(text,uuid,integer[],text,boolean),
  public.bv_verbena_calibration_review(text,uuid,integer[],text,boolean) to authenticated;

create function public.bv_verbena_calibration_worker(
  p_action text, p_id uuid default null, p_actor uuid default null,
  p_competencies jsonb default null, p_notes text default null
) returns integer language plpgsql security invoker set search_path = ''
as $$
declare
  used integer;
  affected integer;
begin
  if p_action in ('count','claim') then
    if p_action='claim' then perform pg_advisory_xact_lock(20261216,53); end if;
    select count(*) into used from private.bv_verbena_calibration
      where ai_attempted_at>=date_trunc('day',now(),'UTC');
    if p_action='count' then return used; end if;
    if used+(select count(*) from public.ai_generation_attempts
      where attempted_at>=date_trunc('day',now(),'UTC'))>=40 then return -1; end if;

    update private.bv_verbena_calibration v set ai_state='running',ai_attempted_at=clock_timestamp()
    where v.submission_id=p_id and v.reviewer_id=p_actor and v.ai_state='waiting'
      and exists(select 1 from public.submissions s join public.assignments a on a.id=s.assignment_id
        where s.id=v.submission_id and s.status='submitted' and s.archived_at is null and a.published
          and a.archived_at is null and a.writing_genre='dissertacao'
          and a.classroom_id='23ad2e79-e08e-4124-83c5-7912f5f66457'
          and a.course_id='20bf2f22-6eb8-4537-a8b0-59e0163b1988');
  elsif p_action in ('finish','fail') then
    if p_action='finish' then perform private.bv_verbena_review_total(p_competencies); end if;
    update private.bv_verbena_calibration
      set ai_state=case when p_action='finish' then 'ready' else 'failed' end,
        ai_competencies=case when p_action='finish' then p_competencies end,
        ai_notes=case when p_action='finish' then left(p_notes,3000) end
      where submission_id=p_id and reviewer_id=p_actor and ai_state='running';
  else
    raise exception 'Ação inválida.';
  end if;
  get diagnostics affected = row_count;
  return affected;
end;
$$;
revoke execute on function public.bv_verbena_calibration_worker(text,uuid,uuid,jsonb,text) from public,anon,authenticated;
grant execute on function public.bv_verbena_calibration_worker(text,uuid,uuid,jsonb,text) to service_role;
grant select, update on private.bv_verbena_calibration to service_role;
grant execute on function private.bv_verbena_review_total(jsonb) to service_role;
