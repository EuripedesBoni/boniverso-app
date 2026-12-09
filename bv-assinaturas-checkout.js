import {createClient} from 'https://esm.sh/@supabase/supabase-js@2.57.2';
const cfg=window.BONIVERSO_CONFIG||{},db=createClient(cfg.supabaseUrl,cfg.supabasePublishableKey,{auth:{detectSessionInUrl:false}});
const $=id=>document.getElementById(id),names={basic:'ENEM 2027',plus:'Redação Geral',prime:'Premium Top'};
let seq=0;
async function selectPlan(plan){
 if(!Object.hasOwn(names,plan))return;
 const request=++seq;$('chosen').textContent=names[plan];$('checkout-status').textContent='Verificando disponibilidade…';$('pilot-link').hidden=true;$('verified-price').hidden=true;$('checkout').showModal();
 try{
  const {data,error}=await db.auth.getUser();
  if(request!==seq)return;
  if(error||!data.user){$('checkout-status').textContent='Faça login no BoniVerso para consultar a contratação. As vendas ainda não estão abertas.';return;}
  const {data:session}=await db.auth.getSession();
  if(!session.session)throw Error('session');
  const r=await fetch(cfg.supabaseUrl+'/functions/v1/boniverso-mp-checkout-preflight',{method:'POST',headers:{apikey:cfg.supabasePublishableKey,Authorization:'Bearer '+session.session.access_token,'Content-Type':'application/json'},body:JSON.stringify({plan}),cache:'no-store'});
  const p=await r.json();if(request!==seq)return;
  if(!r.ok||p.plan!==plan||p.currency!=='BRL'||p.interval!=='month'||!Number.isInteger(p.price_cents))throw Error('preflight');
  $('verified-price').textContent='Valor mensal confirmado pelo servidor: '+(p.price_cents/100).toLocaleString('pt-BR',{style:'currency',currency:'BRL'});$('verified-price').hidden=false;
  $('checkout-status').textContent='A contratação comercial ainda está bloqueada. Nenhum pagamento será solicitado.';
  const [role,account,restricted]=await Promise.all([db.rpc('current_staff_role'),db.rpc('bv_my_account_status_v1'),db.rpc('bv_my_course_only')]);
  if(request!==seq)return;
  if(!role.error&&role.data==='admin'&&!account.error&&account.data==='active'&&!restricted.error&&restricted.data===false){$('pilot-link').href='./checkout-piloto.html?plan='+encodeURIComponent(plan);$('pilot-link').hidden=false;}
 }catch{if(request===seq)$('checkout-status').textContent='Não foi possível consultar a assinatura. Nenhuma cobrança foi iniciada.';}
}
document.querySelectorAll('[data-plan]').forEach(b=>b.addEventListener('click',()=>selectPlan(b.dataset.plan)));
$('close').onclick=()=>$('checkout').close();$('checkout').addEventListener('close',()=>{seq++;});
db.auth.onAuthStateChange(e=>{if(e==='SIGNED_OUT'){seq++;$('pilot-link').hidden=true;$('verified-price').hidden=true;$('checkout-status').textContent='Sessão encerrada.';}});