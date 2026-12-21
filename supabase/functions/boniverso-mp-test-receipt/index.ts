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
  const {subscription,checkout,record}=await req.json();
  if(!idOk(subscription)||!uuid(checkout))return out({error:'invalid_request'},400);
  const token=Deno.env.get('MERCADO_PAGO_TEST_ACCESS_TOKEN');
  if(!token||token===Deno.env.get('MERCADO_PAGO_PROD_ACCESS_TOKEN'))return out({error:'invalid_environment'},403);
  const get=async(path:string)=>{
   const r=await fetch('https://api.mercadopago.com'+path,{headers:{Authorization:'Bearer '+token},signal:AbortSignal.timeout(10000)});
   if(!r.ok)throw Error('unavailable');return r.json();
  };
  const sub=await get('/preapproval/'+encodeURIComponent(subscription));
  if(sub.id!==subscription||sub.external_reference!==checkout||String(sub.collector_id)!=='3918020464'||sub.auto_recurring?.currency_id!=='BRL'||sub.auto_recurring.frequency!==1||sub.auto_recurring.frequency_type!=='months')return out({error:'mismatch'},409);
  const amount=cents(sub.auto_recurring.transaction_amount);
  const rows=await get('/authorized_payments/search?preapproval_id='+encodeURIComponent(subscription)+'&limit=10');
  if(!Array.isArray(rows.results))return out({error:'unexpected_response'},502);
  const invoices=[];
  for(const row of rows.results.slice(0,10)){
   if(!idOk(row.id))continue;
   const invoice=await get('/authorized_payments/'+encodeURIComponent(row.id));
   if(invoice.preapproval_id!==subscription||String(invoice.id)!==String(row.id)||invoice.currency_id!=='BRL'||cents(invoice.transaction_amount)!==amount)return out({error:'invoice_mismatch'},409);
   const paymentId=String(invoice.payment?.id??'');
   let payment=null;
   if(/^\d{1,32}$/.test(paymentId)){
    payment=await get('/v1/payments/'+paymentId);
    if(String(payment.id)!==paymentId||String(payment.collector_id)!==String(sub.collector_id)||payment.currency_id!=='BRL'||cents(payment.transaction_amount)!==amount)return out({error:'payment_mismatch'},409);
   }
   let saved=false;
   if(record===true&&invoice.status==='processed'&&invoice.payment?.status==='approved'&&payment?.status==='approved'&&
      typeof payment.live_mode==='boolean'&&Number(payment.transaction_amount_refunded)===0&&Number.isFinite(Date.parse(payment.date_approved))&&Number.isFinite(Date.parse(payment.date_last_updated))){
     const match=await rpc('bv_mp_record_observation',{p_environment:'test',p_checkout:checkout,p_provider_subscription:subscription,p_provider_plan:sub.preapproval_plan_id,p_resource_kind:'invoice',p_resource_id:String(invoice.id),p_provider_status:invoice.status,p_payment_status:payment.status,p_amount_cents:amount});
     if(match===true)saved=await rpc('bv_mp_apply_cycle_v3',{p_env:'test',p_checkout:checkout,p_sub:subscription,p_plan:sub.preapproval_plan_id,p_amount:amount,p_invoice:String(invoice.id),p_payment:paymentId,p_state:'approved',p_updated:payment.date_last_updated,p_approved:payment.date_approved})===true;
   }
   invoices.push({saved,invoice:invoice.status,reported:invoice.payment?.status,confirmed:payment?.status,live:payment?.live_mode,approved:payment?.date_approved,detail:payment?.status_detail,release_status:payment?.money_release_status??null,release_date:payment?.money_release_date??null,release_schema:typeof payment?.money_release_status,refunded:payment?.transaction_amount_refunded});
  }
  return out({environment:'test',state:sub.status,amount,has_card:!!sub.card_id,next:sub.next_payment_date,invoices});
 }catch{return out({error:'unavailable'},502)}
});