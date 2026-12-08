
alter table public.boniverso_notices add column bv_source_kind text, add column bv_source_id uuid, add column bv_source_course_id uuid;
alter table public.boniverso_notices add constraint bv_notice_source_shape check (
 (bv_source_kind is null and bv_source_id is null and bv_source_course_id is null)
 or (bv_source_kind in ('lesson','material','video','repertoire') and bv_source_id is not null and event_type in ('lesson_new','repertoire_new'))
);
create function private.bv_content_notice_recipients(p_notice_id uuid)
returns table(user_id uuid,email text)
language sql stable security definer set search_path='' as $$
 with notice as (
  select * from public.boniverso_notices where id=p_notice_id and event_type in ('lesson_new','repertoire_new') and bv_source_id is not null
 ), source as (
  select l.course_id, null::uuid as classroom_id, null::uuid as section_id
   from notice n join public.lessons l on n.bv_source_kind='lesson' and n.bv_source_id=l.id and l.published
  union all
  select m.course_id,null::uuid,null::uuid from notice n join public.boniverso_learning_resources m on n.bv_source_kind='material' and n.bv_source_id=m.id and m.published
  union all
  select v.course_id,v.classroom_id,null::uuid from notice n join public.boniverso_course_videos v on n.bv_source_kind='video' and n.bv_source_id=v.id and v.is_published and v.status='ready' and v.archived_at is null
  union all
  select null::uuid,r.classroom_id,r.section_id from notice n join public.boniverso_weekly_repertoires r on n.bv_source_kind='repertoire' and n.bv_source_id=r.id and r.published
 )
 select distinct u.id,u.email::text
 from notice n cross join source s
 join lateral (
  select e.user_id from public.enrollments e where s.classroom_id is null and e.course_id=s.course_id and (e.valid_until is null or e.valid_until>now())
  union
  select m.user_id from public.classroom_memberships m where m.classroom_id=s.classroom_id and m.status='active' and (s.section_id is null or m.section_id=s.section_id)
 ) members on true
 join auth.users u on u.id=members.user_id
 where n.bv_source_course_id is not distinct from s.course_id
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
$$;
revoke all on function private.bv_content_notice_recipients(uuid) from public,anon,authenticated;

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
  select g.user_id,g.email from private.bv_content_notice_recipients(p_notice_id) g;
