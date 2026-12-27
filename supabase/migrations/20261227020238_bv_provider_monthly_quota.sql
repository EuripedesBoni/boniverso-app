alter table private.bv_ext_usage add column rid uuid default gen_random_uuid() primary key, add column qty int, add column pending boolean not null default false;
update private.bv_ext_usage set qty=units/2;
alter table private.bv_ext_usage alter column qty set not null;
select cron.schedule('bv_ext_clean','13 * * * *',$cron$
update private.bv_question_attempt a set questions=(select jsonb_agg(jsonb_build_object('id',v->'id','topic',v->'topic','prompt','Prazo de consulta encerrado','options','[]'::jsonb,'expired',true) order by n) from jsonb_array_elements(a.questions) with ordinality t(v,n)),answers=coalesce((select jsonb_object_agg(key,value-'explanations') from jsonb_each(a.answers)),'{}'::jsonb)
where a.questions->0->>'provider'='adq' and a.created_at<now()-interval '24 hours';
delete from private.bv_ext_usage where ts<now()-interval '65 days';
$cron$);
create function public.bv_ext_limit(u uuid,n int,staff boolean,settle uuid default null,actual int default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare today0 timestamptz:=date_trunc('day',now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo';
month0 timestamptz:=date_trunc('month',now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo';
dd int;mm int;gd int;gm int;rid0 uuid;err text;cost int;cap int:=case when staff then 40 else 20 end;mc int:=case when staff then 100 else 30 end;
begin
if u is null or n is null or n not in (0,1,5,10,15,20) then raise exception 'Invalid reservation';end if;
perform pg_advisory_xact_lock(27832661);
if settle is not null then
update private.bv_ext_usage v set qty=actual,pending=false where v.rid=settle and v.uid=u and v.pending and actual between 0 and v.qty;
if not found then raise exception 'Invalid settlement';end if;
end if;
cost:=case when n=1 then 1 else 2*n end;
select coalesce(sum(v.units) filter(where ts>=today0),0),coalesce(sum(v.units),0),
coalesce(sum(v.qty) filter(where v.uid=u and ts>=today0 and (not pending or ts>now()-interval '5 minutes')),0),
coalesce(sum(v.qty) filter(where v.uid=u and (not pending or ts>now()-interval '5 minutes')),0)
into gd,gm,dd,mm from private.bv_ext_usage v where ts>=month0;
if n>0 then
if gm+cost>4000 then err:='Limite mensal do aplicativo atingido.';
elsif gd+cost>420 then err:='Limite diário do aplicativo atingido.';
elsif n>1 and mm+n>mc then err:='Saldo mensal insuficiente para este lote.';
elsif n>1 and dd+n>cap then err:='Saldo diário insuficiente para este lote.';
elsif (select coalesce(sum(units),0) from private.bv_ext_usage where ts>now()-interval '1 minute')+cost>100 then err:='Muitas consultas. Aguarde um minuto.';
else
insert into private.bv_ext_usage(uid,units,qty,pending) values(u,cost,case when n=1 then 0 else n end,n>1) returning rid into rid0;
gd:=gd+cost;gm:=gm+cost;if n>1 then dd:=dd+n;mm:=mm+n;end if;
end if;end if;
return jsonb_build_object('id',rid0,'error',err,'daily',dd,'monthly',mm,'dailyCap',cap,'monthlyCap',mc,'dayUsed',gd,'monthUsed',gm,'available',greatest(0,least(cap-dd,mc-mm,(420-gd)/2,(4000-gm)/2)));
end $$;
revoke all on function public.bv_ext_limit(uuid,int,boolean,uuid,int) from public,anon,authenticated;
grant execute on function public.bv_ext_limit(uuid,int,boolean,uuid,int) to service_role;
CREATE OR REPLACE FUNCTION public.bv_ext_gate(c uuid, units integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u uuid:=auth.uid(); r text; day0 timestamptz:=date_trunc('day',now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo'; used int; mine int;
begin
if u is null or not private.bv_account_access_allowed_v1() or private.bv_my_course_only() then raise exception 'Acesso restrito';end if;
r:=private.current_staff_role();
if not coalesce(private.bv_study_course_allowed(c),false) and not (coalesce(r,'') in ('admin','teacher') and units=0) then raise exception 'Curso não autorizado';end if;
if units is distinct from 0 then raise exception 'Limite inválido';end if;
perform pg_advisory_xact_lock(27832661);
select coalesce(sum(v.units),0),coalesce(sum(v.units) filter(where v.uid=u),0) into used,mine from private.bv_ext_usage v where ts>=day0;
return jsonb_build_object('role',coalesce(r,'student'),'allowed',coalesce(private.bv_study_course_allowed(c),false),'uid',u,'used',used+units,'mine',mine+units,'ready',exists(select 1 from vault.secrets where name='BV_QUESTOES_PROVIDER'));
end $function$
;