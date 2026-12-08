create table private.bv_essay_email_deliveries (
  id uuid primary key default gen_random_uuid(),
  notice_id uuid not null references public.boniverso_notices(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  state text not null default 'queued' check (state in ('queued','sending','accepted','failed','unknown','skipped')),
  attempts integer not null default 0,
  next_try_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  provider_status integer,
  provider_id text,
  unique (notice_id, user_id)
);
alter table private.bv_essay_email_deliveries enable row level security;
revoke all on private.bv_essay_email_deliveries from public, anon, authenticated;
create index bv_essay_email_deliveries_ready on private.bv_essay_email_deliveries(next_try_at, id)
  where state = 'queued';

create function private.bv_essay_email_recipients(p_notice_id uuid)
returns table(user_id uuid, email text)
language sql stable set search_path = '' as $$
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
    ));
$$;

create function private.bv_essay_email_enqueue(p_notice_id uuid)
returns integer language sql set search_path = '' as $$
  with inserted as (
    insert into private.bv_essay_email_deliveries (notice_id, user_id)
      select p_notice_id, r.user_id from private.bv_essay_email_recipients(p_notice_id) r
      on conflict (notice_id, user_id) do nothing
      returning 1
  )
  select count(*)::integer from inserted;
$$;

create function public.bv_essay_email_claim(p_notice_id uuid default null)
returns table(delivery_id uuid, notice_id uuid, recipient text, event_type text,
              assignment_title text, due_at timestamptz, has_pdf boolean)
language plpgsql set search_path = '' as $$
begin
  update private.bv_essay_email_deliveries q set state = 'unknown', updated_at = now()
    where q.state = 'sending' and q.updated_at < now() - interval '5 minutes';
  return query
  with picked as (
    select q.id, q.notice_id, q.user_id
    from private.bv_essay_email_deliveries q
    where q.state = 'queued' and q.next_try_at <= now()
      and (p_notice_id is null or q.notice_id = p_notice_id)
    order by q.next_try_at, q.id limit 20 for update skip locked
  ),
  checked as (
    select p.*, r.email from picked p
    left join lateral (
      select eligible.email from private.bv_essay_email_recipients(p.notice_id) eligible
      where eligible.user_id = p.user_id
    ) r on true
  ),
  claimed as (
    update private.bv_essay_email_deliveries q
    set state = case when p.email is null then 'skipped' else 'sending' end,
        attempts = q.attempts + 1, updated_at = now()
    from checked p where q.id = p.id
    returning q.id, q.notice_id, p.email
  )
  select d.id, d.notice_id, d.email, n.event_type, a.title, a.due_at,
         a.collection_pdf_path is not null
  from claimed d
  join public.boniverso_notices n on n.id = d.notice_id
  join public.assignments a on a.id = n.assignment_id
  where d.email is not null;
end;
$$;

create function public.bv_essay_email_finish(p_delivery_id uuid, p_status integer, p_message_id text)
returns boolean language plpgsql set search_path = '' as $$
begin
  update private.bv_essay_email_deliveries q
  set state = case
      when p_status between 200 and 299 then 'accepted'
      when p_status = 429 and q.attempts < 4 then 'queued'
      when p_status is null or p_status >= 500 then 'unknown'
      else 'failed'
    end,
    provider_id = case when p_status between 200 and 299 then left(p_message_id, 255) else null end,
    provider_status = p_status, updated_at = now(), next_try_at = now() + q.attempts * interval '2 minutes'
  where q.id = p_delivery_id and q.state = 'sending';
  return found;
end;
$$;

revoke all on function private.bv_essay_email_recipients(uuid), private.bv_essay_email_enqueue(uuid)
  from public, anon, authenticated;
grant execute on function private.bv_essay_email_recipients(uuid) to service_role;
revoke all on function public.bv_essay_email_claim(uuid), public.bv_essay_email_finish(uuid,integer,text)
  from public, anon, authenticated;
grant execute on function public.bv_essay_email_claim(uuid), public.bv_essay_email_finish(uuid,integer,text)
  to service_role;
