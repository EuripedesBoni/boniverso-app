
-- Reaproveita avisos de publicação para matrículas tardias; não cria novos avisos globais.
-- Vincula material legado ao aviso original somente quando a correspondência é inequívoca.
WITH matches AS (
 SELECT n.id AS notice_id, min(m.id::text)::uuid AS material_id, min(m.course_id::text)::uuid AS course_id
 FROM public.boniverso_notices n JOIN public.boniverso_learning_resources m
 ON m.course_id=n.course_id AND n.title='Novo material: '||m.title
 WHERE n.event_type='lesson_new' AND n.audience='course' AND n.bv_source_id IS NULL
 GROUP BY n.id HAVING count(*)=1
)
UPDATE public.boniverso_notices n SET bv_source_kind='material',bv_source_id=m.material_id,bv_source_course_id=m.course_id
FROM matches m WHERE n.id=m.notice_id;

CREATE TABLE private.bv_email_access_events (
 user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 scope_kind text NOT NULL CHECK(scope_kind IN ('course','classroom')),
 scope_id uuid NOT NULL,
 granted_at timestamptz NOT NULL DEFAULT now(),
 PRIMARY KEY(user_id,scope_kind,scope_id)
);
ALTER TABLE private.bv_email_access_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.bv_email_access_events FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.bv_record_email_access_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $f$
DECLARE v_kind text; v_scope uuid; v_record boolean:=false;
BEGIN
 IF TG_TABLE_NAME='enrollments' THEN
  IF new.valid_until IS NOT NULL AND new.valid_until<=now() THEN RETURN new; END IF;
  v_kind:='course';v_scope:=new.course_id;
  IF TG_OP='INSERT' THEN v_record:=true;
  ELSE v_record:=old.user_id IS DISTINCT FROM new.user_id OR old.course_id IS DISTINCT FROM new.course_id
    OR (old.valid_until IS NOT NULL AND old.valid_until<=now()); END IF;
 ELSIF TG_TABLE_NAME='classroom_memberships' THEN
  IF new.status<>'active' THEN RETURN new; END IF;
  v_kind:='classroom';v_scope:=new.classroom_id;
  IF TG_OP='INSERT' THEN v_record:=true;
  ELSE v_record:=old.user_id IS DISTINCT FROM new.user_id OR old.classroom_id IS DISTINCT FROM new.classroom_id
    OR old.section_id IS DISTINCT FROM new.section_id OR old.status<>'active'; END IF;
 ELSE RETURN new; END IF;
 IF v_record THEN
  INSERT INTO private.bv_email_access_events(user_id,scope_kind,scope_id,granted_at)
  VALUES(new.user_id,v_kind,v_scope,now())
  ON CONFLICT(user_id,scope_kind,scope_id) DO UPDATE SET granted_at=excluded.granted_at;
 END IF;
 RETURN new;
END $f$;
REVOKE ALL ON FUNCTION private.bv_record_email_access_event() FROM PUBLIC,anon,authenticated,service_role;
CREATE TRIGGER bv_email_access_enrollment AFTER INSERT OR UPDATE OF user_id,course_id,valid_until ON public.enrollments
FOR EACH ROW EXECUTE FUNCTION private.bv_record_email_access_event();
CREATE TRIGGER bv_email_access_classroom AFTER INSERT OR UPDATE OF user_id,classroom_id,section_id,status ON public.classroom_memberships
FOR EACH ROW EXECUTE FUNCTION private.bv_record_email_access_event();

