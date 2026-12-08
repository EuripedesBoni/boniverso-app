create function private.bv_published_essay_report_v1(p_submission_id uuid) returns jsonb language plpgsql security definer set search_path='' as $$
declare s record; d record; actor uuid:=auth.uid();
begin
 if actor is null or not private.bv_account_access_allowed_v1() or public.bv_my_course_only() then raise exception 'Acesso não autorizado' using errcode='42501'; end if;
 select sub.id,sub.user_id,sub.status,sub.score,sub.feedback,sub.competencies,sub.graded_at,sub.submitted_at,sub.body,sub.attachment_path,sub.attachment_name,a.title,a.writing_genre,a.max_points,c.title as course_title,p.display_name
 into s from public.submissions sub join public.assignments a on a.id=sub.assignment_id join public.courses c on c.id=a.course_id left join public.profiles p on p.id=sub.user_id
 where sub.id=p_submission_id and sub.archived_at is null and (sub.user_id=actor or private.is_staff());
 if not found then raise exception 'Entrega indisponível' using errcode='42501'; end if;
 if s.status='graded' then
 select general_feedback,improvements into d from public.ai_review_drafts where submission_id=s.id and review_state='published' and competencies=s.competencies;
 return to_jsonb(s)||jsonb_build_object('general_feedback',d.general_feedback,'improvements',d.improvements);
 end if;
 return to_jsonb(s)-'score'-'feedback'-'competencies'-'graded_at';
end $$;
revoke all on function private.bv_published_essay_report_v1(uuid) from public,anon,authenticated;
grant execute on function private.bv_published_essay_report_v1(uuid) to authenticated;
create function public.bv_published_essay_report_v1(p_submission_id uuid) returns jsonb language sql security invoker set search_path='' as $$select private.bv_published_essay_report_v1(p_submission_id)$$;
revoke all on function public.bv_published_essay_report_v1(uuid) from public,anon,authenticated;
grant execute on function public.bv_published_essay_report_v1(uuid) to authenticated;
do $migration$
declare src text;
begin
 select pg_get_functiondef('public.publish_ai_review(uuid)'::regprocedure) into src;
 if position('Sugestao inicial de IA, revisada e aprovada pelo professor.' in src)=0 then raise exception 'Publicação alterada; revisar antes de substituir'; end if;
 src:=replace(src,'Sugestao inicial de IA, revisada e aprovada pelo professor.','Correção revisada e aprovada pelo professor.');
 src:=replace(src,'Correcao revisada e aprovada pelo professor.','Correção revisada e aprovada pelo professor.');
 execute src;
end $migration$;