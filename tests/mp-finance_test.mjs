import assert from 'node:assert/strict';
let handler,code=401,unlocked=0,owns=true,changed=0;
globalThis.Deno={serve:fn=>handler=fn,env:{get:k=>k==='BV_MP_SALES_ENABLED'?'true':k==='SUPABASE_URL'?'https://mock.invalid':k}};
const id='12345678-1234-4234-9234-123456789012';
globalThis.fetch=async(url,opts)=>{
 const key=url.split('/').pop();
 if(key==='payments'){
  assert.equal(opts.headers['X-Idempotency-Key'],id);
  if(code===0)throw Error('timeout');
  return Response.json(code===422?{error:'review',id:123}:{error:'declined'},{status:code});
 }
 if(key==='bv_fin_declined')unlocked++;
 if(key==='sub'&&opts.method==='PUT'){changed++;assert.equal(JSON.parse(opts.body).card_token_id,'card-token-test-1234')}
 const map={user:{id,email:'buyer@example.org',email_confirmed_at:'today'},bv_my_account_status_v1:'active',bv_my_course_only:false,bv_mp_service_plan_lookup:[{checkout_enabled:true,price_cents:4990,provider_plan_id:'abc'}],me:{id:2943659646,country_id:'BR'},bv_mp_reserve_checkout_v2:id,bv_fin_declined:true,bv_fin_contract:owns?{id,plan:'abc',price:4990,kind:'monthly-v1',sub:'sub',state:'paid'}:null,sub:{id:'sub',external_reference:id,collector_id:2943659646,preapproval_plan_id:'abc',status:'authorized'}};
 return Response.json(url.includes('subscriptions?')?[]:map[key]);
};
await import('../supabase/functions/boniverso-mp-finance/index.ts');
const issue=(extra={})=>handler(new Request('https://mock.invalid',{method:'POST',headers:{Authorization:'Bearer mock'},body:JSON.stringify({plan:'basic',price_cents:4990,consent:true,consent_version:'pix-v1',action:'pix',...extra})}));
for(code of [401,403,400,409,422,500,0]){
 unlocked=0;
 const r=await issue();
 const noPayment=[400,401,403].includes(code);
 assert.equal(unlocked,Number(noPayment));
 assert.equal((await r.json()).status==='declined',noPayment);
}
const card={id,action:'card',card_token_id:'card-token-test-1234'};
owns=false;assert.equal((await issue(card)).status,409);
owns=true;assert.equal((await issue({...card,consent:false})).status,400);
assert.equal(changed,0);
assert.equal((await (await issue(card)).json()).status,'updated');
assert.equal(changed,1);
console.log('Checkout refusal and card update checks passed');
