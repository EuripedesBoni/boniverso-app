create function public.bv_fin_declined(p_id uuid,p_user uuid) returns boolean language plpgsql set search_path='' as $$
begin
 update private.bv_mp_checkout_intents i set state='failed',updated_at=now()
 where i.id=p_id and i.user_id=p_user and i.environment='production' and i.state='pending'
 and i.provider_subscription_id is null and not exists(select 1 from private.bv_fin_payments f where f.checkout=i.id);
 return found;
end $$;
revoke all on function public.bv_fin_declined(uuid,uuid) from public,anon,authenticated;
grant execute on function public.bv_fin_declined(uuid,uuid) to service_role;