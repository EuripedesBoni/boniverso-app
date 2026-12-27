create or replace function public.bv_ext_reconcile(u uuid,reservation uuid,delivered integer,cost integer) returns void language plpgsql security definer set search_path='' as $$
begin
perform pg_advisory_xact_lock(27832661);
update private.bv_ext_usage v set pending=false,qty=delivered,units=cost where v.uid=u and v.rid=reservation and v.pending and delivered between 0 and v.qty and cost between 2*delivered and v.units;
if not found then raise exception 'Reserva inválida';end if;
end $$;
revoke all on function public.bv_ext_reconcile(uuid,uuid,integer,integer) from public,anon,authenticated;
grant execute on function public.bv_ext_reconcile(uuid,uuid,integer,integer) to service_role;