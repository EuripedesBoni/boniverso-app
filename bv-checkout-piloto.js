import {createClient} from 'https://esm.sh/@supabase/supabase-js@2.57.2';
const $=x=>document.getElementById(x),cfg=window.BONIVERSO_CONFIG||{},db=createClient(cfg.supabaseUrl,cfg.supabasePublishableKey,{auth:{detectSessionInUrl:false}});
let form=null,selected=null,price=0,busy=false,attempted=false;
const msg=s=>{$('status').textContent=s;};
const requested=new URL(location.href).searchParams.get('plan');
if(['basic','plus','prime'].includes(requested))$('plan').value=requested;
const format=n=>(n/100).toLocaleString('pt-BR',{style:'currency',currency:'BRL'});
const prices=Object.freeze({basic:4990,plus:5990,prime:8990});
let generation=0,checkingAll=false,formReady=false;
function configIssue(plan,p){
 if(!p||p.environment!=='test'||!Object.hasOwn(prices,plan)||p.price_cents!==prices[plan])return 'Ambiente ou preço divergente. Confira o cadastro do plano.';
 if(p.public_key_configured!==true)return 'Confira a chave pública de teste.';
 if(p.test_seller_verified!==true)return 'Vendedor de teste não confirmado.';
 if(p.test_plan_verified!==true)return 'Plano não confirmado pelo Mercado Pago.';
 if(p.checkout_enabled!==true)return 'Checkout de teste desativado.';
 if(!/^(?:TEST|APP_USR)-[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(p.public_key||''))return 'Chave pública de teste não reconhecida.';
 return '';
}
function resetChecks(){
 generation++;checkingAll=false;closeForm();$('readiness').hidden=true;
 $('readinessList').replaceChildren();$('readinessStatus').textContent='';$('price').textContent='';
}
async function checkAll(){
 if(checkingAll||busy||attempted||$('readiness').hidden)return;
 const version=generation;
 $('submit').disabled=true;checkingAll=true;$('checkAll').disabled=true;$('check').disabled=true;$('plan').disabled=true;
 $('readinessStatus').textContent='Consultando o ambiente de teste…';$('readinessList').replaceChildren();
 try{
  const results=await Promise.all(Array.from($('plan').options,async option=>{
   const plan=option.value;
   let issue;
   try{issue=configIssue(plan,await call({action:'config',plan}));}
   catch(e){if(['admin_only','login_required','invalid_session'].includes(e.message))throw e;issue='Consulta indisponível. Verifique novamente.';}
   return {name:option.textContent,price:prices[plan],issue};
  }));
  if(version!==generation)return;
  for(const row of results){
   const item=document.createElement('li'),name=document.createElement('strong'),detail=document.createElement('span');
   name.textContent=row.name+' · '+format(row.price)+'/mês';
   detail.textContent=row.issue||'Configuração confirmada para teste';
   item.dataset.ok=String(!row.issue);item.append(name,detail);$('readinessList').append(item);
  }
  $('readinessStatus').textContent=results.filter(x=>!x.issue).length+' de 3 planos com configuração confirmada. A autorização de pagamento é uma etapa separada.';
 }catch{if(version===generation){resetChecks();msg('Verifique a sessão administrativa e consulte novamente.');}}
 finally{if(version===generation&&!attempted)$('submit').disabled=!formReady;checkingAll=false;$('checkAll').disabled=attempted;$('check').disabled=attempted||busy;$('plan').disabled=attempted||busy;}
}
$('checkAll').addEventListener('click',checkAll);
async function call(payload){
 const {data,error}=await db.auth.getSession();
 if(error||!data.session)throw Error('login_required');
 const r=await fetch(cfg.supabaseUrl+'/functions/v1/boniverso-mp-checkout-test',{method:'POST',headers:{apikey:cfg.supabasePublishableKey,Authorization:'Bearer '+data.session.access_token,'Content-Type':'application/json'},body:JSON.stringify(payload),cache:'no-store'});
 const b=await r.json().catch(()=>({}));if(!r.ok)throw Error(b.error||'service_unavailable');return b;
}
function closeForm(){formReady=false;if(form){try{form.unmount();}catch{}form=null;}$('payment').hidden=true;$('submit').disabled=true;$('consent').checked=false;selected=null;}
function loadSDK(){if(window.MercadoPago)return Promise.resolve();return new Promise((resolve,reject)=>{const s=document.createElement('script');s.src='https://sdk.mercadopago.com/js/v2';s.onload=resolve;s.onerror=reject;document.head.append(s);});}
async function check(){
 if(busy||attempted||checkingAll)return;const version=++generation;busy=true;$('checkAll').disabled=true;$('check').disabled=true;$('plan').disabled=true;closeForm();$('price').textContent='';msg('Consultando o servidor…');
 try{
  const {data,error}=await db.auth.getUser();if(error||!data.user)throw Error('login_required');
  const plan=$('plan').value,p=await call({action:'config',plan});
  if(version!==generation)return;
  if(p.environment!=='test'||p.price_cents!==prices[plan])throw Error('invalid_config');
  $('readiness').hidden=false;
  $('price').textContent=format(p.price_cents)+' por mês · simulação';
  const issue=configIssue(plan,p);if(issue){msg(issue);return;}
  selected=plan;price=p.price_cents;await loadSDK();if(version!==generation)return;$('email').value='';$('payment').hidden=false;
  const mp=new window.MercadoPago(p.public_key,{locale:'pt-BR'});
  form=mp.cardForm({amount:(price/100).toFixed(2),iframe:true,form:{id:'card-form',cardNumber:{id:'card-number'},expirationDate:{id:'expiry'},securityCode:{id:'cvv'},cardholderName:{id:'holder'},issuer:{id:'issuer'},installments:{id:'installments'},identificationType:{id:'doc-type'},identificationNumber:{id:'doc-number'},cardholderEmail:{id:'email'}},callbacks:{onFormMounted:error=>{if(version!==generation)return;if(error){msg('Não foi possível montar os campos de teste.');$('submit').disabled=true;return;}formReady=true;msg('Formulário de teste disponível.');$('submit').disabled=checkingAll;},onSubmit:async e=>{
   e.preventDefault();if(version!==generation||checkingAll||busy||attempted||!$('consent').checked||!selected||$('plan').value!==selected)return;
   const buyer=$('email').value.trim().toLowerCase();if(!/^test_[a-z0-9_]+@testuser\.com$/.test(buyer)){msg('Informe o e-mail da conta compradora de teste do Mercado Pago.');return;}
   const token=form.getCardFormData()?.token;if(!token){msg('Token de teste indisponível.');return;}
   attempted=true;busy=true;$('checkAll').disabled=true;$('submit').disabled=true;$('check').disabled=true;$('plan').disabled=true;msg('Enviando assinatura de teste…');
   try{const r=await call({plan:selected,price_cents:price,consent:true,consent_version:'monthly-v1',card_token_id:token,test_buyer_email:buyer});msg(r.status==='authorized'?'Autorização de teste registrada. Nenhum acesso foi liberado.':'Resultado inconclusivo. Solicite conferência administrativa.');}
   catch{msg('Resultado não confirmado. Não repita a operação antes da conferência administrativa.');}
   finally{busy=false;closeForm();}
  }}});
 }catch(e){if(version!==generation)return;resetChecks();msg(e.message==='login_required'?'Entre no BoniVerso para continuar.':e.message==='admin_only'?'Laboratório restrito a administradores.':'Não foi possível validar o ambiente de teste.');}
 finally{busy=false;if(!attempted){$('checkAll').disabled=false;$('check').disabled=false;$('plan').disabled=false;}}
}
$('card-form').addEventListener('submit',e=>e.preventDefault());
$('check').addEventListener('click',check);$('plan').addEventListener('change',check);
db.auth.onAuthStateChange(e=>{if(e==='SIGNED_OUT'){resetChecks();msg('Sessão encerrada.');}});
check();