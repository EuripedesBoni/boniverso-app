
ALTER TABLE public.boniverso_notices DROP CONSTRAINT boniverso_notices_event_type_check;
ALTER TABLE public.boniverso_notices ADD CONSTRAINT boniverso_notices_event_type_check CHECK (event_type IN ('proposal_new','proposal_updated','feedback_published','announcement','lesson_new','message_new','repertoire_new','luna_review_ready','essay_retry_opened','repertoire_staff_reminder'));
ALTER TABLE public.boniverso_notices ADD CONSTRAINT bv_repertoire_staff_reminder_scope CHECK (event_type<>'repertoire_staff_reminder' OR (audience='user' AND recipient_user IS NOT NULL AND assignment_id IS NULL AND submission_id IS NULL));
CREATE POLICY bv_repertoire_staff_reminder_only ON public.boniverso_notices AS RESTRICTIVE FOR SELECT TO authenticated USING (event_type<>'repertoire_staff_reminder' OR (recipient_user=(SELECT auth.uid()) AND (SELECT public.current_staff_role()) IN ('admin','teacher')));
CREATE UNIQUE INDEX bv_repertoire_reminder_once_week ON public.boniverso_notices(recipient_user,title) WHERE event_type='repertoire_staff_reminder';
CREATE FUNCTION private.bv_weekly_repertoire_staff_reminder() RETURNS integer LANGUAGE plpgsql SET search_path='' AS $f$
DECLARE week_date date:=date_trunc('week',now() AT TIME ZONE 'America/Sao_Paulo')::date; inserted integer;
BEGIN
 INSERT INTO public.boniverso_notices(event_type,audience,recipient_user,title,body)
 SELECT 'repertoire_staff_reminder','user',s.user_id,'Repertório semanal — '||to_char(week_date,'DD/MM/YYYY'),
 'Lembrete da equipe BoniVerso: preparar, revisar e publicar o repertório de autoridade desta semana. Conferir a biografia, os conceitos, as fontes, a licença da imagem e os exemplos de aplicação. Abra Menu > Repertórios semanais para cadastrar o PDF e publicar após revisão.'
 FROM private.staff_members s JOIN auth.users u ON u.id=s.user_id
 WHERE s.role IN ('admin','teacher') AND u.deleted_at IS NULL
 AND coalesce(u.banned_until,'-infinity'::timestamptz)<now()
 AND NOT EXISTS(SELECT 1 FROM private.bv_student_account_control_v1 ac WHERE ac.user_id=u.id AND ac.status IN ('blocked','deleted'))
 ON CONFLICT(recipient_user,title) WHERE event_type='repertoire_staff_reminder' DO NOTHING;
 GET DIAGNOSTICS inserted=ROW_COUNT; RETURN inserted;
END $f$;
REVOKE ALL ON FUNCTION private.bv_weekly_repertoire_staff_reminder() FROM PUBLIC,anon,authenticated,service_role;
SELECT cron.schedule('boniverso-weekly-repertoire-staff-reminder','0 11 * * 1','SELECT private.bv_weekly_repertoire_staff_reminder();');
;
