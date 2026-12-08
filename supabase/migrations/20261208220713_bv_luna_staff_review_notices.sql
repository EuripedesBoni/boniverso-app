alter table public.boniverso_notices drop constraint boniverso_notices_event_type_check;
alter table public.boniverso_notices add constraint boniverso_notices_event_type_check check(event_type in ('proposal_new','proposal_updated','feedback_published','announcement','lesson_new','message_new','repertoire_new','luna_review_ready'));
alter table public.boniverso_notices add constraint bv_luna_notice_scope_v1 check(event_type<>'luna_review_ready' or (audience='user' and recipient_user is not null and assignment_id is not null and submission_id is not null));
create unique index bv_luna_review_notice_unique_v1 on public.boniverso_notices(submission_id,recipient_user) where event_type='luna_review_ready';
create policy bv_luna_notice_staff_only_v1 on public.boniverso_notices as restrictive for select to authenticated using(event_type<>'luna_review_ready' or (recipient_user=(select auth.uid()) and (select public.current_staff_role()) in ('admin','teacher') and not (select public.bv_my_course_only())));
create function private.bv_luna_notify_review_v1(p_submission uuid) returns integer language sql set search_path='' as $$
with inserted as (
 insert into public.boniverso_notices(event_type,audience,recipient_user,assignment_id,submission_id,title,body)
 select 'luna_review_ready','user',st.user_id,a.id,s.id,'Luna: redação pronta para revisão',
 left('A pré-correção de "'||a.title||'" no curso "'||c.title||'" está pronta. Revise o parecer e aprove a nota antes da publicação.',2000)
 from public.ai_review_drafts d join public.submissions s on s.id=d.submission_id
 join public.assignments a on a.id=s.assignment_id join public.courses c on c.id=a.course_id
 cross join private.staff_members st join auth.users u on u.id=st.user_id
 where s.id=p_submission and s.status='submitted' and s.archived_at is null and a.archived_at is null and a.published
 and d.review_state='draft' and d.origin='gpt-6-luna'
 and st.role in ('admin','teacher') and u.deleted_at is null and (u.banned_until is null or u.banned_until<now())
 on conflict (submission_id,recipient_user) where event_type='luna_review_ready' do nothing returning 1)
 select count(*)::integer from inserted;
$$;
revoke all on function private.bv_luna_notify_review_v1(uuid) from public,anon,authenticated;
create function private.bv_luna_review_ready_trigger_v1() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.review_state='draft' and new.origin='gpt-6-luna' and exists(select 1 from public.ai_generation_attempts g where g.submission_id=new.submission_id and g.state='reserved') then
 perform private.bv_luna_notify_review_v1(new.submission_id);
 end if;
 return new;
end $$;
revoke all on function private.bv_luna_review_ready_trigger_v1() from public,anon,authenticated;
create trigger bv_luna_review_ready_trigger_v1 after insert on public.ai_review_drafts for each row execute function private.bv_luna_review_ready_trigger_v1();
select private.bv_luna_notify_review_v1(d.submission_id) from public.ai_review_drafts d where d.review_state='draft' and d.origin='gpt-6-luna';