-- Individual writing access for an existing course-only account.
-- Authorizations are provisioned in the private table, outside the public repository.
create table private.bv_course_only_writing_access (
  user_id uuid primary key references private.bv_course_only_accounts(user_id) on delete cascade,
  classroom_id uuid not null references public.classrooms(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade
);

alter table private.bv_course_only_writing_access enable row level security;
revoke all on table private.bv_course_only_writing_access from public, anon, authenticated, service_role;

-- Resolve only the current account's authorized scope and recheck live enrollment.
create function private.bv_my_course_only_writing_scope()
returns table (classroom_id uuid, course_id uuid, section_id uuid)
language sql stable security definer set search_path = ''
as $$
  select g.classroom_id, g.course_id, sec.id
  from private.bv_course_only_writing_access g
  join public.classrooms cl
    on cl.id = g.classroom_id and cl.paid_course_id = g.course_id
    and cl.is_active and cl.deleted_at is null
  join public.courses c on c.id = g.course_id and c.published and c.deleted_at is null
  join public.classroom_memberships m
    on m.classroom_id = g.classroom_id and m.user_id = g.user_id and m.status = 'active'
  left join public.classroom_sections sec
    on sec.id = m.section_id and sec.classroom_id = g.classroom_id
    and sec.is_active and sec.deleted_at is null
  where g.user_id = (select auth.uid())
    and (select private.bv_account_access_allowed_v1())
    and exists (
      select 1 from public.enrollments e
      where e.user_id = g.user_id and e.course_id = g.course_id
        and (e.valid_until is null or e.valid_until > now())
    );
$$;

create function public.bv_my_course_only_writing_access()
returns boolean
language sql stable set search_path = ''
as $$
  select exists (select 1 from private.bv_my_course_only_writing_scope());
$$;

revoke execute on function private.bv_my_course_only_writing_scope(),
  public.bv_my_course_only_writing_access() from public, anon, authenticated, service_role;
grant execute on function private.bv_my_course_only_writing_scope(),
  public.bv_my_course_only_writing_access() to authenticated;

alter policy bv_course_only_renata on public.assignments
  using (
    not (select private.bv_my_course_only())
    or (published and archived_at is null and exists (
      select 1 from private.bv_my_course_only_writing_scope() scope
      where scope.classroom_id = assignments.classroom_id and scope.course_id = assignments.course_id
        and (assignments.section_id is null or scope.section_id = assignments.section_id)
    ))
  )
  with check (not (select private.bv_my_course_only()));

alter policy bv_course_only_renata on public.boniverso_weekly_repertoires
  using (
    not (select private.bv_my_course_only())
    or (published and exists (
      select 1 from private.bv_my_course_only_writing_scope() scope
      where scope.classroom_id = boniverso_weekly_repertoires.classroom_id
        and (boniverso_weekly_repertoires.section_id is null
          or scope.section_id = boniverso_weekly_repertoires.section_id)
    ))
  )
  with check (not (select private.bv_my_course_only()));

-- Storage's read policy also references submissions. Use an ownership-only
-- lookup here to avoid recursive RLS between the two tables.
create function private.bv_my_course_only_essay_pdf_exists(p_path text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from storage.objects o
    where o.bucket_id = 'boniverso-essays' and o.name = p_path
      and o.owner_id = (select auth.uid())::text
  );
$$;

revoke execute on function private.bv_my_course_only_essay_pdf_exists(text)
  from public, anon, authenticated, service_role;
grant execute on function private.bv_my_course_only_essay_pdf_exists(text) to authenticated;

-- A visible assignment already passed both the scope and the original access policies.
-- The existing submission policies still enforce fresh, ungraded, on-time student inserts.
alter policy bv_course_only_renata on public.submissions
  using (
    not (select private.bv_my_course_only())
    or (user_id = (select auth.uid()) and archived_at is null
      and exists (select 1 from public.assignments a where a.id = submissions.assignment_id))
  )
  with check (
    not (select private.bv_my_course_only())
    or (user_id = (select auth.uid())
      and exists (select 1 from public.assignments a where a.id = submissions.assignment_id)
      and (attachment_path is null or private.bv_my_course_only_essay_pdf_exists(attachment_path)))
  );

create policy bv_course_only_writing_pdf_upload on storage.objects
  as restrictive for insert to authenticated
  with check (
    bucket_id <> 'boniverso-essays'
    or not (select private.bv_my_course_only())
    or (
      (storage.foldername(name))[1] = (select auth.uid())::text
      and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/[0-9a-f-]{36}[.]pdf$'
      and exists (
        select 1 from public.assignments a
        where a.id::text = (storage.foldername(objects.name))[2]
          and (a.due_at is null or a.due_at > now())
      )
    )
  );

-- The report uses definer privileges to read published feedback details.
-- Apply the same scope explicitly before returning any private data.
create or replace function private.bv_published_essay_report_v1(p_submission_id uuid)
returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  s record;
  d record;
  actor uuid := auth.uid();
begin
  if actor is null or not private.bv_account_access_allowed_v1() then
    raise exception 'Acesso não autorizado' using errcode = '42501';
  end if;

  select sub.id, sub.user_id, sub.status, sub.archived_for_retry, sub.score, sub.feedback,
    sub.competencies, sub.graded_at, sub.submitted_at, sub.body, sub.attachment_path,
    sub.attachment_name, a.title, a.writing_genre, a.max_points, c.title as course_title, p.display_name
  into s
  from public.submissions sub
  join public.assignments a on a.id = sub.assignment_id
  join public.courses c on c.id = a.course_id
  left join public.profiles p on p.id = sub.user_id
  where sub.id = p_submission_id
    and (sub.archived_at is null or sub.archived_for_retry)
    and (sub.user_id = actor or private.is_staff())
    and (
      not private.bv_my_course_only()
      or (sub.user_id = actor and sub.archived_at is null and a.published and a.archived_at is null
        and exists (
          select 1 from private.bv_my_course_only_writing_scope() scope
          where scope.classroom_id = a.classroom_id and scope.course_id = a.course_id
            and (a.section_id is null or scope.section_id = a.section_id)
        ))
    );

  if not found then
    raise exception 'Entrega indisponível' using errcode = '42501';
  end if;
  if s.status = 'graded' then
    select general_feedback, improvements into d
    from public.ai_review_drafts
    where submission_id = s.id and review_state = 'published' and competencies = s.competencies;
    return to_jsonb(s) || jsonb_build_object('general_feedback', d.general_feedback, 'improvements', d.improvements);
  end if;
  return to_jsonb(s) - 'score' - 'feedback' - 'competencies' - 'graded_at';
end;
$$;
