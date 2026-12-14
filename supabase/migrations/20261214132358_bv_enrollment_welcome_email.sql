set local lock_timeout = '3s';
-- Queue only new access grants. All changes to the queue commit with the enrollment.
create table private.bv_enrollment_email_deliveries (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  grant_xid xid8 not null default pg_current_xact_id(),
  created_at timestamptz not null default clock_timestamp(),
  updated_at timestamptz not null default now(),
  next_try_at timestamptz not null default now(),
  state text not null default 'queued'
    check (state in ('queued','awaiting_confirmation','sending','accepted','failed','unknown','skipped')),
  attempts integer not null default 0,
  provider_status integer,
  provider_id text,
  detail text,
  attempt_log jsonb not null default '[]'::jsonb,
  unique (user_id, grant_xid)
);

create table private.bv_enrollment_email_targets (
  delivery_id uuid not null references private.bv_enrollment_email_deliveries(id) on delete cascade,
  kind text not null check (kind in ('course','classroom')),
  scope_id uuid not null,
  section_id uuid,
  label text not null,
  primary key (delivery_id, kind, scope_id)
);

alter table private.bv_enrollment_email_deliveries enable row level security;
alter table private.bv_enrollment_email_targets enable row level security;
revoke all on private.bv_enrollment_email_deliveries, private.bv_enrollment_email_targets
  from public, anon, authenticated, service_role;

create index bv_enrollment_email_pending on private.bv_enrollment_email_deliveries(next_try_at, id)
  where state in ('queued','awaiting_confirmation');
create index bv_enrollment_email_active_lease on private.bv_enrollment_email_deliveries(updated_at)
  where state = 'sending';
create index bv_enrollment_email_recent on private.bv_enrollment_email_deliveries(created_at desc, id desc);

create function private.bv_queue_enrollment_email(
  p_user uuid, p_kind text, p_scope uuid, p_section uuid, p_label text
) returns void
language plpgsql set search_path = '' as $$
declare
  delivery uuid;
begin
  if nullif(btrim(p_label), '') is null or exists (
    select 1 from private.staff_members where user_id = p_user
  ) then
    return;
  end if;

  insert into private.bv_enrollment_email_deliveries(user_id)
    values (p_user)
    on conflict (user_id, grant_xid) do nothing
    returning id into delivery;
  if delivery is null then
    select id into delivery from private.bv_enrollment_email_deliveries
    where user_id = p_user and grant_xid = pg_current_xact_id();
  end if;

  insert into private.bv_enrollment_email_targets(delivery_id, kind, scope_id, section_id, label)
    values (delivery, p_kind, p_scope, p_section, left(p_label, 250))
    on conflict (delivery_id, kind, scope_id) do update
      set section_id = excluded.section_id, label = excluded.label;
end;
$$;

