create table private.bv_ext_usage(uid uuid, ts timestamptz default now(), units int not null);
revoke all on private.bv_ext_usage from public,anon,authenticated;
create index on private.bv_ext_usage(ts);
create function public.bv_ext_gate(c uuid, units int) returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=auth.uid(); r text; day0 timestamptz:=date_trunc('day',now() at time zone 'America/Sao_Paulo') at time zone 'America/Sao_Paulo'; used int; mine int;
begin
if u is null or not private.bv_account_access_allowed_v1() or private.bv_my_course_only() then raise exception 'Acesso restrito';end if;
r:=private.current_staff_role();
if not coalesce(private.bv_study_course_allowed(c),false) and not (coalesce(r,'') in ('admin','teacher') and units=0) then raise exception 'Curso não autorizado';end if;
if units is null or units not in(0,10,20,30,40) then raise exception 'Limite inválido';end if;
perform pg_advisory_xact_lock(27832661);
select coalesce(sum(v.units),0),coalesce(sum(v.units) filter(where v.uid=u),0) into used,mine from private.bv_ext_usage v where ts>=day0;
if units>0 then
 if used+units>420 or mine+units>80 or (select coalesce(sum(v.units),0) from private.bv_ext_usage v where ts>now()-interval '1 minute')+units>100 then raise exception 'Limite de consultas do piloto atingido. Tente mais tarde.';end if;
 insert into private.bv_ext_usage(uid,units) values(u,units);
end if;
return jsonb_build_object('role',coalesce(r,'student'),'uid',u,'used',used+units,'mine',mine+units,'ready',exists(select 1 from vault.secrets where name='BV_QUESTOES_PROVIDER'));
end $$;
revoke all on function public.bv_ext_gate(uuid,int) from public,anon;
grant execute on function public.bv_ext_gate(uuid,int) to authenticated;
create function public.bv_ext_service(op text,p jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare a uuid; k uuid;begin
if op='read' then return (select to_jsonb(decrypted_secret) from vault.decrypted_secrets where name='BV_QUESTOES_PROVIDER');
elsif op='save' then
 if length(p->>'key') not between 12 and 500 then raise exception 'Chave inválida';end if;
 select id into k from vault.secrets where name='BV_QUESTOES_PROVIDER';
 if k is null then perform vault.create_secret(p->>'key','BV_QUESTOES_PROVIDER');else perform vault.update_secret(k,p->>'key');end if;return 'true';
elsif op='attempt' then
 insert into private.bv_question_attempt(user_id,course_id,mode,questions) values((p->>'uid')::uuid,(p->>'course')::uuid,'treino',p->'items') returning id into a;
 return jsonb_build_object('id',a,'questions',(select jsonb_agg(private.bv_question_display_v2(v,true) order by n) from jsonb_array_elements(p->'items') with ordinality t(v,n)));
end if;raise exception 'Operação inválida';end $$;
revoke all on function public.bv_ext_service(text,jsonb) from public,anon,authenticated;
grant execute on function public.bv_ext_service(text,jsonb) to service_role;
select cron.schedule('bv_ext_clean','13 * * * *',$cron$
update private.bv_question_attempt a set questions=(select jsonb_agg(jsonb_build_object('id',v->'id','topic',v->'topic','prompt','Prazo de consulta encerrado','options','[]'::jsonb,'expired',true) order by n) from jsonb_array_elements(a.questions) with ordinality t(v,n)),answers=coalesce((select jsonb_object_agg(key,value-'explanations') from jsonb_each(a.answers)),'{}'::jsonb)
where a.questions->0->>'provider'='adq' and a.created_at<now()-interval '24 hours';
delete from private.bv_ext_usage where ts<now()-interval '30 days';
$cron$);