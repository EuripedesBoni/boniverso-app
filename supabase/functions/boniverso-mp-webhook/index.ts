const envs = new Set(['test','production']);
const topics = new Set(['subscription_preapproval','subscription_authorized_payment','payment','subscription_preapproval_plan']);
const out = (body:unknown,status=200)=>Response.json(body,{status,headers:{'Cache-Control':'no-store'}});
Deno.serve(async(req)=>{
 if(req.method!=='POST')return out({error:'method'},405);
 try {
  const url=new URL(req.url), env=url.searchParams.get('environment')||'production';
  if(!envs.has(env))return out({error:'environment'},400);
  const resource=url.searchParams.get('data.id')?.toLowerCase()||'';
  const requestId=req.headers.get('x-request-id')||'';
  const signature=req.headers.get('x-signature')||'';
  if(!/^[a-z0-9_-]{1,128}$/.test(resource)||! /^[a-zA-Z0-9_.:-]{1,200}$/.test(requestId)||signature.length>512)return out({error:'signature_required'},401);
  const parts=signature.split(',').map(x=>x.trim().split('='));
  const ts=parts.filter(x=>x[0]==='ts'), v1=parts.filter(x=>x[0]==='v1');
  if(ts.length!==1||v1.length!==1||ts[0].length!==2||v1[0].length!==2||! /^\d{10,13}$/.test(ts[0][1])||! /^[a-fA-F0-9]{64}$/.test(v1[0][1]))return out({error:'invalid_signature'},401);
  const t=ts[0][1], epoch=t.length===10?Number(t)*1000:Number(t);
  if(!Number.isFinite(epoch)||epoch>Date.now()+300000||epoch<Date.now()-86400000)return out({error:'stale_signature'},401);
  const secret=Deno.env.get(env==='production'?'MERCADO_PAGO_PROD_WEBHOOK_SECRET':'MERCADO_PAGO_TEST_WEBHOOK_SECRET');
  const host=Deno.env.get('SUPABASE_URL'), key=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if(!secret||!host||!key)return out({error:'not_configured'},503);
  const enc=new TextEncoder();
  const cryptoKey=await crypto.subtle.importKey('raw',enc.encode(secret),{name:'HMAC',hash:'SHA-256'},false,['verify']);
  const bytes=Uint8Array.from(v1[0][1].match(/../g)!,x=>parseInt(x,16));
  const verified=await crypto.subtle.verify('HMAC',cryptoKey,bytes,enc.encode('id:'+resource+';request-id:'+requestId+';ts:'+t+';'));
  if(!verified)return out({error:'invalid_signature'},401);
  const body=await req.json().catch(()=>null);
  if(!body||String(body.data?.id??'').toLowerCase()!==resource)return out({error:'resource_mismatch'},400);
  const topic=body.type;
  if(typeof topic!=='string'||!topics.has(topic))return out({error:'unsupported_topic'},400);
  const queryTopic=url.searchParams.get('type');
  if(queryTopic!==null&&queryTopic!==topic){
   // The official test simulator can send conflicting subscription topics.
   // Acknowledge only this exact signed test scenario; never enqueue it for reconciliation.
   if(env==='test'&&queryTopic==='subscription_authorized_payment'&&topic==='subscription_preapproval'){
    console.info('mp_webhook_test_topic_mismatch_acknowledged');
    return out({received:true,simulation:true,queued:false});
   }
   return out({error:'topic_mismatch'},400);
  }
  const res=await fetch(host+'/rest/v1/rpc/bv_mp_enqueue_webhook',{method:'POST',headers:{apikey:key,Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify({p_environment:env,p_request_id:requestId,p_resource_id:resource,p_topic:topic,p_signature_ts:t})});
  if(!res.ok)return out({error:'queue_unavailable'},503);
  // Acceptance is not payment confirmation. Reconciliation must retrieve the authoritative provider resource.
  return out({received:true});
 } catch {return out({error:'temporary_failure'},503);}
});