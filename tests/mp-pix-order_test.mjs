import assert from 'node:assert/strict';
let handler,state,bind,record;
const id='12345678-1234-4234-9234-123456789012';
globalThis.Deno={serve:h=>handler=h,env:{get:k=>k==='BREVO_API_KEY'?undefined:k}};
globalThis.fetch=async(url,opts)=>{
 const key=url.split('/').pop();
 if(url.includes('mercadopago.com'))assert.ok(!opts.method||opts.method==='GET');
 if(key.startsWith('search?'))return Response.json({results:[{id:123,external_reference:id}]});
 if(key==='bv_fin_pix_bind')bind++;
 if(key==='bv_fin_record')record=JSON.parse(opts.body);
 const data={bv_external_cron_authorized:true,bv_mp_pending_observations:[],bv_fin_due:[{environment:'production',scheduled:true,topic:'pix_lookup',owner:id,resource_id:id,price:4990}],
 bv_fin_pix_bind:true,bv_fin_record:true,bv_fin_contract:{id,kind:'pix-v1',sub:'pix_123',price:4990,plan:'abc'},
 '123':{external_reference:id,collector_id:state==='wrong'?3918020464:2943659646,id:123,live_mode:true,payment_method_id:'pix',currency_id:'BRL',transaction_amount:49.90,transaction_amount_refunded:0,
 status:state==='waiting'?'pending':'approved',status_detail:state==='waiting'?'pending_waiting_transfer':'accredited',money_release_status:'released',
 date_approved:state==='waiting'?null:'2025-12-20T00:00:00Z',money_release_date:state==='ready'?'2025-12-20T00:00:00Z':null,date_last_updated:'2025-12-20T00:00:00Z'}};
 return Response.json(data[key]);
};
await import('../supabase/functions/boniverso-mp-reconcile-audit/index.ts');
for(state of ['waiting','held','wrong','ready']){
 bind=0;record=null;
 const response=await handler(new Request('https://example.org',{method:'POST',headers:{'x-bv-cron':'a'.repeat(64)}}));
 assert.equal(response.status,200);assert.equal(bind,state==='wrong'?0:1);
 assert.equal(record?.p_state,state==='wrong'?undefined:state==='ready'?'approved':'pending');
}
console.log('4 Pix checks passed');