$function$
;
CREATE OR REPLACE FUNCTION public.bv_essay_email_claim(p_notice_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(delivery_id uuid, notice_id uuid, recipient text, event_type text, assignment_title text, due_at timestamp with time zone, has_pdf boolean)
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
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
  select d.id, d.notice_id, d.email, n.event_type, coalesce(a.title,n.title), a.due_at,
         a.collection_pdf_path is not null
  from claimed d
  join public.boniverso_notices n on n.id = d.notice_id
  left join public.assignments a on a.id = n.assignment_id
  where d.email is not null;
end;
$function$
;
CREATE OR REPLACE FUNCTION private.bv_essay_email_enqueue_notice()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.event_type in ('proposal_new','proposal_updated','feedback_published','lesson_new','repertoire_new') then
    perform private.bv_essay_email_enqueue(new.id);
  end if;
  return new;
end;
$function$
;
CREATE OR REPLACE FUNCTION private.boniverso_notify_assignment()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_type text;v_audience text;
begin
 if not new.published or new.archived_at is not null then return new; end if;
 if TG_OP='UPDATE' then
  if not old.published then
   v_type:='proposal_new';
  elsif (new.title,new.instructions,new.due_at,new.writing_genre,new.classroom_id,new.section_id,new.collection_pdf_path,new.course_id,new.proposal_theme,new.custom_genre_name,new.genre_guidance_pdf_path,new.max_points)
   is distinct from (old.title,old.instructions,old.due_at,old.writing_genre,old.classroom_id,old.section_id,old.collection_pdf_path,old.course_id,old.proposal_theme,old.custom_genre_name,old.genre_guidance_pdf_path,old.max_points) then
   v_type:='proposal_updated';
  else return new;
  end if;
 else
  v_type:='proposal_new';
 end if;
 if new.section_id is not null then
  v_audience:='section';
 elsif new.classroom_id is not null then
  v_audience:='classroom';
  else
  v_audience:='course';
 end if;
 insert into public.boniverso_notices(event_type,audience,classroom_id,section_id,course_id,assignment_id,title,body)
 values(
  v_type,v_audience,
  case when v_audience='classroom' then new.classroom_id else null end,
  case when v_audience='section' then new.section_id else null end,
  case when v_audience='course' then new.course_id else null end,
  new.id,
  case when v_type='proposal_new' then 'Nova proposta: ' else 'Proposta atualizada: ' end || left(new.title,130),
  case when v_type='proposal_new'
    then 'Uma nova proposta de redação está disponível para você.'
    else 'O professor atualizou uma proposta de redação. Confira as orientações e o prazo.' end
 );
 return new;
end $function$
;
create or replace function private.boniverso_auto_notice_v200() returns trigger language plpgsql security definer set search_path='' as $$
declare v_title text; v_class uuid; v_section uuid; v_course uuid; v_type text; v_body text; v_kind text; v_id uuid; v_updated boolean:=false;
begin
 if TG_TABLE_NAME='lessons' then
  if not new.published then return new; end if;
  if TG_OP='UPDATE' then
   if old.published and (old.course_id,old.title,old.description,old.video_provider,old.video_reference,old.duration_seconds) is not distinct from (new.course_id,new.title,new.description,new.video_provider,new.video_reference,new.duration_seconds) then return new; end if;
   v_updated:=old.published;
  end if;
  v_course:=new.course_id; v_kind:='lesson'; v_id:=new.id;
  v_title:=case when v_updated then 'Aula atualizada: ' else 'Nova aula: ' end||left(coalesce(nullif(new.title,''),'Material de estudo'),130);
  v_type:='lesson_new';
 elsif TG_TABLE_NAME='boniverso_course_videos' then
  if not new.is_published or new.status<>'ready' or new.archived_at is not null then return new; end if;
  if TG_OP='UPDATE' then
   if old.is_published and old.status='ready' and (old.course_id,old.classroom_id,old.title,old.description,old.module_id,old.storage_key) is not distinct from (new.course_id,new.classroom_id,new.title,new.description,new.module_id,new.storage_key) then return new; end if;
   v_updated:=old.is_published and old.status='ready';
  end if;
  v_course:=new.course_id;v_class:=new.classroom_id;v_kind:='video';v_id:=new.id;
  v_title:=case when v_updated then 'Videoaula atualizada: ' else 'Nova videoaula: ' end||left(coalesce(nullif(new.title,''),'Aula gravada'),130);
  v_type:='lesson_new';
 elsif TG_TABLE_NAME='boniverso_learning_resources' then
  if not new.published then return new; end if;
  if TG_OP='UPDATE' then
   if old.published and (old.course_id,old.module_id,old.kind,old.title,old.description,old.storage_path,old.attachment_path) is not distinct from (new.course_id,new.module_id,new.kind,new.title,new.description,new.storage_path,new.attachment_path) then return new; end if;
   v_updated:=old.published;
  end if;
  v_course:=new.course_id;v_kind:='material';v_id:=new.id;
  v_title:=case when v_updated then 'Material atualizado: ' else 'Novo material: ' end||left(coalesce(nullif(new.title,''),'Material do curso'),130);
  v_type:='lesson_new';
 elsif TG_TABLE_NAME='boniverso_weekly_repertoires' then
  if not new.published then return new; end if;
  if TG_OP='UPDATE' then
   if old.published and (old.classroom_id,old.section_id,old.title,old.description,old.pdf_path,old.week_start) is not distinct from (new.classroom_id,new.section_id,new.title,new.description,new.pdf_path,new.week_start) then return new; end if;
   v_updated:=old.published;
  end if;
  v_class:=new.classroom_id;v_section:=new.section_id;v_kind:='repertoire';v_id:=new.id;
  v_title:=case when v_updated then 'Repertório atualizado: ' else 'Repertório semanal: ' end||left(coalesce(nullif(new.title,''),'Novo material'),130);
  v_type:='repertoire_new';
 elsif TG_TABLE_NAME='live_messages' then
  if new.is_hidden or TG_OP<>'INSERT' then return new; end if;
  if not exists(select 1 from private.staff_members st where st.user_id=new.sender_id) then return new; end if;
  if nullif(trim(coalesce(new.content,'')),'') is null then return new; end if;
  v_class:=new.classroom_id;
  if v_class is null then return new; end if;
  if exists(select 1 from public.boniverso_notices n where n.event_type='message_new' and n.audience='classroom' and n.classroom_id=v_class and n.created_at>now()-interval '30 minutes') then return new; end if;
  v_title:='Nova mensagem do professor';v_body:='O professor enviou uma mensagem no chat da aula. Entre na sala para ler.';v_type:='message_new';
 else return new;
 end if;
 if v_type is null or (v_class is null and v_course is null and v_section is null) then return new; end if;
 v_body:=coalesce(v_body,case when v_updated then 'O professor atualizou conteúdo do seu curso ou turma. Confira no BoniVerso.' else 'O professor publicou conteúdo novo no seu curso ou turma. Confira no BoniVerso.' end);
 if v_section is not null then
  insert into public.boniverso_notices(event_type,audience,classroom_id,section_id,title,body,bv_source_kind,bv_source_id,bv_source_course_id) values(v_type,'section',v_class,v_section,left(v_title,160),v_body,v_kind,v_id,v_course);
 elsif v_class is not null then
  insert into public.boniverso_notices(event_type,audience,classroom_id,title,body,bv_source_kind,bv_source_id,bv_source_course_id) values(v_type,'classroom',v_class,left(v_title,160),v_body,v_kind,v_id,v_course);
 elsif v_course is not null then
  insert into public.boniverso_notices(event_type,audience,course_id,title,body,bv_source_kind,bv_source_id,bv_source_course_id) values(v_type,'course',v_course,left(v_title,160),v_body,v_kind,v_id,v_course);
 end if;
 return new;
end $$;
