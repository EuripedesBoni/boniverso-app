// Test-only endpoint. Never use production credentials here.
const origins=new Set(['https://app.boniverso.com.br','https://euripedesboni.github.io']);
Deno.serve(async req=>{
 const origin=req.headers.get('origin')||'';
 const headers:Record<string,string>={'Cache-Control':'no-store','Vary':'Origin','Access-Control-Allow-Headers':'authorization,apikey,content-type,x-client-info','Access-Control-Allow-Methods':'POST,OPTIONS'};
 if(origins.has(origin))headers['Access-Control-Allow-Origin']=origin;
 const out=(data:unknown,status=200)=>Response.json(data,{status,headers});
 if(origin&&!origins.has(origin))return out({error:'origin'},403);
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers});
 if(req.method!=='POST')return out({error:'method'},405);
 try{
  const bearer=req.headers.get('authorization')||'';
  if(!/^Bearer \S+$/.test(bearer))return out({error:'login_required'},401);
  const host=Deno.env.get('SUPABASE_URL'),anon=Deno.env.get('SUPABASE_ANON_KEY'),key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY'),token=Deno.env.get('MERCADO_PAGO_TEST_ACCESS_TOKEN');
  if(!host||!anon||!key||!token)return out({error:'not_configured'},503);
  const auth=await fetch(host+'/auth/v1/user',{headers:{apikey:anon,Authorization:bearer},signal:AbortSignal.timeout(10000)});
  if(!auth.ok)return out({error:'invalid_session'},401);
  const user=await auth.json();
  if(!user.id||!user.email||!user.email_confirmed_at)return out({error:'confirmed_email_required'},403);
  // Pilot access is limited to administrators with active accounts.
  const userRpc=async(name:string)=>{
   const r=await fetch(host+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:anon,Authorization:bearer,'Content-Type':'application/json'},body:'{}',signal:AbortSignal.timeout(10000)});
   if(!r.ok)return null;return r.json();
  };
  const [role,account,restricted]=await Promise.all([userRpc('current_staff_role'),userRpc('bv_my_account_status_v1'),userRpc('bv_my_course_only')]);
  if(role!=='admin'||account!=='active'||restricted!==false)return out({error:'admin_only'},403);
  const b=await req.json().catch(()=>null);
  if(!['basic','plus','prime'].includes(b?.plan))return out({error:'invalid_plan'},400);
  const rpc=async(name:string,body:unknown)=>{
   const r=await fetch(host+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(10000)});
   if(!r.ok)throw new Error('database_error');return r.json();
  };
  const p=(await rpc('bv_mp_test_plan_lookup',{p_plan:b.plan}))?.[0];
  const publicKey=(Deno.env.get('MERCADO_PAGO_TEST_PUBLIC_KEY')||'').trim();
  // Public keys have UUID structure; access tokens must never be returned to a browser.
  const keyReady=/^(?:TEST|APP_USR)-[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(publicKey)&&publicKey!==token;
  const keyState=!publicKey?'missing':keyReady?'format_ok':'invalid_format';
  // Prefix alone is not proof of test mode. Verify the expected test seller before enabling any request.
  let testSellerVerified=false;
  try{
   const seller=await fetch('https://api.mercadopago.com/users/me',{headers:{Authorization:'Bearer '+token},signal:AbortSignal.timeout(10000)});
   if(seller.ok){const u=await seller.json();testSellerVerified=String(u.id)==='3918020464'&&u.country_id==='BR';}
  }catch{}
  let testPlanVerified=false;
  if(testSellerVerified&&p&&/^[a-f0-9]{32}$/.test(p.provider_plan_id)){
   try{
    const plan=await fetch('https://api.mercadopago.com/preapproval_plan/'+p.provider_plan_id,{headers:{Authorization:'Bearer '+token},signal:AbortSignal.timeout(10000)});
    if(plan.ok){const v=await plan.json(),a=v.auto_recurring;testPlanVerified=v.id===p.provider_plan_id&&String(v.collector_id)==='3918020464'&&v.status==='active'&&a?.currency_id==='BRL'&&a.frequency===1&&a.frequency_type==='months'&&Math.round(Number(a.transaction_amount)*100)===p.price_cents;}
   }catch{}
  }
  const ready=keyReady&&testSellerVerified&&testPlanVerified&&token!==Deno.env.get('MERCADO_PAGO_PROD_ACCESS_TOKEN');
  if(b.action==='config')console.info('mp_pilot_readiness',JSON.stringify({plan:b.plan,keyReady,testSellerVerified,testPlanVerified,enabled:p?.checkout_enabled===true}));
  if(b.action==='config'){
   if(!p)return out({error:'plan_unavailable'},409);
   return out({environment:'test',price_cents:p.price_cents,checkout_enabled:p.checkout_enabled===true&&ready,public_key_configured:keyReady,public_key_state:keyState,test_seller_verified:testSellerVerified,test_plan_verified:testPlanVerified,public_key:p.checkout_enabled===true&&ready?publicKey:null});
  }
  if(!p||p.checkout_enabled!==true||!ready)return out({error:'checkout_disabled'},409);
  if(b.consent!==true||b.consent_version!=='monthly-v1'||b.price_cents!==p.price_cents)return out({error:'consent_or_price_mismatch'},400);
  if(typeof b.card_token_id!=='string'||! /^[a-zA-Z0-9_-]{16,128}$/.test(b.card_token_id))return out({error:'invalid_card_token'},400);
  const testBuyer=typeof b.test_buyer_email==='string'?b.test_buyer_email.trim().toLowerCase():'';
  if(!/^test_[a-z0-9_]+@testuser\.com$/.test(testBuyer)||testBuyer.length>120)return out({error:'test_buyer_required'},400);
  const checkout=await rpc('bv_mp_reserve_checkout_v2',{p_user:user.id,p_plan:b.plan,p_environment:'test',p_price:p.price_cents,p_consent_version:b.consent_version});
  if(typeof checkout!=='string')return out({error:'existing_checkout_review_required'},409);
  // Never log or persist card tokens. A timeout is ambiguous: leave reservation pending for manual review, never retry a charge blindly.
  const r=await fetch('https://api.mercadopago.com/preapproval',{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json','X-Idempotency-Key':checkout},body:JSON.stringify({preapproval_plan_id:p.provider_plan_id,external_reference:checkout,payer_email:testBuyer,card_token_id:b.card_token_id,status:'authorized',back_url:'https://app.boniverso.com.br/assinaturas.html'}),signal:AbortSignal.timeout(15000)});
  if(!r.ok)return out({error:'provider_review_required'},409);
  const m=await r.json();
  if(!m.id||m.external_reference!==checkout||m.preapproval_plan_id!==p.provider_plan_id||m.status!=='authorized'||m.auto_recurring?.currency_id!=='BRL'||m.auto_recurring.frequency!==1||m.auto_recurring.frequency_type!=='months'||Math.round(Number(m.auto_recurring.transaction_amount)*100)!==p.price_cents)return out({error:'provider_review_required'},409);
  const linked=await rpc('bv_mp_bind_checkout_v2',{p_id:checkout,p_user:user.id,p_environment:'test',p_provider_id:String(m.id),p_provider_plan:p.provider_plan_id,p_price:p.price_cents});
  if(linked!==true)return out({error:'provider_review_required'},409);
  return out({status:'authorized',environment:'test',access_granted:false});
 }catch{return out({error:'temporary_failure_review_required'},503);}
});