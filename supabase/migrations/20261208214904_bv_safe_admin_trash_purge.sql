
create table private.bv_trash_purge_audit_v1(
 id uuid primary key default gen_random_uuid(), actor_id uuid not null, item_kind text not null check(item_kind in ('proposal','course','classroom','section')), item_id uuid not null, created_at timestamptz not null default now()
);
alter table private.bv_trash_purge_audit_v1 enable row level security;
revoke all on private.bv_trash_purge_audit_v1 from public,anon,authenticated;
CREATE OR REPLACE FUNCTION private.bv_guard_proposal_archive()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$ begin
if TG_OP='DELETE' then
 if current_user <> 'postgres' then raise exception 'Use a lixeira administrativa'; end if;
 if auth.uid() is null or public.current_staff_role() is distinct from 'admin' then raise exception 'Administrador com 2FA necessário'; end if;
 if old.archived_at is null or old.published or old.collection_pdf_path is not null or old.genre_guidance_pdf_path is not null then raise exception 'Proposta ativa ou com arquivos: exclusão bloqueada'; end if;
 if private.bv_fk_dependency_v320('public.assignments'::regclass,old.id) is not null then raise exception 'Proposta com histórico vinculado: exclusão bloqueada'; end if;
 return old;
end if;
if TG_OP='INSERT' then if new.archived_at is not null or new.archived_by is not null then raise exception 'Nova proposta não pode nascer arquivada'; end if; return new; end if;
if new.archived_at is distinct from old.archived_at or new.archived_by is distinct from old.archived_by then
if public.current_staff_role() is distinct from 'admin' or auth.uid() is null then raise exception 'Administrador necessário'; end if;
if new.archived_at is not null then
if exists(select 1 from public.submissions where assignment_id=old.id) then raise exception 'Proposta possui entregas; utilize Ocultar'; end if;
new.archived_at=clock_timestamp();new.archived_by=auth.uid();new.published=false;
else new.archived_by=null;new.published=false;end if;
end if;return new;end $function$
;
create or replace function public.bv_block_course_hard_delete_v1() returns trigger language plpgsql set search_path='' as $$
begin
 if current_user <> 'postgres' then raise exception 'Use a lixeira administrativa'; end if;
 if auth.uid() is null or public.current_staff_role() is distinct from 'admin' then raise exception 'Administrador com 2FA necessário'; end if;
 if old.deleted_at is null or old.published or old.cover_path is not null then raise exception 'Curso ativo ou com arquivos: exclusão bloqueada'; end if;
 if private.bv_fk_dependency_v320('public.courses'::regclass,old.id) is not null then raise exception 'Curso com histórico vinculado: exclusão bloqueada'; end if;
 return old;
end $$;
create function private.bv_admin_trash_purge_v1(p_kind text,p_id uuid,p_confirmation text) returns boolean language plpgsql security definer set search_path='' as $$
declare actor uuid:=auth.uid(); archived boolean; removed integer;
begin
 if actor is null or public.current_staff_role() is distinct from 'admin' then raise exception 'Administrador com 2FA necessário' using errcode='42501'; end if;
 if p_confirmation is distinct from 'APAGAR' then raise exception 'Digite APAGAR para confirmar.'; end if;
 if p_kind='proposal' then
   select a.archived_at is not null into archived from public.assignments a where a.id=p_id for update;
   if archived is distinct from true then raise exception 'Somente itens na lixeira podem ser apagados.'; end if;
   delete from public.assignments where id=p_id; get diagnostics removed=row_count;
 elsif p_kind='course' then
   select c.deleted_at is not null into archived from public.courses c where c.id=p_id for update;
   if archived is distinct from true then raise exception 'Somente itens na lixeira podem ser apagados.'; end if;
   delete from public.courses where id=p_id; get diagnostics removed=row_count;
 elsif p_kind='classroom' then
   select c.deleted_at is not null into archived from public.classrooms c where c.id=p_id for update;
   if archived is distinct from true then raise exception 'Somente itens na lixeira podem ser apagados.'; end if;
   if private.bv_delete_empty_classroom_v320(p_id) is true then removed:=1; end if;
 elsif p_kind='section' then
   select s.deleted_at is not null into archived from public.classroom_sections s where s.id=p_id for update;
   if archived is distinct from true then raise exception 'Somente itens na lixeira podem ser apagados.'; end if;
   if private.bv_delete_empty_section_v320(p_id) is true then removed:=1; end if;
 else raise exception 'Categoria não permitida para exclusão definitiva.';
 end if;
 if removed is distinct from 1 then raise exception 'Nenhum item removido.'; end if;
 insert into private.bv_trash_purge_audit_v1(actor_id,item_kind,item_id) values(actor,p_kind,p_id);
 return true;
end $$;
revoke all on function private.bv_admin_trash_purge_v1(text,uuid,text) from public,anon,authenticated;
grant execute on function private.bv_admin_trash_purge_v1(text,uuid,text) to authenticated;
create function public.bv_admin_trash_purge_v1(p_kind text,p_id uuid,p_confirmation text) returns boolean language sql security invoker set search_path='' as $$select private.bv_admin_trash_purge_v1(p_kind,p_id,p_confirmation)$$;
revoke all on function public.bv_admin_trash_purge_v1(text,uuid,text) from public,anon,authenticated;
grant execute on function public.bv_admin_trash_purge_v1(text,uuid,text) to authenticated;