create function private.bv_capture_enrollment_email()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  target record;
begin
  if tg_table_name = 'enrollments' then
    if new.valid_until <= now() then return new; end if;
    if tg_op = 'UPDATE' then
      if old.user_id = new.user_id and old.course_id = new.course_id
        and (old.valid_until is null or old.valid_until > now()) then
        return new;
      end if;
    end if;
    select c.title into target from public.courses c where c.id = new.course_id;
    perform private.bv_queue_enrollment_email(new.user_id, 'course', new.course_id, null, target.title);

  elsif tg_table_name = 'classroom_memberships' then
    if new.status <> 'active' then return new; end if;
    if tg_op = 'UPDATE' then
      if old.status = 'active' and old.user_id = new.user_id and old.classroom_id = new.classroom_id
        and old.section_id is not distinct from new.section_id then
        return new;
      end if;
    end if;
    select concat_ws(' · ', cl.name, sec.label) as label into target
    from public.classrooms cl left join public.classroom_sections sec on sec.id = new.section_id
    where cl.id = new.classroom_id;
    perform private.bv_queue_enrollment_email(new.user_id, 'classroom', new.classroom_id, new.section_id, target.label);

  elsif tg_table_name = 'subscriptions' then
    if new.status <> 'active' or new.valid_until is null or new.valid_until <= now() then return new; end if;
    -- Renewals of the same plan do not represent a new enrollment.
    if tg_op = 'UPDATE' then
      if old.user_id = new.user_id and old.plan_id = new.plan_id
        and (old.status = 'past_due' or (old.status = 'active' and old.valid_until is not null)) then
        return new;
      end if;
    end if;
    for target in
      select c.id, c.title from public.courses c
      where c.published and c.deleted_at is null and c.visibility <> 'private' and not c.is_free
        and c.required_plan is not null and (c.required_plan = new.plan_id or new.plan_id = 'prime')
        and not exists (
          select 1 from public.enrollments e where e.user_id = new.user_id and e.course_id = c.id
            and (e.valid_until is null or e.valid_until > now())
        )
        and not exists (
          select 1 from public.subscriptions s where s.id <> new.id and s.user_id = new.user_id
            and s.status = 'active' and s.valid_until > now()
            and (s.plan_id = c.required_plan or s.plan_id = 'prime')
        )
    loop
      if tg_op = 'UPDATE' then
        if old.user_id = new.user_id and old.status = 'active' and old.valid_until > now()
          and exists (select 1 from public.courses c where c.id = target.id
            and (c.required_plan = old.plan_id or old.plan_id = 'prime')) then
          continue;
        end if;
      end if;
      perform private.bv_queue_enrollment_email(new.user_id, 'course', target.id, null, target.title);
    end loop;
  end if;
  return new;
end;
$$;

revoke all on function private.bv_queue_enrollment_email(uuid,text,uuid,uuid,text),
  private.bv_capture_enrollment_email() from public, anon, authenticated, service_role;

create trigger bv_enrollment_welcome_course
after insert or update of user_id, course_id, valid_until on public.enrollments
for each row execute function private.bv_capture_enrollment_email();

create trigger bv_enrollment_welcome_classroom
after insert or update of user_id, classroom_id, section_id, status on public.classroom_memberships
for each row execute function private.bv_capture_enrollment_email();

create trigger bv_enrollment_welcome_subscription
after insert or update of user_id, plan_id, status, valid_until on public.subscriptions
for each row execute function private.bv_capture_enrollment_email();

create function private.bv_claim_enrollment_emails()
returns table(delivery_id uuid, attempt integer, recipient text, student_name text, targets jsonb)
language plpgsql security definer set search_path = '' as $$
declare
  pending private.bv_enrollment_email_deliveries%rowtype;
  account auth.users%rowtype;
  eligible jsonb;
