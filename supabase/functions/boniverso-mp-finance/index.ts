function annualMatches(p:any,ref:string,price:number){
 return /^\d{1,32}$/.test(String(p.id))&&p.external_reference===ref&&p.live_mode===true&&String(p.collector_id)==='2943659646'&&
 p.currency_id==='BRL'&&p.payment_type_id==='credit_card'&&Number(p.transaction_amount)===price/100&&Number(p.installments)===12&&
 Number(p.transaction_details?.total_paid_amount)===price/100&&Number(p.transaction_details?.installment_amount)===price/1200;
}
async function annualPayment(get:(path:string)=>Promise<any>,ref:string){
 const result=await get('/v1/payments/search?external_reference='+encodeURIComponent(ref));
 const matches=result.results?.filter((x:any)=>x.external_reference===ref);
 if(matches?.length!==1||!/^\d{1,32}$/.test(String(matches[0].id)))return null;
 const p=await get('/v1/payments/'+matches[0].id);
 return String(p.id)===String(matches[0].id)?p:null;
}
function pixOrder(reference:string,price:number,payer:{email:string,first_name?:string}){
 const amount=(price/100).toFixed(2);
 return {type:'online',external_reference:reference,total_amount:amount,payer,
  transactions:{payments:[{amount,expiration_time:'PT1H',payment_method:{id:'pix',type:'bank_transfer'}}]}};
}
function validateOrder(order:any,reference:string,price:number){
 const items=order?.transactions?.payments;
 if(!order?.id||order.external_reference!==reference||Number(order.total_amount)!==price/100||
    !Array.isArray(items)||items.length!==1||items[0]?.payment_method?.id!=='pix'||Number(items[0].amount)!==price/100)throw Error('pix_order_mismatch');
 return items[0].payment_method;
}
async function findPix(get:(path:string)=>Promise<any>,ref:string,price:number,seller:string){
 const result=await get('/v1/payments/search?external_reference='+encodeURIComponent(ref));
 const matches=result.results?.filter((x:any)=>x.external_reference===ref);
 if(!matches?.length)return null;
 if(matches.length!==1||!/^\d{1,32}$/.test(String(matches[0].id)))throw Error('ambiguous_pix');
 const p=await get('/v1/payments/'+matches[0].id);
 if(String(p.id)!==String(matches[0].id)||p.external_reference!==ref||p.payment_method_id!=='pix'||String(p.collector_id)!==seller||
   p.currency_id!=='BRL'||Number(p.transaction_amount)!==price/100)throw Error('pix_mismatch');
 return p;
}
// Subscription checkout. Sales require both the operator switch and an active mapped plan.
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
  const host=Deno.env.get('SUPABASE_URL'),anon=Deno.env.get('SUPABASE_ANON_KEY'),key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY'),token=Deno.env.get('MERCADO_PAGO_PROD_ACCESS_TOKEN');
  if(!host||!anon||!key||!token)return out({error:'not_configured'},503);
  const auth=await fetch(host+'/auth/v1/user',{headers:{apikey:anon,Authorization:bearer},signal:AbortSignal.timeout(10000)});
  if(!auth.ok)return out({error:'invalid_session'},401);
  const user=await auth.json();
  if(!user.id||!user.email||!user.email_confirmed_at)return out({error:'confirmed_email_required'},403);
  const b=await req.json().catch(()=>null);
  if(!['basic','plus','prime'].includes(b?.plan)||!['yearPix','yearPixConfig','annualConfig','annual','config','subscribe','pix','resumePix','cancel','card','cardConfig'].includes(b?.action))return out({error:'invalid_request'},400);
  const closed=()=>out({checkout_enabled:false,plan:b.plan});

  const userRpc=async(name:string)=>{
   const r=await fetch(host+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:anon,Authorization:bearer,'Content-Type':'application/json'},body:'{}',signal:AbortSignal.timeout(10000)});
   if(!r.ok)throw Error("unavailable");return r.json();
  };
  const [account,restricted]=await Promise.all([userRpc('bv_my_account_status_v1'),userRpc('bv_my_course_only')]);
  if(account!=='active'||restricted!==false)return out({error:'access_denied'},403);
  const rpc=async(name:string,body:unknown)=>{
   const r=await fetch(host+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(10000)});
   if(!r.ok)throw new Error('database_error');return r.json();
  };
  const mgmt=['resumePix','cancel','card','cardConfig'].includes(b.action);
  if(!mgmt&&Deno.env.get('BV_MP_SALES_ENABLED')!=='true')return closed();
  const p=(await rpc('bv_mp_service_plan_lookup',{p_plan:b.plan,p_environment:'production'}))?.[0];
  const expected=new Map([['basic',4990],['plus',5990],['prime',8990]]);
  if(!p||(!mgmt&&!p.checkout_enabled)||p.price_cents!==expected.get(b.plan))return closed();
  // Active access is checked under the beneficiary lock in the reservation RPC.
  const publicKey=(Deno.env.get('MERCADO_PAGO_PROD_PUBLIC_KEY')||'').trim();
  // Public keys have UUID structure; access tokens must never be returned to a browser.
  const keyReady=/^APP_USR-[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(publicKey)&&publicKey!==token;
  let sellerVerified=false;
  try{
   const seller=await fetch('https://api.mercadopago.com/users/me',{headers:{Authorization:'Bearer '+token},signal:AbortSignal.timeout(10000)});
   if(seller.ok){const u=await seller.json();sellerVerified=String(u.id)==='2943659646'&&u.country_id==='BR';}
  }catch{}
  if(!sellerVerified||token===Deno.env.get('MERCADO_PAGO_TEST_ACCESS_TOKEN'))return closed();
  // Never unlock a timed-out, conflicting or otherwise ambiguous charge.
  let student=user.id;
  const reserve=async(method:string)=>{
   const sig=b.signature;
   if(!sig||sig.accept!==true||sig.notice!==true||sig.plan!==b.plan||sig.method!==method||sig.price!==p.price_cents||!sig.link||!sig.name||!sig.hash||!sig.version)return null;
   const order=await rpc('bv_legal_reserve_v1',{p_actor:user.id,p_plan:b.plan,p_price:p.price_cents,p_consent:method,p_signature:sig});
   if(!order?.student||!order?.id)return null;
   student=order.student;
   return order.id;
  };
  const declined=async(r:Response,id:string)=>{
   if(![400,401,403,422].includes(r.status))return false;
   const failure=await r.json().catch(()=>null);
   if(!failure||failure.id||failure.payment_id||failure.status==='pending'||failure.status==='approved'||!(failure.error||failure.message||failure.cause||failure.errors?.length))return false;
   return await rpc('bv_fin_declined',{p_id:id,p_user:student})===true;
  };
  const mp=async(path:string,method='GET',data?:any,id?:string)=>{
   const r=await fetch('https://api.mercadopago.com'+path,{method,headers:{Authorization:'Bearer '+token,'Content-Type':'application/json',...(id?{'X-Idempotency-Key':id}:{})},body:data?JSON.stringify(data):undefined,signal:AbortSignal.timeout(15000)});
   if(!r.ok&&method==='POST'&&path==='/v1/orders'&&id&&await declined(r,id))return {declined:true};
   if(!r.ok)throw Error('provider');return r.json();
  };
  if(b.action==='annualConfig'||b.action==='annual'){
   if(!keyReady||Deno.env.get('BV_MP_ANNUAL_ENABLED')!=='true')return closed();
   const price=Math.floor(p.price_cents*95/100)*12,amount=(price/100).toFixed(2);
   p.price_cents=price;
   if(b.action==='annualConfig')return out({price_cents:price,public_key:publicKey,installments:12});
   if(b.consent!==true||b.price_cents!==price||b.consent_version!=='annual12-v1'||b.installments!==12||
      b.signature?.unit!==price/12||b.signature?.interestFree!==true||b.signature?.installments!==12||
      typeof b.card_token_id!=='string'||!/^[-a-zA-Z0-9_]{16,128}$/.test(b.card_token_id)||
      typeof b.payment_method_id!=='string'||!/^\w{2,32}$/.test(b.payment_method_id))return out({error:'annual_terms'},400);
   const id=await reserve('annual12-v1');
   if(!id)return out({error:'checkout_pending'},409);
   const review=()=>out({status:'review'});
   const order=await mp('/v1/orders','POST',{type:'online',processing_mode:'automatic',capture_mode:'manual',external_reference:id,
    total_amount:amount,payer:{email:user.email},transactions:{payments:[{amount,payment_method:{id:b.payment_method_id,type:'credit_card',token:b.card_token_id,installments:12}}]}},id);
   if(order.declined)return out({status:'declined'});
   if(!/^[A-Za-z0-9_-]{5,80}$/.test(order.id||'')||order.external_reference!==id||Number(order.total_amount)!==price/100||
      order.transactions?.payments?.length!==1||order.status_detail!=='waiting_capture')return review();
   const payment=await annualPayment(mp,id);
   if(!payment||payment.status!=='authorized'||!annualMatches(payment,id,price)||payment.payment_method_id!==b.payment_method_id)return review();
   if(await rpc('bv_fin_annual_bind',{p_id:id,p_user:student,p_payment:String(payment.id)})!==true)return review();
   const captured=await mp('/v1/orders/'+order.id+'/capture','POST',{},'capture-'+id);
   if(captured.id!==order.id||captured.status!=='processed')return review();
   return out({status:'processing'});
  }
  const contract=mgmt?await rpc('bv_fin_contract',{p_id:b.id,p_user:user.id}):null;
  const yearPix=b.action==='yearPix'||b.action==='yearPixConfig'||(b.action==='resumePix'&&contract?.kind==='pix-year-v1');
  const pixMethod=yearPix?'pix-year-v1':'pix-v1';
  if(yearPix){
   p.price_cents=p.price_cents*108/10;
   if(b.action==='yearPixConfig')return out({price_cents:p.price_cents,method:pixMethod});
   if(!mgmt&&(b.signature?.installments!==1||b.signature?.unit!==p.price_cents||b.signature?.fidelity12!==true||b.signature?.feePercent!==10))return out({error:'annual_terms'},400);
  }
  if(mgmt&&(!contract||contract.plan!==p.provider_plan_id||contract.price!==p.price_cents||!['authorized','paid'].includes(contract.state)))return out({error:'contract'},409);
  if(yearPix||b.action==='pix'||b.action==='resumePix'){
   if(mgmt&&contract.kind!==pixMethod)return out({error:'method'},409);
   if(!mgmt&&(b.consent!==true||b.price_cents!==p.price_cents||b.consent_version!==pixMethod))return out({error:'consent'},400);
   const id=mgmt?contract.id:await reserve(pixMethod);
   if(!id)return out({error:'existing'},409);
   let pix;
   if(mgmt){
    pix=await mp('/v1/payments/'+encodeURIComponent(contract.sub.slice(4)));
   }else{
    const order=await mp('/v1/orders','POST',pixOrder(id,p.price_cents,{email:user.email}),id);
    if(order.declined===true)return out({status:'declined'});
    const method=validateOrder(order,id,p.price_cents);
    pix=await findPix(mp,id,p.price_cents,'2943659646');
    // Search indexing can lag creation. The scheduled reconciler can only read and bind.
    if(!pix)return out({status:'indexing'});
    if(pix.status==='pending'&&!pix.point_of_interaction?.transaction_data?.qr_code){
     pix.point_of_interaction={transaction_data:method};
    }
   }
   if(!/^\d{1,32}$/.test(String(pix.id))||pix.external_reference!==id||pix.live_mode!==true||pix.payment_method_id!=='pix'||String(pix.collector_id)!=='2943659646'||pix.currency_id!=='BRL'||Number(pix.transaction_amount)!==p.price_cents/100||(mgmt&&contract.sub!=='pix_'+pix.id))throw Error('pix');
   if(!mgmt&&await rpc('bv_fin_pix_bind',{p_id:id,p_user:student,p_payment:String(pix.id)})!==true)throw Error('bind');
   const data=pix.point_of_interaction?.transaction_data;
   const expiry=Date.parse(pix.date_of_expiration);
   const waiting=pix.status==='pending'&&pix.status_detail==='pending_waiting_transfer';
   const payable=waiting&&Number.isFinite(expiry)&&expiry>Date.now();
   // Expiration hides the code. Only a provider-confirmed final state unlocks another checkout.
   return out({status:waiting&&expiry<=Date.now()?'expired_waiting_confirmation':pix.status,
    price_cents:p.price_cents,expiry:pix.date_of_expiration,code:payable?data?.qr_code:null,qr:payable?data?.qr_code_base64:null});
  }
  if(mgmt){
   if(contract.kind!=='monthly-v1')return out({error:'method'},409);
   const path='/preapproval/'+encodeURIComponent(contract.sub);
   const valid=(x:any)=>x.id===contract.sub&&x.external_reference===contract.id&&String(x.collector_id)==='2943659646'&&x.preapproval_plan_id===contract.plan;
   const before=await mp(path);
   if(!valid(before))throw Error('contract');
   if(b.action==='cardConfig')return keyReady?out({public_key:publicKey,price_cents:p.price_cents}):closed();
   if(b.consent!==true||b.price_cents!==p.price_cents)return out({error:'consent'},400);
   const cancel=b.action==='cancel';
   if(!cancel&&(before.status!=='authorized'||typeof b.card_token_id!=='string'||!/^[-a-zA-Z0-9_]{16,128}$/.test(b.card_token_id)))return out({error:'card'},400);
   const after=cancel&&before.status==='cancelled'?before:await mp(path,'PUT',cancel?{status:'cancelled'}:{card_token_id:b.card_token_id});
   if(!valid(after)||after.status!==(cancel?'cancelled':'authorized'))throw Error('update');
   if(cancel&&await rpc('bv_fin_cancel',{p_id:contract.id,p_sub:contract.sub})!==true)throw Error('sync');
   return out({status:cancel?'cancelled':'updated'});
  }
  let planVerified=false;
  if(sellerVerified&&p&&/^[a-f0-9]{32}$/.test(p.provider_plan_id)){
   try{
    const plan=await fetch('https://api.mercadopago.com/preapproval_plan/'+p.provider_plan_id,{headers:{Authorization:'Bearer '+token},signal:AbortSignal.timeout(10000)});
    if(plan.ok){const v=await plan.json(),a=v.auto_recurring;planVerified=v.id===p.provider_plan_id&&String(v.collector_id)==='2943659646'&&v.status==='active'&&a?.currency_id==='BRL'&&a.frequency===1&&a.frequency_type==='months'&&Math.round(Number(a.transaction_amount)*100)===p.price_cents;}
   }catch{}
  }
  const ready=keyReady&&sellerVerified&&planVerified&&token!==Deno.env.get('MERCADO_PAGO_TEST_ACCESS_TOKEN');
  if(!ready||publicKey===Deno.env.get('MERCADO_PAGO_TEST_PUBLIC_KEY'))return closed();
  if(b.action==='config')return out({plan:b.plan,price_cents:p.price_cents,currency:'BRL',interval:'month',checkout_enabled:true,public_key:publicKey});
  if(b.consent!==true||b.consent_version!=='monthly-v1'||b.price_cents!==p.price_cents)return out({error:'consent_or_price_mismatch'},400);
  if(typeof b.card_token_id!=='string'||! /^[a-zA-Z0-9_-]{16,128}$/.test(b.card_token_id))return out({error:'invalid_card_token'},400);
  const checkout=await reserve(b.consent_version);
  if(typeof checkout!=='string')return out({error:'existing_checkout_review_required'},409);
  // Never log or persist card tokens. A timeout is ambiguous: leave reservation pending for manual review, never retry a charge blindly.
  const r=await fetch('https://api.mercadopago.com/preapproval',{method:'POST',headers:{Authorization:'Bearer '+token,'Content-Type':'application/json','X-Idempotency-Key':checkout},body:JSON.stringify({preapproval_plan_id:p.provider_plan_id,external_reference:checkout,payer_email:user.email,card_token_id:b.card_token_id,status:'authorized',back_url:'https://app.boniverso.com.br/assinaturas.html'}),signal:AbortSignal.timeout(15000)});
  if(!r.ok)return await declined(r,checkout)?out({status:'declined'}):out({error:'provider_review_required'},409);
  const m=await r.json();
  if(!m.id||String(m.collector_id)!=="2943659646"||m.external_reference!==checkout||m.preapproval_plan_id!==p.provider_plan_id||m.status!=='authorized'||m.auto_recurring?.currency_id!=='BRL'||m.auto_recurring.frequency!==1||m.auto_recurring.frequency_type!=='months'||Math.round(Number(m.auto_recurring.transaction_amount)*100)!==p.price_cents)return out({error:'provider_review_required'},409);
  const linked=await rpc('bv_mp_bind_checkout_v2',{p_id:checkout,p_user:student,p_environment:'production',p_provider_id:String(m.id),p_provider_plan:p.provider_plan_id,p_price:p.price_cents});
  if(linked!==true)return out({error:'provider_review_required'},409);
  return out({status:'authorized',environment:'production',access_granted:false});
 }catch{return out({error:'temporary_failure_review_required'},503);}
});