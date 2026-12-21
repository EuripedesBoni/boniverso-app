import assert from 'node:assert/strict';
let captures=0,handler,code=401,unlocked=0,owns=true,changed=0;
globalThis.Deno={serve:fn=>handler=fn,env:{get:k=>k==='MERCADO_PAGO_PROD_PUBLIC_KEY'?'APP_USR-'+id:k==='BV_MP_ANNUAL_ENABLED'||k==='BV_MP_SALES_ENABLED'?'true':k==='SUPABASE_URL'?'https://mock.invalid':k}};
const id='12345678-1234-4234-9234-123456789012';
globalThis.fetch=async(url,opts)=>{
 const key=url.split('/').pop();
 if(key.startsWith('search?'))return Response.json({results:code===202?[]:[{id:987,external_reference:id}]});
 if(key==='capture'){captures++;return Response.json({id:'order123',status:'processed'})}
 if(key==='bv_fin_annual_bind')return Response.json(true);
 if(key==='987'&&code>=801)return Response.json({id:987,external_reference:id,live_mode:true,collector_id:2943659646,payment_type_id:'credit_card',payment_method_id:'visa',currency_id:'BRL',status:'authorized',transaction_amount:568.8,installments:code===803?11:12,transaction_details:{total_paid_amount:code===802?579:568.8,installment_amount:47.4}});
 if(key==='987')return Response.json({id:987,external_reference:id,collector_id:code===203?3918020464:2943659646,live_mode:true,payment_method_id:'pix',currency_id:'BRL',transaction_amount:code===204?50:code===208?538.92:49.9,status:code===207?'approved':'pending',status_detail:'pending_waiting_transfer',date_of_expiration:code===206?null:new Date(Date.now()+(code===205?-60000:60000)).toISOString()});
 if(key==='bv_fin_pix_bind'){assert.ok([201,205,206,207,208].includes(code));return Response.json(true)}
 if(key==='orders'){
  const o=JSON.parse(opts.body);
  if(code>=801){assert.equal(o.total_amount,'568.80');assert.equal(o.capture_mode,'manual');assert.equal(o.transactions.payments[0].payment_method.installments,12);return Response.json({...o,id:'order123',status_detail:'waiting_capture'})}
  assert.equal(o.total_amount,code===208?'538.92':'49.90');assert.equal(o.transactions.payments[0].payment_method.id,'pix');
  assert.equal(o.external_reference,id);
  if(code>=201&&code<=208){o.transactions.payments[0].payment_method.qr_code='fixture';return Response.json({...o,id:'order'})}
  assert.equal(opts.headers['X-Idempotency-Key'],id);
  if(code===0)throw Error('timeout');
  return Response.json(code===422?{error:'review',id:123}:{error:'declined'},{status:code});
 }
 if(key==='bv_fin_declined')unlocked++;
 if(key==='sub'&&opts.method==='PUT'){changed++;assert.equal(JSON.parse(opts.body).card_token_id,'card-token-test-1234')}
 const map={user:{id,email:'buyer@example.org',email_confirmed_at:'today'},bv_my_account_status_v1:'active',bv_my_course_only:false,bv_mp_service_plan_lookup:[{checkout_enabled:true,price_cents:4990,provider_plan_id:'abc'}],me:{id:2943659646,country_id:'BR'},bv_legal_reserve_v1:{id,student:id},bv_fin_declined:true,bv_fin_contract:owns?{id,plan:'abc',price:4990,kind:'monthly-v1',sub:'sub',state:'paid'}:null,sub:{id:'sub',external_reference:id,collector_id:2943659646,preapproval_plan_id:'abc',status:'authorized'}};
 return Response.json(url.includes('subscriptions?')?[]:map[key]);
};
await import('../supabase/functions/boniverso-mp-finance/index.ts');
const issue=(extra={})=>handler(new Request('https://mock.invalid',{method:'POST',headers:{Authorization:'Bearer mock'},body:JSON.stringify({plan:'basic',price_cents:4990,consent:true,consent_version:'pix-v1',action:'pix',signature:{plan:'basic',accept:true,notice:true,price:4990,method:'pix-v1',hash:'fixture',version:'fixture',name:'Test Signer',link:id},...extra})}));
assert.equal((await issue({signature:null})).status,409);
assert.equal((await issue({signature:{accept:true}})).status,409);
for(code of [401,403,400,409,422,500,0]){
 unlocked=0;
 const r=await issue();
 const noPayment=[400,401,403].includes(code);
 assert.equal(unlocked,Number(noPayment));
 assert.equal((await r.json()).status==='declined',noPayment);
}
code=201;assert.equal((await (await issue()).json()).code,'fixture');
code=202;assert.equal((await (await issue()).json()).status,'indexing');
for(code of [203,204])assert.equal((await issue()).status,503);
for(code of [205,206,207]){
 const r=await (await issue()).json();
 assert.equal(r.code,null);assert.equal(r.qr,null);
 if(code===205)assert.equal(r.status,'expired_waiting_confirmation');
}
const card={id,action:'card',card_token_id:'card-token-test-1234'};
owns=false;assert.equal((await issue(card)).status,409);
owns=true;assert.equal((await issue({...card,consent:false})).status,400);
assert.equal(changed,0);
assert.equal((await (await issue(card)).json()).status,'updated');
assert.equal(changed,1);
console.log('Checkout refusal and card update checks passed');

const annual={price_cents:56880,consent_version:'annual12-v1',action:'annual',installments:12,card_token_id:'card-token-test-1234',payment_method_id:'visa',signature:{plan:'basic',accept:true,notice:true,price:56880,method:'annual12-v1',hash:'fixture',version:'fixture',name:'Test Signer',link:id,unit:4740,interestFree:true,installments:12}};
code=801;
assert.equal((await issue({...annual,installments:10})).status,400);
assert.equal((await issue({...annual,price_cents:4740})).status,400);
assert.equal((await (await issue(annual)).json()).status,'processing');
for(code of [802,803])assert.equal((await (await issue(annual)).json()).status,'review');
assert.equal(captures,1);
console.log('annual checks passed');
code=208;
const year={action:'yearPix',price_cents:53892,consent_version:'pix-year-v1',signature:{...annual.signature,price:53892,method:'pix-year-v1',unit:53892,installments:1,fidelity12:true,feePercent:10}};
assert.equal((await (await issue({action:'yearPixConfig'})).json()).price_cents,53892);
assert.equal((await issue({...year,price_cents:4990})).status,400);
assert.equal((await issue({...year,signature:{...year.signature,fidelity12:false}})).status,400);
assert.equal((await (await issue(year)).json()).code,'fixture');
console.log('year Pix checks passed');