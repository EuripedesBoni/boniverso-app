import assert from 'node:assert/strict';
import {createHmac} from 'node:crypto';
let handler,queued=[],down=false;
const cfg={SUPABASE_URL:'https://example.invalid',SUPABASE_SERVICE_ROLE_KEY:'mock',MERCADO_PAGO_PROD_WEBHOOK_SECRET:'prod',MERCADO_PAGO_TEST_WEBHOOK_SECRET:'test'};
globalThis.Deno={serve:h=>handler=h,env:{get:k=>cfg[k]}};
globalThis.fetch=async(url,opts)=>{
 assert.equal(url,cfg.SUPABASE_URL+'/rest/v1/rpc/bv_mp_enqueue_webhook');
 if(down)return new Response(null,{status:503});
 queued.push(JSON.parse(opts.body).p_environment);
 return Response.json(true);
};
await import('../supabase/functions/boniverso-mp-webhook/index.ts');
const testSeller='3918020464',prod='2943659646';
async function check(env,secret,user,status,target,options={}){
 queued=[];
 const ts=String(Math.floor(Date.now()/1000)-(options.age??0));
 const mac=createHmac('sha256',secret).update('id:abc;request-id:req;ts:'+ts+';').digest('hex');
 const topic=options.topic??'subscription_preapproval';
 const req=new Request('https://example.invalid/?data.id=ABC&environment='+env+'&type='+topic,{
 method:'POST',headers:{'x-request-id':'req','x-signature':options.empty?'':'ts='+ts+',v1='+mac},
 body:JSON.stringify({type:topic,user_id:user,data:{id:options.id??'ABC'}})});
 const r=await handler(req);
 assert.equal(r.status,status);assert.deepEqual(queued,target?[target]:[]);
}
await check('production','prod',prod,200,'production');
await check('test','test',testSeller,200,'test');
for(const topic of ['payment','subscription_authorized_payment','subscription_preapproval'])
 await check('production','test',testSeller,200,'test',{topic});
await check('test','prod',prod,401);
await check('production','test',prod,401);
await check('production','prod',testSeller,401);
await check('production','unknown',testSeller,401);
await check('production','test',testSeller,401,null,{age:90000});
await check('production','test',testSeller,400,null,{id:'different'});
await check('production','prod',prod,401,null,{empty:true});
await check('production','test',undefined,401);
down=true;
await check('production','test',testSeller,503);
console.log('14 checks passed');