begin
  update private.bv_enrollment_email_deliveries d
  set state = 'unknown', detail = 'lease_expired', updated_at = now(),
    attempt_log = d.attempt_log || jsonb_build_object(
      'attempt', d.attempts, 'at', now(), 'result', 'lease_expired'
    )
  where d.state = 'sending' and d.updated_at < now() - interval '5 minutes';

  for pending in
    select d.* from private.bv_enrollment_email_deliveries d
    where d.state in ('queued','awaiting_confirmation') and d.next_try_at <= now()
    order by d.next_try_at, d.id limit 20 for update skip locked
  loop
    select * into account from auth.users u where u.id = pending.user_id;
    if not found or account.deleted_at is not null or account.banned_until > now()
      or exists (select 1 from private.staff_members s where s.user_id = pending.user_id)
      or exists (select 1 from private.bv_student_account_control_v1 a
        where a.user_id = pending.user_id and a.status in ('blocked','deleted')) then
      update private.bv_enrollment_email_deliveries
        set state = 'skipped', detail = 'account_ineligible', updated_at = now() where id = pending.id;
      continue;
    end if;

    select jsonb_agg(jsonb_build_object('kind', t.kind, 'label', t.label) order by t.kind, t.label, t.scope_id)
    into eligible
    from private.bv_enrollment_email_targets t
    where t.delivery_id = pending.id
      and not exists (
        select 1 from private.bv_enrollment_email_deliveries later
        join private.bv_enrollment_email_targets replacement on replacement.delivery_id = later.id
        where later.user_id = pending.user_id and later.grant_xid > pending.grant_xid
          and replacement.kind = t.kind and replacement.scope_id = t.scope_id
      )
      and (
        (t.kind = 'course' and exists (
          select 1 from public.courses c
          where c.id = t.scope_id and c.published and c.deleted_at is null and (
            exists (select 1 from public.enrollments e where e.user_id = pending.user_id and e.course_id = c.id
              and (e.valid_until is null or e.valid_until > now()))
            or (c.visibility <> 'private' and c.required_plan is not null and exists (
              select 1 from public.subscriptions s
              where s.user_id = pending.user_id and s.status = 'active' and s.valid_until > now()
                and (s.plan_id = c.required_plan or s.plan_id = 'prime')
            ))
          )
        ))
        or (t.kind = 'classroom' and exists (
          select 1 from public.classroom_memberships m join public.classrooms cl on cl.id = m.classroom_id
          where m.user_id = pending.user_id and m.classroom_id = t.scope_id and m.status = 'active'
            and m.section_id is not distinct from t.section_id and cl.is_active and cl.deleted_at is null
            and (m.section_id is null or exists (
              select 1 from public.classroom_sections sec
              where sec.id = m.section_id and sec.is_active and sec.deleted_at is null
            ))
            and (cl.paid_course_id is null or exists (
              select 1 from public.enrollments e join public.courses c on c.id = e.course_id
              where e.user_id = pending.user_id and e.course_id = cl.paid_course_id
                and (e.valid_until is null or e.valid_until > now()) and c.published and c.deleted_at is null
            ))
        ))
      );

    if eligible is null then
      update private.bv_enrollment_email_deliveries
        set state = 'skipped', detail = 'access_unavailable', updated_at = now() where id = pending.id;
      continue;
    end if;

    if account.email_confirmed_at is null or nullif(btrim(account.email), '') is null then
      update private.bv_enrollment_email_deliveries
      set state = case when created_at < now() - interval '30 days' then 'skipped' else 'awaiting_confirmation' end,
        detail = 'unconfirmed_email', next_try_at = now() + interval '15 minutes', updated_at = now()
      where id = pending.id;
      continue;
    end if;

    update private.bv_enrollment_email_deliveries d
    set state = 'sending', attempts = d.attempts + 1, updated_at = now()
    where d.id = pending.id returning d.attempts into attempt;

    select left(coalesce(nullif(btrim(p.full_name),''), nullif(btrim(p.display_name),'')), 120)
      into student_name from public.profiles p where p.id = pending.user_id;
    delivery_id := pending.id;
    recipient := btrim(account.email);
    targets := eligible;
    return next;
  end loop;
end;
$$;

create function private.bv_finish_enrollment_email(
  p_delivery uuid, p_attempt integer, p_status integer, p_provider_id text
) returns boolean
language plpgsql security definer set search_path = '' as $$
declare
  result text;
  reason text;
begin
  if p_status between 200 and 299 then
    result := 'accepted';
  elsif p_status = 429 and p_attempt < 5 then
    result := 'queued';
    reason := 'rate_limited';
  elsif p_status is null or p_status = 408 or p_status >= 500 then
    result := 'unknown';
    reason := 'provider_response_uncertain';
  else
    result := 'failed';
    reason := case when p_status = 429 then 'retry_limit' else 'provider_rejected' end;
  end if;

  update private.bv_enrollment_email_deliveries d
  set state = result, detail = reason, provider_status = p_status,
    provider_id = case when result = 'accepted' then left(p_provider_id, 255) end,
    updated_at = now(), next_try_at = now() + d.attempts * interval '2 minutes',
    attempt_log = d.attempt_log || jsonb_build_object(
      'attempt', d.attempts, 'at', now(), 'http_status', p_status, 'result', result
    )
  where d.id = p_delivery and d.state = 'sending' and d.attempts = p_attempt;
  return found;
