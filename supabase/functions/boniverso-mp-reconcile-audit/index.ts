// Reconcile signed events against provider records. No payment creation.
const out=(body:unknown,status=200)=>Response.json(body,{status,headers:{'Cache-Control':'no-store'}});
const uuid=(x:unknown)=>typeof x==='string'&&/^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(x);
const idOk=(x:unknown)=>/^[a-zA-Z0-9_-]{1,128}$/.test(String(x??''));
const cents=(x:unknown)=>{if(!/^\d+(\.\d{1,2})?$/.test(String(x)))return null;const n=Math.round(Number(x)*100);return Number.isSafeInteger(n)&&n>0&&n<=2147483647?n:null;};
Deno.serve(async req=>{
 if(req.method!=='POST')return out({error:'method'},405);
 const candidate=req.headers.get('x-bv-cron')||'';
 if(!/^[a-f0-9]{64}$/.test(candidate))return out({error:'forbidden'},403);
 const host=Deno.env.get('SUPABASE_URL'),key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
 if(!host||!key)return out({error:'not_configured'},503);
 const rpc=async(name:string,body:unknown={})=>{
  const r=await fetch(host+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(10000)});
  if(!r.ok)throw new Error('database_error');return r.json().catch(()=>null);
 };
 try {
  if(await rpc('bv_external_cron_authorized',{candidate})!==true)return out({error:'forbidden'},403);
  const jobs=await rpc('bv_mp_pending_observations');
  if(!Array.isArray(jobs))return out({error:'queue_unavailable'},503);
  let recorded=0,deferred=0;
  for(const job of jobs.slice(0,10)){
   let ok=false;
   try{
    if(!['test','production'].includes(job.environment)||!idOk(job.resource_id))throw new Error('invalid_job');
    const token=Deno.env.get(job.environment==='production'?'MERCADO_PAGO_PROD_ACCESS_TOKEN':'MERCADO_PAGO_TEST_ACCESS_TOKEN');
    if(!token||token===Deno.env.get(job.environment==='production'?'MERCADO_PAGO_TEST_ACCESS_TOKEN':'MERCADO_PAGO_PROD_ACCESS_TOKEN'))throw new Error('missing_token');
    const get=async(path:string)=>{
     const r=await fetch('https://api.mercadopago.com'+path,{headers:{Authorization:'Bearer '+token},signal:AbortSignal.timeout(10000)});
     if(!r.ok)throw new Error('provider_unavailable');return r.json();
    };
    let invoice:any=null,subscription:any;
    let invoiceId=job.resource_id;
    if(job.topic==='payment'){
     invoiceId=await rpc('bv_mp_invoice_for_payment_v3',{p_env:job.environment,p_payment:job.resource_id});
     if(!idOk(invoiceId))throw Error('invoice_not_yet_linked');
    }
    if(job.topic==='subscription_authorized_payment'||job.topic==='payment'){
     invoice=await get('/authorized_payments/'+encodeURIComponent(invoiceId));
     if(String(invoice.id)!==invoiceId||!idOk(invoice.preapproval_id))throw new Error('invalid_invoice');
     subscription=await get('/preapproval/'+encodeURIComponent(invoice.preapproval_id));
     if(String(subscription.id)!==String(invoice.preapproval_id))throw new Error('mismatch');
    }else if(job.topic==='subscription_preapproval'){
     subscription=await get('/preapproval/'+encodeURIComponent(job.resource_id));
     if(String(subscription.id)!==job.resource_id)throw new Error('mismatch');
    }else throw new Error('unsupported');
    const expectedSeller=job.environment==='production'?'2943659646':'3918020464';
    if(String(subscription.collector_id)!==expectedSeller)throw Error('seller_mismatch');
    const recurring=subscription.auto_recurring;
    if(!uuid(subscription.external_reference)||!idOk(subscription.preapproval_plan_id)||recurring?.currency_id!=='BRL'||recurring.frequency!==1||recurring.frequency_type!=='months')throw new Error('invalid_subscription');
    const amount=cents(recurring.transaction_amount);
    if(amount===null||invoice&&(invoice.currency_id!=='BRL'||cents(invoice.transaction_amount)!==amount))throw new Error('invalid_amount');
    // The authenticated provider resource must match the pre-existing checkout ID, plan ID, environment and price in SQL.
    ok=await rpc('bv_mp_record_observation',{p_environment:job.environment,p_checkout:subscription.external_reference,p_provider_subscription:String(subscription.id),p_provider_plan:String(subscription.preapproval_plan_id),p_resource_kind:invoice?'invoice':'subscription',p_resource_id:String(invoiceId),p_provider_status:String(invoice?invoice.status:subscription.status),p_payment_status:invoice?.payment?.status??null,p_amount_cents:amount})===true;
    if(ok&&invoice){
     const paymentId=String(invoice.payment?.id??'');
     if(!/^\d{1,32}$/.test(paymentId)||(job.topic==='payment'&&paymentId!==job.resource_id))throw Error('payment_mismatch');
     const payment=await get('/v1/payments/'+paymentId);
     if(String(payment.id)!==paymentId||(job.environment==='production'?payment.live_mode!==true:typeof payment.live_mode!=='boolean')||
        !idOk(subscription.collector_id)||String(payment.collector_id)!==String(subscription.collector_id)||
        payment.currency_id!=='BRL'||cents(payment.transaction_amount)!==amount||
        !Number.isFinite(Date.parse(payment.date_last_updated)))throw Error('invalid_payment');
     const state=payment.status==='approved'&&Number(payment.transaction_amount_refunded)>0?'refunded':payment.status;
     if(state==='approved'&&(invoice.payment.status!=='approved'||invoice.status!=='processed'||!Number.isFinite(Date.parse(payment.date_approved))))throw Error('unsettled');
     if(['approved','refunded','charged_back','in_mediation'].includes(state)){
      ok=await rpc('bv_mp_apply_cycle_v3',{p_env:job.environment,p_checkout:subscription.external_reference,p_sub:String(subscription.id),p_plan:String(subscription.preapproval_plan_id),p_amount:amount,p_invoice:invoiceId,p_payment:paymentId,p_state:state,p_updated:payment.date_last_updated,p_approved:payment.date_approved??null})===true;
     }else if(!['rejected','cancelled'].includes(state))ok=false;
    }
   }catch{ok=false;}
   await rpc('bv_mp_finish_observation',{p_environment:job.environment,p_request_id:job.request_id,p_resource_id:job.resource_id,p_success:ok});
   if(ok)recorded++;else deferred++;
  }
  return out({recorded,deferred,mode:'verified_cycles_v3'});
 }catch{return out({error:'temporary_failure'},503);}
});