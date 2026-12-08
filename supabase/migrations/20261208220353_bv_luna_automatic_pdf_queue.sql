create or replace view private.bv_luna_pending_queue as
select s.id as submission_id,s.submitted_at,
case when s.attachment_path is null then 'text'::text else 'pdf'::text end as format,
'ready'::text as queue_state
from public.submissions s
join public.assignments a on a.id=s.assignment_id
left join public.ai_review_drafts d on d.submission_id=s.id
left join public.ai_generation_attempts g on g.submission_id=s.id
where s.status='submitted' and s.archived_at is null and a.published and a.archived_at is null and d.submission_id is null and g.submission_id is null;