alter function public.bv_infrastructure_metrics() set schema private;
revoke all on function private.bv_infrastructure_metrics() from public,anon;
grant execute on function private.bv_infrastructure_metrics() to authenticated,service_role;
create function public.bv_infrastructure_metrics() returns jsonb language sql security invoker set search_path='' as $$select private.bv_infrastructure_metrics()$$;
revoke all on function public.bv_infrastructure_metrics() from public,anon;
grant execute on function public.bv_infrastructure_metrics() to authenticated,service_role;