CREATE FUNCTION private.bv_email_catchup_candidates()
RETURNS TABLE(notice_id uuid,user_id uuid)
LANGUAGE sql STABLE SET search_path='' AS $f$
WITH sources AS (
 SELECT n.id,n.created_at,n.event_type,n.assignment_id,n.audience,n.classroom_id,n.section_id,n.course_id,n.bv_source_course_id,
 CASE WHEN n.event_type IN ('proposal_new','proposal_updated') THEN 'proposal' ELSE n.bv_source_kind END AS kind,
 CASE WHEN n.event_type IN ('proposal_new','proposal_updated') THEN n.assignment_id ELSE n.bv_source_id END AS source_id
 FROM public.boniverso_notices n
 WHERE (n.event_type IN ('proposal_new','proposal_updated') AND n.assignment_id IS NOT NULL)
 OR (n.event_type IN ('lesson_new','repertoire_new') AND n.bv_source_kind IS NOT NULL AND n.bv_source_id IS NOT NULL)
), publications AS (
 SELECT s.*,min(s.created_at) OVER(PARTITION BY s.kind,s.source_id) AS first_published
 FROM sources s
), eligible AS (
 SELECT s.id AS notice_id,r.user_id,s.kind,s.source_id,s.created_at
 FROM publications s
 CROSS JOIN LATERAL private.bv_essay_email_recipients(s.id) r
 JOIN auth.users u ON u.id=r.user_id
 LEFT JOIN public.classrooms cl ON cl.id=s.classroom_id
 WHERE (s.kind<>'proposal' OR private.bv_essay_retry_target_allowed(r.user_id,s.assignment_id))
 AND greatest(
 u.email_confirmed_at,
 (SELECT max(e.created_at) FROM public.enrollments e WHERE e.user_id=r.user_id AND e.course_id IN (s.course_id,s.bv_source_course_id,cl.paid_course_id) AND (e.valid_until IS NULL OR e.valid_until>now())),
 (SELECT max(m.joined_at) FROM public.classroom_memberships m WHERE m.user_id=r.user_id AND m.classroom_id=s.classroom_id AND m.status='active' AND (s.section_id IS NULL OR m.section_id=s.section_id)),
 (SELECT max(ev.granted_at) FROM private.bv_email_access_events ev WHERE ev.user_id=r.user_id AND ((ev.scope_kind='course' AND ev.scope_id IN (s.course_id,s.bv_source_course_id,cl.paid_course_id)) OR (ev.scope_kind='classroom' AND ev.scope_id=s.classroom_id)))
 ) > s.first_published
 AND NOT EXISTS (
 SELECT 1 FROM sources old_notice JOIN private.bv_essay_email_deliveries d ON d.notice_id=old_notice.id
 WHERE old_notice.kind=s.kind AND old_notice.source_id=s.source_id AND d.user_id=r.user_id
 AND (d.state<>'skipped' OR d.provider_status IS NOT NULL OR d.provider_id IS NOT NULL)
 )
)
SELECT DISTINCT ON(e.kind,e.source_id,e.user_id) e.notice_id,e.user_id
FROM eligible e ORDER BY e.kind,e.source_id,e.user_id,e.created_at DESC,e.notice_id DESC;
$f$;
REVOKE ALL ON FUNCTION private.bv_email_catchup_candidates() FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION private.bv_email_enqueue_late_enrollments()
RETURNS integer LANGUAGE plpgsql SET search_path='' AS $f$
DECLARE v_count integer;
BEGIN
 IF NOT pg_catalog.pg_try_advisory_xact_lock(7120261211::bigint) THEN RETURN 0; END IF;
 WITH candidates AS (
 SELECT c.notice_id,c.user_id FROM private.bv_email_catchup_candidates() c LIMIT 100
 ), inserted AS (
 INSERT INTO private.bv_essay_email_deliveries(notice_id,user_id)
 SELECT c.notice_id,c.user_id FROM candidates c
 ON CONFLICT(notice_id,user_id) DO UPDATE SET state='queued',next_try_at=now(),updated_at=now()
 WHERE bv_essay_email_deliveries.state='skipped' AND bv_essay_email_deliveries.provider_status IS NULL AND bv_essay_email_deliveries.provider_id IS NULL
 RETURNING 1
 )
 SELECT count(*)::integer INTO v_count FROM inserted;
 RETURN v_count;
END $f$;
REVOKE ALL ON FUNCTION private.bv_email_enqueue_late_enrollments() FROM PUBLIC,anon,authenticated,service_role;

-- A fila existente é despachada via Brevo a cada cinco minutos.
SELECT cron.schedule('boniverso-email-late-enrollments','4-59/5 * * * *','SELECT private.bv_email_enqueue_late_enrollments();');
;
