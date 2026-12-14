-- Run as the database owner on an empty welcome queue. All fixtures are rolled back.
begin;

do $test$
declare
  alice uuid := gen_random_uuid();
  bob uuid := gen_random_uuid();
  carol uuid := gen_random_uuid();
  dan uuid := gen_random_uuid();
  eva uuid := gen_random_uuid();
  frank uuid := gen_random_uuid();
  published_course uuid := gen_random_uuid();
  premium_course uuid := gen_random_uuid();
  other_course uuid := gen_random_uuid();
  free_class uuid := gen_random_uuid();
  paid_class uuid := gen_random_uuid();
  section uuid := gen_random_uuid();
  test_plan text := 'basic';
  other_plan text := 'plus';
  grant_id uuid;
  picked record;
  jid xid8 := pg_current_xact_id();
begin
  if exists (select 1 from private.bv_enrollment_email_deliveries) then
    raise exception 'Use a clean test database for these fixtures';
  end if;

  insert into auth.users(id,email,email_confirmed_at,raw_user_meta_data)
  select u, u || '@example.com', case when u <> dan then now() end, '{}'::jsonb
  from unnest(array[alice,bob,carol,dan,eva,frank]) u;
  update public.profiles set full_name = 'Alice Teste' where id = alice;

  insert into public.courses(id,title,published,is_free,required_plan,price_cents)
    values (published_course,'Curso aberto de teste',true,true,null,0),
      (premium_course,'Curso pago de teste',true,false,test_plan,5000),
      (other_course,'Outro curso de teste',true,false,other_plan,5000);
  insert into public.classrooms(id,name,enrollment_type,paid_course_id)
    values (free_class,'Turma gratuita de teste','free_code',null),
      (paid_class,'Turma paga de teste','paid_invite',premium_course);
  insert into public.classroom_sections(id,classroom_id,grade_code,label) values (section,free_class,'9EF','9º ano');

  -- Bulk roster, including a recipient with pending confirmation.
  insert into public.classroom_memberships (classroom_id,user_id,section_id)
    values (free_class,alice,section),(free_class,bob,section),(free_class,dan,section);
  -- One administrative transaction grants both the paid classroom and course.
  insert into public.classroom_memberships (classroom_id,user_id) values (paid_class,carol);
  insert into public.enrollments(user_id,course_id,source)
    values (carol,premium_course,'purchase'),(eva,published_course,'admin_grant');
  insert into public.subscriptions(user_id,plan_id,status,valid_until)
    values (frank,test_plan,'trialing',now() + interval '1 month');
  if exists (select 1 from private.bv_enrollment_email_deliveries where user_id = frank) then
    raise exception 'A pending payment queued an email';
  end if;
  update public.subscriptions set status = 'active' where user_id = frank;
  update public.subscriptions set valid_until = now() + interval '2 months' where user_id = frank;
  update public.enrollments set valid_until = now() + interval '1 month' where user_id = carol;
  update public.classroom_memberships set status = 'active' where user_id = alice;
  update public.classroom_memberships set status = 'revoked' where user_id = bob;

  if (select count(*) from private.bv_enrollment_email_deliveries where grant_xid = jid) <> 6 then
    raise exception 'Expected one email per new student in the transaction';
  end if;
  if (select count(*) from private.bv_enrollment_email_targets t
      join private.bv_enrollment_email_deliveries d on d.id = t.delivery_id where d.user_id = carol) <> 2 then
    raise exception 'Paid classroom and course were not grouped';
  end if;
  if not exists (
    select 1 from private.bv_enrollment_email_targets t
    join private.bv_enrollment_email_deliveries d on d.id = t.delivery_id
    where d.user_id = frank and t.scope_id = premium_course
  ) or exists (
    select 1 from private.bv_enrollment_email_targets t
    join private.bv_enrollment_email_deliveries d on d.id = t.delivery_id
    where d.user_id = frank and t.scope_id in (published_course, other_course)
  ) then
    raise exception 'Subscription queued an unrelated course';
  end if;

  grant_id := (select id from private.bv_enrollment_email_deliveries where user_id = alice);
  for picked in select * from public.bv_claim_enrollment_emails() loop
    if picked.delivery_id = grant_id then
      if picked.recipient <> alice || '@example.com' or picked.student_name <> 'Alice Teste'
        or picked.targets->0->>'label' <> 'Turma gratuita de teste · 9º ano' then
        raise exception 'Personalization or recipient mismatch';
      end if;
      if public.bv_finish_enrollment_email(grant_id, 2, 201, 'wrong-attempt') then
        raise exception 'A stale worker could overwrite the state';
      end if;
      perform public.bv_finish_enrollment_email(grant_id, 1, 429, null);
    elsif picked.recipient = eva || '@example.com' then
      perform public.bv_finish_enrollment_email(picked.delivery_id, 1, 400, null);
    elsif picked.recipient = frank || '@example.com' then
      perform public.bv_finish_enrollment_email(picked.delivery_id, 1, 502, null);
    elsif picked.recipient <> carol || '@example.com' then
      raise exception 'An ineligible recipient was claimed';
    end if;
  end loop;

  if (select state from private.bv_enrollment_email_deliveries where user_id = bob) <> 'skipped'
    or (select state from private.bv_enrollment_email_deliveries where user_id = dan) <> 'awaiting_confirmation'
    or (select state from private.bv_enrollment_email_deliveries where user_id = eva) <> 'failed'
    or (select state from private.bv_enrollment_email_deliveries where user_id = frank) <> 'unknown'
    or exists (select 1 from public.bv_claim_enrollment_emails()) then
    raise exception 'Revoked or pending access, provider failure, or worker lease handling failed';
  end if;

  update auth.users set email_confirmed_at = now() where id = dan;
  update private.bv_enrollment_email_deliveries set next_try_at = now() where user_id in (alice, dan);
  update private.bv_enrollment_email_deliveries set updated_at = now() - interval '10 minutes' where user_id = carol;

  for picked in select * from public.bv_claim_enrollment_emails() loop
    if picked.recipient = alice || '@example.com' and picked.attempt <> 2 then
      raise exception 'Rate-limited delivery did not retry';
    end if;
    if picked.recipient not in (alice || '@example.com', dan || '@example.com') then
      raise exception 'Unexpected claim during recovery';
    end if;
    perform public.bv_finish_enrollment_email(picked.delivery_id, picked.attempt, 201, 'test-provider-id');
  end loop;
  if (select state from private.bv_enrollment_email_deliveries where user_id = carol) <> 'unknown'
    or (select state from private.bv_enrollment_email_deliveries where user_id = dan) <> 'accepted'
    or (select jsonb_array_length(attempt_log) from private.bv_enrollment_email_deliveries where id = grant_id) <> 2
    or (select provider_id from private.bv_enrollment_email_deliveries where id = grant_id) <> 'test-provider-id' then
    raise exception 'Delivery history or recovery was not recorded';
  end if;

  if has_table_privilege('anon','private.bv_enrollment_email_deliveries','select')
    or has_table_privilege('authenticated','private.bv_enrollment_email_targets','select')
    or has_function_privilege('anon','public.bv_enrollment_email_history(timestamptz,uuid)','execute')
    or has_function_privilege('authenticated','public.bv_claim_enrollment_emails()','execute')
    or has_function_privilege('authenticated','public.bv_finish_enrollment_email(uuid,integer,integer,text)','execute')
    or not has_function_privilege('service_role','public.bv_claim_enrollment_emails()','execute') then
    raise exception 'Incorrect API privileges';
  end if;

  perform set_config('request.jwt.claims', jsonb_build_object('sub', alice, 'role', 'authenticated','aal','aal2')::text, true);
  begin
    perform public.bv_enrollment_email_history();
    raise exception 'A student could access the administrative history';
  exception when insufficient_privilege then
    null;
  end;
end;
$test$;

rollback;
