
create table private.bv_luna_real_snapshot_v1 (
 submission_id uuid primary key references public.submissions(id) on delete cascade,
 origin text not null, profile_version text not null, competencies jsonb not null,
 general_feedback text, improvements text, captured_at timestamptz not null default clock_timestamp()
);
create table private.bv_luna_real_validation_v1 (
 submission_id uuid primary key references public.submissions(id) on delete cascade,
 reviewer_id uuid not null, teacher_scores numeric[] not null,
 teacher_notes text not null, independent_confirmed boolean not null check(independent_confirmed),
 sample_group text not null check(sample_group in ('calibration','validation','monitoring')),
 created_at timestamptz not null default clock_timestamp(),
 discrepancy_notes text, discrepancy_reviewed_at timestamptz,
 check(cardinality(teacher_scores)=5 and array_position(teacher_scores,null) is null and teacher_scores <@ array[0,0.4,0.8,1.2,1.6,2]::numeric[])
);
alter table private.bv_luna_real_snapshot_v1 enable row level security;
alter table private.bv_luna_real_validation_v1 enable row level security;
revoke all on private.bv_luna_real_snapshot_v1,private.bv_luna_real_validation_v1 from public,anon,authenticated;
create function private.bv_luna_capture_real_v1() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.origin='gpt-6-luna' and new.review_state='draft'
 and (select auth.role())='service_role'
 and exists(select 1 from public.ai_generation_attempts g where g.submission_id=new.submission_id and g.state='reserved')
 and exists(select 1 from public.submissions s join public.assignments a on a.id=s.assignment_id where s.id=new.submission_id and a.course_id='20bf2f22-6eb8-4537-a8b0-59e0163b1988' and a.writing_genre='dissertacao' and a.max_points=10 and s.archived_at is null)
 then insert into private.bv_luna_real_snapshot_v1(submission_id,origin,profile_version,competencies,general_feedback,improvements)
 values(new.submission_id,new.origin,'rafa-boni-aparecida-piloto-v2',new.competencies,new.general_feedback,new.improvements) on conflict(submission_id) do nothing;
 end if;
 return new;
