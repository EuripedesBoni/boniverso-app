alter table public.boniverso_notices drop constraint boniverso_notices_event_type_check;
alter table public.boniverso_notices add constraint boniverso_notices_event_type_check check (event_type in ('proposal_new','proposal_updated','feedback_published','announcement','lesson_new','message_new','repertoire_new','luna_review_ready','essay_retry_opened','repertoire_staff_reminder','question_bank_available'));
alter table public.boniverso_notices add constraint bv_question_bank_notice_scope check (event_type <> 'question_bank_available' or (audience='course' and course_id is not null and assignment_id is null and submission_id is null and private_message_id is null and length(trim(body))>0));
CREATE OR REPLACE FUNCTION private.bv_content_notice_recipients(p_notice_id uuid)
 RETURNS TABLE(user_id uuid, email text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 with notice as (
  select * from public.boniverso_notices where id=p_notice_id and ((event_type in ('lesson_new','repertoire_new') and bv_source_id is not null) or (event_type='question_bank_available' and audience='course' and course_id is not null))
 ), source as (
  select l.course_id, null::uuid as classroom_id, null::uuid as section_id
   from notice n join public.lessons l on n.bv_source_kind='lesson' and n.bv_source_id=l.id and l.published
  union all
  select m.course_id,null::uuid,null::uuid from notice n join public.boniverso_learning_resources m on n.bv_source_kind='material' and n.bv_source_id=m.id and m.published
  union all
  select v.course_id,v.classroom_id,null::uuid from notice n join public.boniverso_course_videos v on n.bv_source_kind='video' and n.bv_source_id=v.id and v.is_published and v.status='ready' and v.archived_at is null
  union all
  select null::uuid,r.classroom_id,r.section_id from notice n join public.boniverso_weekly_repertoires r on n.bv_source_kind='repertoire' and n.bv_source_id=r.id and r.published
  union all
  select n.course_id,null::uuid,null::uuid
  from notice n join private.bv_question_release qr on qr.course_id=n.course_id and qr.enabled
  where n.event_type='question_bank_available'
 )
 select distinct u.id,u.email::text
 from notice n cross join source s
 join lateral (
  select e.user_id from public.enrollments e where s.classroom_id is null and e.course_id=s.course_id and (e.valid_until is null or e.valid_until>now())
  union
  select m.user_id from public.classroom_memberships m where m.classroom_id=s.classroom_id and m.status='active' and (s.section_id is null or m.section_id=s.section_id)
 ) members on true
 join auth.users u on u.id=members.user_id
 where (n.bv_source_course_id is not distinct from s.course_id or (n.event_type='question_bank_available' and n.course_id=s.course_id))
  and (s.course_id is not null or s.classroom_id is not null)
  and ((s.classroom_id is null and n.audience='course' and n.course_id=s.course_id)
    or (s.classroom_id is not null and s.section_id is null and n.audience='classroom' and n.classroom_id=s.classroom_id)
    or (s.section_id is not null and n.audience='section' and n.section_id=s.section_id and n.classroom_id=s.classroom_id))
  and u.email_confirmed_at is not null and nullif(trim(u.email),'') is not null
  and coalesce(u.banned_until,'-infinity'::timestamptz)<now() and u.deleted_at is null
  and not exists(select 1 from private.staff_members st where st.user_id=u.id)
  and not exists(select 1 from private.bv_student_account_control_v1 ac where ac.user_id=u.id and ac.status in ('blocked','deleted'))
  and (s.course_id is null or exists (
    select 1 from public.courses c join public.enrollments e on e.course_id=c.id where c.id=s.course_id and c.published and c.deleted_at is null and e.user_id=u.id and (e.valid_until is null or e.valid_until>now())
  ))
  and (s.classroom_id is null or exists (
    select 1 from public.classrooms cl where cl.id=s.classroom_id and cl.is_active and cl.deleted_at is null
    and (cl.paid_course_id is null or exists(select 1 from public.courses c join public.enrollments e on e.course_id=c.id where c.id=cl.paid_course_id and c.published and c.deleted_at is null and e.user_id=u.id and (e.valid_until is null or e.valid_until>now())))
  ))
  and (s.section_id is null or exists(select 1 from public.classroom_sections sec where sec.id=s.section_id and sec.classroom_id=s.classroom_id and sec.is_active and sec.deleted_at is null));
$function$
;
CREATE OR REPLACE FUNCTION private.bv_essay_email_enqueue_notice()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.event_type in ('proposal_new','proposal_updated','feedback_published','lesson_new','repertoire_new','essay_retry_opened','question_bank_available') then
    perform private.bv_essay_email_enqueue(new.id);
  end if;
  return new;
end;
$function$
;
-- The new event may be created only by the trusted backend; leave all client INSERT policies unchanged.
-- Confirm eligibility, enqueue and uniqueness without persisting any test notice or sending any mail.
do $verify$
declare target uuid; nid uuid:=gen_random_uuid(); expected integer; actual integer; qcount integer;
begin
 select c.id into target from public.courses c join private.bv_question_release r on r.course_id=c.id and r.enabled
 where c.title='Aparecida de Goiânia — Prof. Rafa Boni' and c.published and c.deleted_at is null;
 if target is null then raise exception 'Curso alvo indisponível'; end if;
 select count(distinct u.id) into expected from public.enrollments e join auth.users u on u.id=e.user_id
 where e.course_id=target and (e.valid_until is null or e.valid_until>now())
 and u.email_confirmed_at is not null and nullif(trim(u.email),'') is not null and coalesce(u.banned_until,'-infinity'::timestamptz)<now() and u.deleted_at is null
 and not exists(select 1 from private.staff_members st where st.user_id=u.id)
 and not exists(select 1 from private.bv_student_account_control_v1 ac where ac.user_id=u.id and ac.status in ('blocked','deleted'));
 if expected=0 then raise exception 'Nenhum destinatário elegível';end if;
 begin
 insert into public.boniverso_notices(id,event_type,audience,course_id,title,body) values(nid,'question_bank_available','course',target,'Teste interno transacional','Teste revertido antes de qualquer envio.');
 select count(*) into actual from private.bv_content_notice_recipients(nid);
 select count(*) into qcount from private.bv_essay_email_deliveries where notice_id=nid and state='queued';
 if actual<>expected or qcount<>expected then raise exception 'Falha no teste de escopo e fila: %, %, %',expected,actual,qcount;end if;
 if private.bv_essay_email_enqueue(nid)<>0 then raise exception 'Falha na idempotência';end if;
 raise exception using errcode='BV999', message='Reverter teste';
 exception when sqlstate 'BV999' then null;
 end;
 if exists(select 1 from public.boniverso_notices where id=nid) or exists(select 1 from private.bv_essay_email_deliveries where notice_id=nid) then raise exception 'O teste não foi revertido';end if;
end $verify$;