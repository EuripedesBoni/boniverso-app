import assert from 'node:assert/strict';
let handler,scenario='ok',calls=[],finish;
globalThis.Deno={serve:fn=>handler=fn,env:{get:k=>k}};
const id='12345678-1234-4234-9234-123456789012';
globalThis.fetch=async(url,opts)=>{
 const key=url.split('/').pop(),payload=opts.body&&JSON.parse(opts.body);
 const answer={bv_fin_due:[],bv_essay_email_verified_sender:null,
 bv_external_cron_authorized:true,
 bv_mp_pending_observations:[{environment:scenario==='wrongEnv'?'production':'test',topic:scenario==='onlySub'?'subscription_preapproval':scenario==='refund'?'payment':'subscription_authorized_payment',request_id:'abc',resource_id:scenario==='onlySub'?'sub':scenario==='refund'?'333':'222'}],
 bv_mp_invoice_for_payment_v3:'222',
 '222':{id:222,preapproval_id:'sub',payment:{id:333,status:'approved'},currency_id:'BRL',transaction_amount:49.90,status:'processed'},
 sub:{id:'sub',collector_id:3918020464,external_reference:id,preapproval_plan_id:'abc',auto_recurring:{currency_id:'BRL',frequency:1,frequency_type:'months',transaction_amount:49.90},status:'authorized'},
 '333':{id:333,collector_id:scenario==='seller'?778:3918020464,live_mode:scenario!=='sandboxFalse',status:scenario==='refund'?'refunded':'approved',transaction_amount:scenario==='amount'?59.90:49.90,currency_id:'BRL',date_last_updated:'2026-12-20T11:00:00Z',date_approved:'2026-12-19T11:00:00Z'},
 bv_mp_record_observation:scenario!=='unknown',bv_mp_apply_cycle_v3:true,bv_mp_finish_observation:true};
 if(key==='bv_mp_apply_cycle_v3')calls.push(payload);
 if(key==='bv_mp_finish_observation')finish=payload.p_success;
 if(url.includes('mercadopago.com'))assert.ok(!opts.method||opts.method==='GET');
 return Response.json(answer[key]);
};
await import('../supabase/functions/boniverso-mp-reconcile-audit/index.ts');
for(scenario of ['ok','sandboxFalse','seller','wrongEnv','amount','unknown','onlySub','refund']){
 calls=[];finish=null;
 const res=await handler(new Request('https://example.org',{method:'POST',headers:{'x-bv-cron':'a'.repeat(64)}}));
 assert.equal(res.status,200);
 assert.equal(calls.length,['ok','sandboxFalse','refund'].includes(scenario)?1:0,scenario);
 assert.equal(finish,['ok','sandboxFalse','onlySub','refund'].includes(scenario),scenario);
 if(calls.length)assert.equal(calls[0].p_state,scenario==='refund'?'refunded':'approved');
}
assert.equal((await handler(new Request('https://example.org',{method:'POST'}))).status,403);
console.log('9 checks passed');