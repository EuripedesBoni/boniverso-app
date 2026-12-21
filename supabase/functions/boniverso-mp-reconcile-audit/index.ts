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
  const due=await rpc('bv_fin_due');
  if(Array.isArray(due))jobs.push(...due);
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
    const settle=async(payment:any,checkout:string,sub:string,plan:string,invoice:string,amount:number)=>{
     const refunded=Number(payment.transaction_amount_refunded);
     if(!Number.isFinite(refunded)||refunded<0)return false;
     const approved=Date.parse(payment.date_approved);
     const release=Date.parse(payment.money_release_date);
     const ready=payment.money_release_status==='released'&&payment.status_detail==='accredited'&&Number.isFinite(approved)&&Number.isFinite(release)&&release<=Date.now();
     const state=payment.status==='approved'?(refunded>0?'refunded':ready?'approved':'pending'):['refunded','charged_back','cancelled','rejected','in_mediation'].includes(payment.status)?payment.status:'pending';
     return await rpc('bv_fin_record',{p_checkout:checkout,p_sub:sub,p_plan:plan,p_amount:amount,p_invoice:invoice,p_payment:String(payment.id),p_state:state,p_updated:payment.date_last_updated,p_approved:payment.date_approved??null,p_release:state==='approved'?new Date(Math.max(approved,release)).toISOString():null})===true;
    };
    if(job.scheduled===true&&job.environment==='production'&&job.topic==='pix_lookup'){
      if(!uuid(job.resource_id)||!uuid(job.owner)||!Number.isInteger(job.price))throw Error('lookup');
      const found=await findPix(get,job.resource_id,job.price,'2943659646');
      if(!found||found.live_mode!==true)throw Error('not_indexed');
      if(await rpc('bv_fin_pix_bind',{p_id:job.resource_id,p_user:job.owner,p_payment:String(found.id)})!==true)throw Error('bind');
      job.topic='payment';
      job.resource_id=String(found.id);
    }
    if(job.scheduled===true&&job.environment==='production'&&job.topic==='annual_lookup'){
     if(!uuid(job.resource_id)||!uuid(job.owner)||!Number.isInteger(job.price))throw Error('lookup');
     const found=await annualPayment(get,job.resource_id);
     if(!found||!annualMatches(found,job.resource_id,job.price))throw Error('review');
     if(await rpc('bv_fin_annual_bind',{p_id:job.resource_id,p_user:job.owner,p_payment:String(found.id)})!==true)throw Error('bind');
     job.topic='payment';job.resource_id=String(found.id);
    }
    let handled=false;
    if(job.environment==='production'&&job.topic==='payment'){
     const pix=await get('/v1/payments/'+encodeURIComponent(job.resource_id));
     if(pix.payment_type_id==='credit_card'&&uuid(pix.external_reference)){
      const i=await rpc('bv_fin_contract',{p_id:pix.external_reference,p_user:null});
      if(i?.kind==='annual12-v1'){
       if(String(pix.id)!==job.resource_id||i.sub!=='annual_'+job.resource_id||!Number.isFinite(Date.parse(pix.date_last_updated))||
          !annualMatches(pix,i.id,i.price))throw Error('annual_contract');
       ok=await settle(pix,i.id,i.sub,i.plan,i.sub,i.price);handled=true;
      }
     }
     if(pix.payment_method_id==='pix'){
      if(!uuid(pix.external_reference)||String(pix.id)!==job.resource_id||pix.live_mode!==true||String(pix.collector_id)!=='2943659646'||pix.currency_id!=='BRL'||!Number.isFinite(Date.parse(pix.date_last_updated)))throw Error('pix');
      const i=await rpc('bv_fin_contract',{p_id:pix.external_reference,p_user:null});
      if(!i||!['pix-v1','pix-year-v1'].includes(i.kind)||i.sub!=='pix_'+job.resource_id||i.price!==cents(pix.transaction_amount))throw Error('pix_contract');
      ok=await settle(pix,i.id,i.sub,i.plan,i.sub,i.price);
      handled=true;
     }
    }
    if(!handled){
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
    if(ok&&job.environment==='production'&&subscription.status==='cancelled'){
     await rpc('bv_fin_cancel',{p_id:subscription.external_reference,p_sub:String(subscription.id)});
    }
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
     if(job.environment==='production'){
      ok=await settle(payment,subscription.external_reference,String(subscription.id),subscription.preapproval_plan_id,invoiceId,amount);
     }else if(['approved','refunded','charged_back','in_mediation'].includes(state)){
      ok=await rpc('bv_mp_apply_cycle_v3',{p_env:job.environment,p_checkout:subscription.external_reference,p_sub:String(subscription.id),p_plan:String(subscription.preapproval_plan_id),p_amount:amount,p_invoice:invoiceId,p_payment:paymentId,p_state:state,p_updated:payment.date_last_updated,p_approved:payment.date_approved??null})===true;
     }else if(!['rejected','cancelled'].includes(state))ok=false;
    }
    }
   }catch{ok=false;}
   if(!job.scheduled)await rpc('bv_mp_finish_observation',{p_environment:job.environment,p_request_id:job.request_id,p_resource_id:job.resource_id,p_success:ok});
   if(ok)recorded++;else deferred++;
  }
  const brevo=Deno.env.get('BREVO_API_KEY')?.trim();
  if(brevo){
   const sender=await rpc('bv_essay_email_verified_sender',{p_domain:'boniverso.com.br'});
   if(sender?.verified_at&&sender.email?.toLowerCase().endsWith('@boniverso.com.br')){
    const fmt=(dt:string)=>new Date(dt).toLocaleString('pt-BR',{timeZone:'America/Sao_Paulo'});
    for(const row of await rpc('bv_fin_receipts')){
     try{
      const value=(row.price/100).toLocaleString('pt-BR',{style:'currency',currency:'BRL'});
      const textContent=['BoniVerso • Recibo de pagamento','Pagamento confirmado para '+row.plan+'.','Valor recebido de '+value+' por '+(['pix-v1','pix-year-v1'].includes(row.method)?'Pix':'cartão')+'.','Pagamento em '+fmt(row.paid)+'. Acesso válido até '+fmt(row.until)+' (horário de Brasília).','Recibo '+row.receipt,row.method==='pix-year-v1'?'Pix anual à vista • 12 meses de acesso, sem renovação automática.':row.method==='annual12-v1'?'Crédito anual em 12 × '+(row.price/1200).toLocaleString('pt-BR',{style:'currency',currency:'BRL'})+' sem juros. Sem renovação automática.':row.method==='pix-v1'?'Para renovar, faça um novo Pix no vencimento.':'Gerencie sua renovação automática no Financeiro.','https://app.boniverso.com.br/financeiro.html'].join('\n\n');
      const sent=await fetch('https://api.brevo.com/v3/smtp/email',{method:'POST',headers:{'api-key':brevo,'Content-Type':'application/json'},body:JSON.stringify({sender:{name:'BoniVerso',email:sender.email},to:[{email:row.email}],subject:'BoniVerso | Pagamento confirmado e recibo',textContent,headers:{idempotencyKey:row.receipt}}),signal:AbortSignal.timeout(10000)});
      if(sent.ok)await rpc('bv_fin_delivered',{p_receipt:row.receipt});
     }catch{/* Retry from the private queue. */}
    }
   }
  }
  return out({recorded,deferred,mode:'verified_cycles_v3'});
 }catch{return out({error:'temporary_failure'},503);}
});