end $$;
revoke all on function private.bv_luna_capture_real_v1() from public,anon,authenticated;
create trigger bv_luna_capture_real_v1 after insert on public.ai_review_drafts for each row execute function private.bv_luna_capture_real_v1();
create function private.bv_luna_real_validation_v1(p_action text,p_id uuid default null,p_scores numeric[] default null,p_notes text default null,p_independent boolean default false) returns jsonb language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); item record; v private.bv_luna_real_validation_v1%rowtype; snap private.bv_luna_real_snapshot_v1%rowtype; n integer; grp text;
begin
 if actor is null or coalesce(public.current_staff_role(),'') not in ('admin','teacher') or coalesce(public.bv_my_course_only(),true) then raise exception 'Acesso exclusivo da equipe docente autorizada.' using errcode='42501'; end if;
 if p_action='list' then
 return coalesce((select jsonb_agg(to_jsonb(x) order by x.submitted_at,x.id) from (
 select s.id,a.title,s.submitted_at,s.status,(s.attachment_path is not null) as has_pdf,
 (v1.submission_id is not null) as teacher_saved,(sn.submission_id is not null) as ai_ready,v1.sample_group,
 case when v1.submission_id is not null then v1.teacher_scores end as teacher_scores,
 case when v1.submission_id is not null then sn.competencies end as ai_competencies,
 case when v1.submission_id is not null then sn.profile_version end as profile_version,
 v1.discrepancy_reviewed_at
 from public.submissions s join public.assignments a on a.id=s.assignment_id
 left join private.bv_luna_real_validation_v1 v1 on v1.submission_id=s.id
 left join private.bv_luna_real_snapshot_v1 sn on sn.submission_id=s.id
 where a.course_id='20bf2f22-6eb8-4537-a8b0-59e0163b1988' and a.writing_genre='dissertacao' and a.max_points=10 and s.archived_at is null and a.archived_at is null and s.status in ('submitted','graded')
 ) x),'[]'::jsonb);
 end if;
 select s.id,s.body,s.status,s.attachment_path,a.id as assignment_id,a.title,a.instructions,a.proposal_theme,a.collection_pdf_path into item
 from public.submissions s join public.assignments a on a.id=s.assignment_id where s.id=p_id and s.archived_at is null and a.archived_at is null and a.course_id='20bf2f22-6eb8-4537-a8b0-59e0163b1988' and a.writing_genre='dissertacao' and a.max_points=10 and s.status in ('submitted','graded');
 if not found then raise exception 'Redação não disponível para este piloto.'; end if;
 if p_action='save_teacher' then
 if item.status<>'submitted' then raise exception 'Registre a avaliação independente antes de publicar a nota.'; end if;
 if p_independent is distinct from true or p_scores is null or cardinality(p_scores)<>5 or array_position(p_scores,null) is not null or not(p_scores <@ array[0,0.4,0.8,1.2,1.6,2]::numeric[]) or length(btrim(coalesce(p_notes,'')))<20 or length(p_notes)>6000 then raise exception 'Preencha cinco notas válidas, justificativa e declaração de independência.'; end if;
 perform pg_advisory_xact_lock(20261208,44);
 select count(*) into n from private.bv_luna_real_validation_v1;
 grp:=case when n<5 then 'calibration' when n<25 then 'validation' else 'monitoring' end;
 insert into private.bv_luna_real_validation_v1(submission_id,reviewer_id,teacher_scores,teacher_notes,independent_confirmed,sample_group) values(p_id,actor,p_scores,btrim(p_notes),true,grp);
 elsif p_action='save_notes' then
 if length(btrim(coalesce(p_notes,'')))<20 or length(p_notes)>6000 then raise exception 'Registre uma análise de pelo menos 20 caracteres.'; end if;
 if not exists(select 1 from private.bv_luna_real_snapshot_v1 where submission_id=p_id) then raise exception 'Parecer original da Luna ainda não disponível.'; end if;
 update private.bv_luna_real_validation_v1 set discrepancy_notes=btrim(p_notes),discrepancy_reviewed_at=clock_timestamp() where submission_id=p_id and reviewer_id=actor;
 if not found then raise exception 'Somente o docente que registrou a avaliação independente pode concluir a análise.'; end if;
 elsif p_action<>'detail' then raise exception 'Ação inválida.';
 end if;
 select * into v from private.bv_luna_real_validation_v1 where submission_id=p_id;
 if v.submission_id is not null then select * into snap from private.bv_luna_real_snapshot_v1 where submission_id=p_id; end if;
 return jsonb_build_object('submission',to_jsonb(item),'teacher',case when v.submission_id is not null then to_jsonb(v)-'reviewer_id'||jsonb_build_object('can_review',v.reviewer_id=actor) end,'ai',case when snap.submission_id is not null then to_jsonb(snap) end);
end $$;
revoke all on function private.bv_luna_real_validation_v1(text,uuid,numeric[],text,boolean) from public,anon,authenticated;
grant execute on function private.bv_luna_real_validation_v1(text,uuid,numeric[],text,boolean) to authenticated;
create function public.bv_luna_real_validation_v1(p_action text,p_id uuid default null,p_scores numeric[] default null,p_notes text default null,p_independent boolean default false) returns jsonb language sql security invoker set search_path='' as $$select private.bv_luna_real_validation_v1(p_action,p_id,p_scores,p_notes,p_independent)$$;
revoke all on function public.bv_luna_real_validation_v1(text,uuid,numeric[],text,boolean) from public,anon,authenticated;
grant execute on function public.bv_luna_real_validation_v1(text,uuid,numeric[],text,boolean) to authenticated;