end;
$$;

create function public.bv_claim_enrollment_emails()
returns table(delivery_id uuid, attempt integer, recipient text, student_name text, targets jsonb)
language sql set search_path = '' as $$ select * from private.bv_claim_enrollment_emails() $$;

create function public.bv_finish_enrollment_email(p_delivery uuid, p_attempt integer, p_status integer, p_provider_id text)
returns boolean language sql set search_path = '' as $$
  select private.bv_finish_enrollment_email($1, $2, $3, $4)
$$;

revoke all on function private.bv_claim_enrollment_emails(), public.bv_claim_enrollment_emails(),
  private.bv_finish_enrollment_email(uuid,integer,integer,text), public.bv_finish_enrollment_email(uuid,integer,integer,text)
  from public, anon, authenticated, service_role;
grant execute on function private.bv_claim_enrollment_emails(), public.bv_claim_enrollment_emails(),
  private.bv_finish_enrollment_email(uuid,integer,integer,text), public.bv_finish_enrollment_email(uuid,integer,integer,text)
  to service_role;

create function private.bv_enrollment_email_history(p_before timestamptz, p_before_id uuid)
returns table(id uuid, created_at timestamptz, updated_at timestamptz, student text, destinations text[],
  state text, attempts integer, provider_status integer, provider_id text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if (select auth.uid()) is null or (select public.current_staff_role()) is distinct from 'admin' then
    raise exception 'Acesso restrito à administração.' using errcode = '42501';
  end if;
  return query
    select d.id, d.created_at, d.updated_at,
      coalesce(nullif(btrim(p.full_name),''), nullif(btrim(p.display_name),''), 'Estudante') as student,
      array(select (case t.kind when 'course' then 'Curso' else 'Turma' end) || ' · ' || t.label
        from private.bv_enrollment_email_targets t where t.delivery_id = d.id order by t.kind, t.label, t.scope_id),
      d.state, d.attempts, d.provider_status, d.provider_id
    from private.bv_enrollment_email_deliveries d left join public.profiles p on p.id = d.user_id
    where p_before is null or (d.created_at, d.id) < (p_before, p_before_id)
    order by d.created_at desc, d.id desc limit 25;
end;
$$;

create function public.bv_enrollment_email_history(p_before timestamptz default null, p_before_id uuid default null)
returns table(id uuid, created_at timestamptz, updated_at timestamptz, student text, destinations text[],
  state text, attempts integer, provider_status integer, provider_id text)
language sql stable set search_path = '' as $$
  select * from private.bv_enrollment_email_history($1, $2)
$$;

revoke all on function private.bv_enrollment_email_history(timestamptz,uuid),
  public.bv_enrollment_email_history(timestamptz,uuid) from public, anon, authenticated, service_role;
grant execute on function private.bv_enrollment_email_history(timestamptz,uuid),
  public.bv_enrollment_email_history(timestamptz,uuid) to authenticated;

select cron.schedule('boniverso-enrollment-welcome-email', '* * * * *', $command$
  select net.http_post(
    url := 'https://opzchnufngyegggkpdcn.supabase.co/functions/v1/boniverso-enrollment-email',
    headers := jsonb_build_object('Content-Type','application/json','x-bv-cron',
      (select decrypted_secret from vault.decrypted_secrets where name = 'bv_external_cron_v1')),
    body := '{"action":"dispatch"}'::jsonb, timeout_milliseconds := 50000
  )
  where exists (select 1 from private.bv_enrollment_email_deliveries
    where (state in ('queued','awaiting_confirmation') and next_try_at <= now())
      or (state = 'sending' and updated_at < now() - interval '5 minutes'));
$command$);
