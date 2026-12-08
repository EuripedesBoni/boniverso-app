create or replace function private.bv_essay_email_recipients(p_notice_id uuid)
returns table(user_id uuid, email text)
language sql stable security definer set search_path = '' as $$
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
    ));
$$;

grant select, update on private.bv_essay_email_deliveries to service_role;

create function private.bv_essay_email_enqueue_notice()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.event_type in ('proposal_new','proposal_updated','feedback_published') then
    perform private.bv_essay_email_enqueue(new.id);
  end if;
  return new;
end;
$$;
revoke all on function private.bv_essay_email_enqueue_notice() from public, anon, authenticated;
create trigger bv_essay_email_enqueue
after insert on public.boniverso_notices
for each row execute function private.bv_essay_email_enqueue_notice();

select cron.schedule('boniverso-essay-email-notices', '*/5 * * * *', $command$
  select net.http_post(
    url := 'https://opzchnufngyegggkpdcn.supabase.co/functions/v1/boniverso-email-notices',
    headers := jsonb_build_object('Content-Type','application/json','x-bv-cron',
      (select decrypted_secret from vault.decrypted_secrets where name = 'bv_external_cron_v1')),
    body := '{"action":"dispatch"}'::jsonb, timeout_milliseconds := 60000
  )
  where exists (select 1 from private.bv_essay_email_deliveries
    where (state = 'queued' and next_try_at <= now())
       or (state = 'sending' and updated_at < now() - interval '5 minutes'));
$command$);
