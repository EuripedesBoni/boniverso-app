-- Manutenção autorizada: arquiva exclusivamente três rascunhos de teste, mantendo entregas.
-- A exceção de manutenção existe somente dentro desta transação; a regra final continua exigindo administrador.
DO $migration$
BEGIN
 EXECUTE $temp$CREATE OR REPLACE FUNCTION private.bv_guard_proposal_archive()
RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $guard$
BEGIN
 IF TG_OP='DELETE' THEN
  IF current_user <> 'postgres' THEN RAISE EXCEPTION 'Use a lixeira administrativa'; END IF;
  IF auth.uid() IS NULL OR public.current_staff_role() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'Administrador com 2FA necessário'; END IF;
  IF old.archived_at IS NULL OR old.published OR old.collection_pdf_path IS NOT NULL OR old.genre_guidance_pdf_path IS NOT NULL THEN RAISE EXCEPTION 'Proposta ativa ou com arquivos: exclusão bloqueada'; END IF;
  IF private.bv_fk_dependency_v320('public.assignments'::regclass,old.id) IS NOT NULL THEN RAISE EXCEPTION 'Proposta com histórico vinculado: exclusão bloqueada'; END IF;
  RETURN old;
 END IF;
 IF TG_OP='INSERT' THEN
  IF new.archived_at IS NOT NULL OR new.archived_by IS NOT NULL THEN RAISE EXCEPTION 'Nova proposta não pode nascer arquivada'; END IF;
  RETURN new;
 END IF;
 IF new.archived_at IS DISTINCT FROM old.archived_at OR new.archived_by IS DISTINCT FROM old.archived_by THEN
  IF current_user='postgres' AND auth.uid() IS NULL AND old.title IN ('TESTE — Carta ao diretor da escola','TESTE BONIVERSO AI — Pré-correção com Luna','ATIVIDADE DE TESTE — Redação diagnóstica')
   AND NOT old.published AND old.archived_at IS NULL AND new.archived_at IS NOT NULL
   AND EXISTS(SELECT 1 FROM private.staff_members sm WHERE sm.user_id=new.archived_by AND sm.role='admin')
   AND NOT EXISTS(SELECT 1 FROM public.submissions s WHERE s.assignment_id=old.id AND (s.archived_at IS NULL OR s.archived_for_retry)) THEN
    new.archived_at=clock_timestamp();new.published=false;RETURN new;
  END IF;
  IF auth.uid() IS NULL OR public.current_staff_role() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'Administrador necessário'; END IF;
  IF new.archived_at IS NOT NULL THEN
   IF EXISTS(SELECT 1 FROM public.submissions s WHERE s.assignment_id=old.id AND (old.published OR s.archived_at IS NULL OR s.archived_for_retry)) THEN
    RAISE EXCEPTION 'Proposta com entregas ativas, histórico de novas tentativas ou ainda publicada; utilize Ocultar';
   END IF;
   new.archived_at=clock_timestamp();new.archived_by=auth.uid();new.published=false;
  ELSE new.archived_by=null;new.published=false;
  END IF;
 END IF;
 RETURN new;
END
$guard$;$temp$;
 EXECUTE $operation$DO $data$
DECLARE v_actor uuid; v_count integer; v_changed integer;
BEGIN
 SELECT count(*) INTO v_count FROM public.assignments WHERE title IN ('TESTE — Carta ao diretor da escola','TESTE BONIVERSO AI — Pré-correção com Luna','ATIVIDADE DE TESTE — Redação diagnóstica') AND archived_at IS NULL;
 IF v_count=0 THEN RETURN; END IF;
 IF v_count<>3 OR (SELECT count(DISTINCT title) FROM public.assignments WHERE title IN ('TESTE — Carta ao diretor da escola','TESTE BONIVERSO AI — Pré-correção com Luna','ATIVIDADE DE TESTE — Redação diagnóstica') AND archived_at IS NULL)<>3 THEN RAISE EXCEPTION 'Conjunto de testes não corresponde ao esperado'; END IF;
 SELECT user_id INTO STRICT v_actor FROM private.staff_members WHERE role='admin';
 UPDATE public.assignments a SET archived_at=clock_timestamp(),archived_by=v_actor,published=false
 WHERE a.title IN ('TESTE — Carta ao diretor da escola','TESTE BONIVERSO AI — Pré-correção com Luna','ATIVIDADE DE TESTE — Redação diagnóstica') AND a.archived_at IS NULL AND NOT a.published
 AND NOT EXISTS(SELECT 1 FROM public.submissions s WHERE s.assignment_id=a.id AND (s.archived_at IS NULL OR s.archived_for_retry));
 GET DIAGNOSTICS v_changed=ROW_COUNT;
 IF v_changed<>3 THEN RAISE EXCEPTION 'Arquivamento incompleto; operação cancelada'; END IF;
END $data$;$operation$;
 EXECUTE $final$CREATE OR REPLACE FUNCTION private.bv_guard_proposal_archive()
RETURNS trigger LANGUAGE plpgsql SET search_path TO ''
AS $guard$
BEGIN
 IF TG_OP='DELETE' THEN
  IF current_user <> 'postgres' THEN RAISE EXCEPTION 'Use a lixeira administrativa'; END IF;
  IF auth.uid() IS NULL OR public.current_staff_role() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'Administrador com 2FA necessário'; END IF;
  IF old.archived_at IS NULL OR old.published OR old.collection_pdf_path IS NOT NULL OR old.genre_guidance_pdf_path IS NOT NULL THEN RAISE EXCEPTION 'Proposta ativa ou com arquivos: exclusão bloqueada'; END IF;
  IF private.bv_fk_dependency_v320('public.assignments'::regclass,old.id) IS NOT NULL THEN RAISE EXCEPTION 'Proposta com histórico vinculado: exclusão bloqueada'; END IF;
  RETURN old;
 END IF;
 IF TG_OP='INSERT' THEN
  IF new.archived_at IS NOT NULL OR new.archived_by IS NOT NULL THEN RAISE EXCEPTION 'Nova proposta não pode nascer arquivada'; END IF;
  RETURN new;
 END IF;
 IF new.archived_at IS DISTINCT FROM old.archived_at OR new.archived_by IS DISTINCT FROM old.archived_by THEN
  IF auth.uid() IS NULL OR public.current_staff_role() IS DISTINCT FROM 'admin' THEN RAISE EXCEPTION 'Administrador necessário'; END IF;
  IF new.archived_at IS NOT NULL THEN
   IF EXISTS(SELECT 1 FROM public.submissions s WHERE s.assignment_id=old.id AND (old.published OR s.archived_at IS NULL OR s.archived_for_retry)) THEN
    RAISE EXCEPTION 'Proposta com entregas ativas, histórico de novas tentativas ou ainda publicada; utilize Ocultar';
   END IF;
   new.archived_at=clock_timestamp();new.archived_by=auth.uid();new.published=false;
  ELSE new.archived_by=null;new.published=false;
  END IF;
 END IF;
 RETURN new;
END
$guard$;$final$;
END $migration$;
;
