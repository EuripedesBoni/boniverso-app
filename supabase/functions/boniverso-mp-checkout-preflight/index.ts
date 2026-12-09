const origins=new Set(['https://app.boniverso.com.br','https://euripedesboni.github.io']);
Deno.serve(async(req)=>{
 const origin=req.headers.get('origin')||'';
 const headers:Record<string,string>={'Cache-Control':'no-store','Vary':'Origin','Access-Control-Allow-Headers':'authorization,apikey,content-type,x-client-info','Access-Control-Allow-Methods':'POST,OPTIONS'};
 if(origins.has(origin))headers['Access-Control-Allow-Origin']=origin;
 const out=(body:unknown,status=200)=>Response.json(body,{status,headers});
 if(origin&&!origins.has(origin))return out({error:'origin'},403);
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers});
 if(req.method!=='POST')return out({error:'method'},405);
 try{
  const bearer=req.headers.get('authorization')||'';
  if(!/^Bearer \S+$/.test(bearer))return out({error:'login_required'},401);
  const host=Deno.env.get('SUPABASE_URL'),anon=Deno.env.get('SUPABASE_ANON_KEY'),key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if(!host||!anon||!key)return out({error:'not_configured'},503);
  const auth=await fetch(host+'/auth/v1/user',{headers:{apikey:anon,Authorization:bearer}});
  if(!auth.ok)return out({error:'invalid_session'},401);
  const user=await auth.json();
  if(!user.id||!user.email||!user.email_confirmed_at)return out({error:'confirmed_email_required'},403);
  const body=await req.json().catch(()=>null);
  if(!['basic','plus','prime'].includes(body?.plan))return out({error:'invalid_plan'},400);
  // Client cannot choose an environment or override the price.
  const res=await fetch(host+'/rest/v1/rpc/bv_mp_service_plan_lookup',{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify({p_plan:body.plan,p_environment:'production'})});
  if(!res.ok)return out({error:'catalog_unavailable'},503);
  const rows=await res.json(),plan=rows?.[0];
  if(!plan||!Number.isInteger(plan.price_cents)||plan.price_cents<=0)return out({error:'plan_unavailable'},409);
  // Preflight only. A separate audited checkout flow must obtain explicit recurring-payment consent.
  return out({plan:body.plan,price_cents:plan.price_cents,currency:'BRL',interval:'month',checkout_enabled:false,mode:'preflight',commercial_flag:plan.checkout_enabled===true});
 }catch{return out({error:'temporary_failure'},503);}
});