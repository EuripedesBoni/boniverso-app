alter table public.submissions
  add column archived_for_retry boolean not null default false;

create unique index bv_submissions_one_active_attempt
  on public.submissions (assignment_id, user_id) where archived_at is null;

create table private.bv_essay_retries (
  id uuid primary key default gen_random_uuid(),
  assignment_id uuid not null references public.assignments(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete restrict,
  previous_submission_id uuid not null unique references public.submissions(id) on delete restrict,
  opened_by uuid not null references auth.users(id) on delete restrict,
  opened_at timestamptz not null default now(),
  reason text not null check (char_length(reason) between 6 and 400),
  channel text not null check (channel in ('central', 'supabase_sql')),
  new_submission_id uuid unique references public.submissions(id) on delete restrict,
  used_at timestamptz,
  check ((new_submission_id is null) = (used_at is null))
);

alter table private.bv_essay_retries enable row level security;
revoke all on private.bv_essay_retries from public, anon, authenticated, service_role;
create unique index bv_essay_retries_one_pending
  on private.bv_essay_retries (assignment_id, user_id) where used_at is null;
create index bv_essay_retries_student on private.bv_essay_retries (user_id, assignment_id);
create index bv_essay_retries_recent on private.bv_essay_retries (opened_at desc, id desc);

-- Account and enrollment checks also run when the sender rechecks the recipient.
create function private.bv_essay_retry_course_access(p_user uuid, p_course uuid)
returns boolean language sql stable set search_path = ''
as $$
  select exists (
    select 1 from public.courses c
    where c.id = p_course and c.published and c.deleted_at is null and (
      exists (
        select 1 from public.enrollments e
        where e.user_id = p_user and e.course_id = c.id and (e.valid_until is null or e.valid_until > now())
      ) or (c.visibility <> 'private' and (
        c.is_free or exists (
          select 1 from public.subscriptions s
          where s.user_id = p_user and s.status = 'active' and s.valid_until > now()
            and (s.plan_id = c.required_plan or s.plan_id = 'prime')
        )
      ))
    )
  );
$$;

create function private.bv_essay_retry_target_allowed(p_user uuid, p_assignment uuid)
returns boolean language sql stable set search_path = ''
as $$
  select exists (
    select 1 from auth.users u
    join public.assignments a on a.id = p_assignment
    join public.courses c on c.id = a.course_id and c.published and c.deleted_at is null
    where u.id = p_user and u.deleted_at is null and u.email_confirmed_at is not null
      and nullif(btrim(u.email), '') is not null
      and coalesce(u.banned_until, '-infinity'::timestamptz) < now()
      and a.published and a.archived_at is null
      and not exists (select 1 from private.staff_members sm where sm.user_id = u.id)
      and not exists (select 1 from private.bv_course_only_accounts ca where ca.user_id = u.id)
      and not exists (
        select 1 from private.bv_student_account_control_v1 ac
        where ac.user_id = u.id and ac.status in ('blocked', 'deleted')
      )
      and case when a.classroom_id is null then private.bv_essay_retry_course_access(u.id, a.course_id)
      else exists (
        select 1 from public.classrooms cl
        join public.classroom_memberships m on m.classroom_id = cl.id and m.user_id = u.id
        where cl.id = a.classroom_id and cl.is_active and cl.deleted_at is null and m.status = 'active'
          and (cl.paid_course_id is null or private.bv_essay_retry_course_access(u.id, cl.paid_course_id))
          and (a.section_id is null or (m.section_id = a.section_id and exists (
            select 1 from public.classroom_sections sec where sec.id = a.section_id and sec.is_active
          )))
      ) end
  );
$$;

create function private.bv_essay_retry_available(p_assignment uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and private.bv_account_access_allowed_v1()
    and exists (
      select 1 from private.bv_essay_retries r
      where r.user_id = auth.uid() and r.assignment_id = p_assignment and r.used_at is null
    )
    and private.bv_essay_retry_target_allowed(auth.uid(), p_assignment);
$$;

create policy bv_submissions_retry_insert on public.submissions
  for insert to authenticated with check (
    user_id = (select auth.uid()) and status = 'submitted'
    and score is null and feedback is null and competencies is null and graded_at is null
    and private.bv_essay_retry_available(assignment_id)
  );

create policy bv_essay_pdf_retry_upload on storage.objects
  for insert to authenticated with check (
    case when bucket_id = 'boniverso-essays'
      and (storage.foldername(name))[1] = (select auth.uid())::text
      and (storage.foldername(name))[2] ~ '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
      and name ~ '^[a-f0-9-]{36}/[a-f0-9-]{36}/[a-f0-9-]{36}[.]pdf$'
    then private.bv_essay_retry_available(((storage.foldername(name))[2])::uuid)
    else false end
  );

create function private.bv_lock_essay_pair(p_assignment uuid, p_user uuid)
returns void language sql set search_path = ''
as $$
  select pg_advisory_xact_lock(hashtextextended(p_assignment::text || ':' || p_user::text, 0));
$$;

create function private.bv_guard_retry_insert()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null or auth.uid() is distinct from new.user_id then
    raise exception 'O envio deve ser feito pelo próprio aluno.' using errcode = '42501';
  end if;
  perform private.bv_lock_essay_pair(new.assignment_id, new.user_id);
  if exists (
    select 1 from public.submissions s
    where s.assignment_id = new.assignment_id and s.user_id = new.user_id and s.archived_at is null
  ) then
    raise exception 'Já existe uma entrega ativa para esta proposta.' using errcode = '23505';
  end if;
  if exists (
    select 1 from private.bv_essay_retries r
    where r.assignment_id = new.assignment_id and r.user_id = new.user_id
  ) and not private.bv_essay_retry_available(new.assignment_id) then
    raise exception 'Esta redação exige uma nova autorização individual.' using errcode = '42501';
  end if;
  return new;
end;
$$;

create function private.bv_consume_essay_retry()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  update private.bv_essay_retries
  set used_at = now(), new_submission_id = new.id
  where assignment_id = new.assignment_id and user_id = new.user_id and used_at is null;
  return new;
end;
$$;

create trigger bv_guard_retry_insert before insert on public.submissions
  for each row execute function private.bv_guard_retry_insert();
create trigger bv_consume_essay_retry after insert on public.submissions
  for each row execute function private.bv_consume_essay_retry();

create or replace function public.bv_guard_submission_archive_v1()
returns trigger language plpgsql set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.archived_at is not null or new.archived_by is not null or new.archive_reason is not null or new.archived_for_retry then
      raise exception 'Nova redação não pode ser criada como arquivada.';
    end if;
    return new;
  end if;

  if (new.id, new.user_id, new.assignment_id) is distinct from (old.id, old.user_id, old.assignment_id) then
    raise exception 'A identificação de uma entrega não pode ser alterada.';
  end if;
  if old.archived_for_retry and new is distinct from old then
    raise exception 'A entrega anterior está preservada no histórico de novos envios.';
  end if;

  if (new.archived_at, new.archived_by, new.archive_reason, new.archived_for_retry)
      is distinct from (old.archived_at, old.archived_by, old.archive_reason, old.archived_for_retry) then
    if new.archived_for_retry then
      if current_user <> 'postgres' or new.archived_at is null or new.archived_by is null then
        raise exception 'Use a função Autorizar novo envio.' using errcode = '42501';
      end if;
      if not exists (
        select 1 from private.bv_essay_retries r
        where r.previous_submission_id = old.id and r.opened_by = new.archived_by
          and r.reason = new.archive_reason and r.used_at is null
      ) then
        raise exception 'Autorização individual não encontrada.' using errcode = '42501';
      end if;
    elsif (select public.current_staff_role()) is distinct from 'admin' then
      raise exception 'Apenas administrador pode excluir ou restaurar redações.' using errcode = '42501';
    end if;
  end if;
  if old.archived_at is not null and
      (new.status, new.score, new.feedback, new.competencies, new.graded_at)
        is distinct from (old.status, old.score, old.feedback, old.competencies, old.graded_at) then
    raise exception 'Restaure a redação antes de alterar sua correção.';
  end if;
  if (new.archived_at is null) is distinct from (new.archived_by is null) then
    raise exception 'Registro de arquivamento inconsistente.';
  end if;
  return new;
end;
$$;

create function private.bv_guard_retry_review()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare v_submission uuid;
begin
  if tg_op = 'UPDATE' and new.submission_id is distinct from old.submission_id then
    raise exception 'Uma correção pertence à entrega original.';
  end if;
  v_submission := case when tg_op = 'INSERT' then new.submission_id else old.submission_id end;
  -- Serialize draft edits with archival of the original delivery.
  perform 1 from public.submissions s where s.id = v_submission for share;
  if exists (select 1 from public.submissions s where s.id = v_submission and s.archived_for_retry) then
    raise exception 'A correção anterior está preservada no histórico de novos envios.';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$$;

create trigger bv_guard_retry_review before insert or update or delete on public.ai_review_drafts
  for each row execute function private.bv_guard_retry_review();

alter table public.boniverso_notices drop constraint boniverso_notices_event_type_check;
alter table public.boniverso_notices add constraint boniverso_notices_event_type_check check (
  event_type in ('proposal_new', 'proposal_updated', 'feedback_published', 'announcement',
                 'lesson_new', 'message_new', 'repertoire_new', 'luna_review_ready', 'essay_retry_opened')
);
alter table public.boniverso_notices add constraint bv_essay_retry_notice_scope check (
  event_type <> 'essay_retry_opened' or
  (audience = 'user' and recipient_user is not null and assignment_id is not null and submission_id is null)
);

create function private.bv_open_essay_retry(p_submission uuid, p_reason text, p_actor uuid, p_channel text)
returns uuid language plpgsql set search_path = ''
as $$
declare
  v_submission public.submissions%rowtype;
  v_reason text := regexp_replace(coalesce(p_reason, ''), '^[[:space:]]+|[[:space:]]+$', '', 'g');
  v_id uuid;
  v_title text;
begin
  if char_length(v_reason) not between 6 and 400 then
    raise exception 'Informe uma justificativa de 6 a 400 caracteres.';
  end if;

  select * into v_submission from public.submissions where id = p_submission;
  if not found then raise exception 'Envio não encontrado.'; end if;
  perform private.bv_lock_essay_pair(v_submission.assignment_id, v_submission.user_id);
  select * into strict v_submission from public.submissions where id = p_submission for update;

  -- Network retries of the same admin action return the original record.
  select id into v_id from private.bv_essay_retries where previous_submission_id = p_submission;
  if found then return v_id; end if;
  if v_submission.archived_at is not null then
    raise exception 'Selecione um envio ativo para autorizar a nova tentativa.';
  end if;
  if not private.bv_essay_retry_target_allowed(v_submission.user_id, v_submission.assignment_id) then
    raise exception 'O aluno precisa ter conta ativa, e-mail confirmado e acesso à proposta publicada.';
  end if;

  insert into private.bv_essay_retries(assignment_id, user_id, previous_submission_id, opened_by, reason, channel)
    values(v_submission.assignment_id, v_submission.user_id, p_submission, p_actor, v_reason, p_channel)
    returning id into v_id;
  update public.submissions set archived_at = now(), archived_by = p_actor,
    archive_reason = v_reason, archived_for_retry = true where id = p_submission;
  insert into private.bv_submission_archive_audit_v1(submission_id, actor_id, action, reason)
    values(p_submission, p_actor, 'archive', v_reason);

  select title into v_title from public.assignments where id = v_submission.assignment_id;
  insert into public.boniverso_notices(id, event_type, audience, recipient_user, assignment_id, title, body)
    values(v_id, 'essay_retry_opened', 'user', v_submission.user_id, v_submission.assignment_id,
      'Novo envio autorizado: ' || left(v_title, 125),
      'Você recebeu uma nova tentativa para esta redação. Acesse a proposta com sua conta para enviar.');
  if not exists (select 1 from private.bv_essay_email_deliveries d where d.notice_id = v_id and d.user_id = v_submission.user_id) then
    raise exception 'Não foi possível incluir o aviso individual na fila de e-mail.';
  end if;
  return v_id;
end;
$$;

create function private.bv_admin_open_essay_retry(p_submission uuid, p_reason text)
returns uuid language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null or private.current_staff_role() is distinct from 'admin' then
    raise exception 'Administrador com verificação em duas etapas necessário.' using errcode = '42501';
  end if;
  return private.bv_open_essay_retry(p_submission, p_reason, auth.uid(), 'central');
end;
$$;

create function public.bv_admin_open_essay_retry(p_submission uuid, p_reason text)
returns uuid language sql set search_path = ''
as $$ select private.bv_admin_open_essay_retry(p_submission, p_reason); $$;

create function private.bv_admin_essay_retry_history(p_offset integer)
returns table (id uuid, student_name text, assignment_title text, previous_submission_id uuid,
  previous_score numeric, max_points integer, opened_by_name text, opened_at timestamptz,
  reason text, channel text, used_at timestamptz, email_status text)
language plpgsql stable security definer set search_path = ''
as $$
begin
  if auth.uid() is null or private.current_staff_role() is distinct from 'admin' then
    raise exception 'Administrador com verificação em duas etapas necessário.' using errcode = '42501';
  end if;
  return query
    select r.id, coalesce(nullif(btrim(p.full_name), ''), p.display_name, 'Aluno'),
      a.title, r.previous_submission_id, s.score, a.max_points,
      coalesce(nullif(btrim(actor.full_name), ''), actor.display_name, 'Administrador'),
      r.opened_at, r.reason, r.channel, r.used_at, d.state
    from private.bv_essay_retries r
    join public.assignments a on a.id = r.assignment_id
    join public.submissions s on s.id = r.previous_submission_id
    left join public.profiles p on p.id = r.user_id
    left join public.profiles actor on actor.id = r.opened_by
    left join private.bv_essay_email_deliveries d on d.notice_id = r.id and d.user_id = r.user_id
    order by r.opened_at desc, r.id desc
    limit 26 offset greatest(coalesce(p_offset, 0), 0);
end;
$$;

create function public.bv_admin_essay_retry_history(p_offset integer default 0)
returns table (id uuid, student_name text, assignment_title text, previous_submission_id uuid,
  previous_score numeric, max_points integer, opened_by_name text, opened_at timestamptz,
  reason text, channel text, used_at timestamptz, email_status text)
language sql stable set search_path = ''
as $$ select * from private.bv_admin_essay_retry_history(p_offset); $$;

create function private.bv_my_essay_retries()
returns table (assignment_id uuid, previous_submission_id uuid, used_at timestamptz, available boolean)
language sql stable security definer set search_path = ''
as $$
  select r.assignment_id, r.previous_submission_id, r.used_at,
    r.used_at is null and private.bv_essay_retry_available(r.assignment_id)
  from private.bv_essay_retries r
  where r.user_id = (select auth.uid()) and (select private.bv_account_access_allowed_v1())
    and not (select private.bv_my_course_only())
  order by r.opened_at desc, r.id desc;
$$;

create function public.bv_my_essay_retries()
returns table (assignment_id uuid, previous_submission_id uuid, used_at timestamptz, available boolean)
language sql stable set search_path = ''
as $$ select * from private.bv_my_essay_retries(); $$;

revoke execute on function
  private.bv_essay_retry_course_access(uuid, uuid), private.bv_essay_retry_target_allowed(uuid, uuid),
  private.bv_lock_essay_pair(uuid, uuid), private.bv_guard_retry_insert(),
  private.bv_consume_essay_retry(), private.bv_guard_retry_review(), private.bv_open_essay_retry(uuid, text, uuid, text),
  private.bv_essay_retry_available(uuid), private.bv_admin_open_essay_retry(uuid, text),
  public.bv_admin_open_essay_retry(uuid, text),
  private.bv_admin_essay_retry_history(integer), public.bv_admin_essay_retry_history(integer),
  private.bv_my_essay_retries(), public.bv_my_essay_retries()
  from public, anon, authenticated, service_role;

grant execute on function private.bv_essay_retry_available(uuid), private.bv_admin_open_essay_retry(uuid, text),
  public.bv_admin_open_essay_retry(uuid, text),
  private.bv_admin_essay_retry_history(integer), public.bv_admin_essay_retry_history(integer),
  private.bv_my_essay_retries(), public.bv_my_essay_retries() to authenticated;

CREATE OR REPLACE FUNCTION private.bv_essay_email_recipients(p_notice_id uuid)
 RETURNS TABLE(user_id uuid, email text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select distinct u.id, u.email::text
  from public.boniverso_notices n
  join public.assignments a on a.id = n.assignment_id
  join public.courses c on c.id = a.course_id
  join lateral (
    select e.user_id from public.enrollments e
      where a.classroom_id is null and e.course_id = c.id and (e.valid_until is null or e.valid_until > now())
    union
    select m.user_id from public.classroom_memberships m
      where m.classroom_id = a.classroom_id and m.status = 'active'
  ) members on true
  join auth.users u on u.id = members.user_id
  where n.id = p_notice_id
    and a.published and a.archived_at is null and c.published and c.deleted_at is null
    and u.email_confirmed_at is not null and nullif(trim(u.email), '') is not null
    and coalesce(u.banned_until, '-infinity'::timestamptz) < now()
    and u.deleted_at is null
    and not exists (select 1 from private.staff_members s where s.user_id = u.id)
    and not exists (
      select 1 from private.bv_student_account_control_v1 ac
      where ac.user_id = u.id and ac.status in ('blocked','deleted')
    )
    and (
      (n.event_type in ('proposal_new', 'proposal_updated') and
        ((n.audience = 'classroom' and n.classroom_id = a.classroom_id and a.section_id is null)
        or (n.audience = 'section' and n.section_id = a.section_id)
        or (n.audience = 'course' and n.course_id = a.course_id and a.classroom_id is null)))
      or
      (n.event_type = 'feedback_published' and n.audience = 'user' and n.recipient_user = u.id and exists (
        select 1 from public.submissions s
        where s.id = n.submission_id and s.assignment_id = a.id and s.user_id = u.id
          and s.status = 'graded' and s.archived_at is null
      ))
    )
    and (a.classroom_id is null or exists (
      select 1 from public.classrooms cl
      join public.classroom_memberships m on m.classroom_id = cl.id
      where cl.id = a.classroom_id and cl.is_active and cl.deleted_at is null
        and m.user_id = u.id and m.status = 'active' and
          (cl.paid_course_id is null or exists (
            select 1 from public.enrollments p where p.user_id = u.id and p.course_id = cl.paid_course_id
              and (p.valid_until is null or p.valid_until > now())
          ))
        and (a.section_id is null or (m.section_id = a.section_id and exists (
          select 1 from public.classroom_sections sec where sec.id = a.section_id and sec.is_active
        )))
    ))
  union
  select u.id, u.email::text
  from public.boniverso_notices n
  join private.bv_essay_retries r on r.id = n.id and r.assignment_id = n.assignment_id
    and r.user_id = n.recipient_user
  join auth.users u on u.id = r.user_id
  where n.id = p_notice_id and n.event_type = 'essay_retry_opened' and n.audience = 'user'
    and private.bv_essay_retry_target_allowed(r.user_id, r.assignment_id)
  union
  select g.user_id,g.email from private.bv_content_notice_recipients(p_notice_id) g;
$function$;

CREATE OR REPLACE FUNCTION private.bv_essay_email_enqueue_notice()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.event_type in ('proposal_new','proposal_updated','feedback_published','lesson_new','repertoire_new','essay_retry_opened') then
    perform private.bv_essay_email_enqueue(new.id);
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.bv_published_essay_report_v1(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare s record; d record; actor uuid:=auth.uid();
begin
 if actor is null or not private.bv_account_access_allowed_v1() or public.bv_my_course_only() then raise exception 'Acesso não autorizado' using errcode='42501'; end if;
 select sub.id,sub.user_id,sub.status,sub.archived_for_retry,sub.score,sub.feedback,sub.competencies,sub.graded_at,sub.submitted_at,sub.body,sub.attachment_path,sub.attachment_name,a.title,a.writing_genre,a.max_points,c.title as course_title,p.display_name
 into s from public.submissions sub join public.assignments a on a.id=sub.assignment_id join public.courses c on c.id=a.course_id left join public.profiles p on p.id=sub.user_id
 where sub.id=p_submission_id and (sub.archived_at is null or sub.archived_for_retry) and (sub.user_id=actor or private.is_staff());
 if not found then raise exception 'Entrega indisponível' using errcode='42501'; end if;
 if s.status='graded' then
 select general_feedback,improvements into d from public.ai_review_drafts where submission_id=s.id and review_state='published' and competencies=s.competencies;
 return to_jsonb(s)||jsonb_build_object('general_feedback',d.general_feedback,'improvements',d.improvements);
 end if;
 return to_jsonb(s)-'score'-'feedback'-'competencies'-'graded_at';
end $function$;
