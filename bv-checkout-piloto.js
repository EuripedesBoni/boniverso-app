import {createClient} from 'https://esm.sh/@supabase/supabase-js@2.57.2';
const $=x=>document.getElementById(x),cfg=window.BONIVERSO_CONFIG||{},db=createClient(cfg.supabaseUrl,cfg.supabasePublishableKey,{auth:{detectSessionInUrl:false}});
let form=null,selected=null,price=0,busy=false,attempted=false;
const msg=s=>{$('status').textContent=s;};
const requested=new URL(location.href).searchParams.get('plan');
if(['basic','plus','prime'].includes(requested))$('plan').value=requested;
const format=n=>(n/100).toLocaleString('pt-BR',{style:'currency',currency:'BRL'});
async function call(payload){
 const {data,error}=await db.auth.getSession();
 if(error||!data.session)throw Error('login_required');
 const r=await fetch(cfg.supabaseUrl+'/functions/v1/boniverso-mp-checkout-test',{method:'POST',headers:{apikey:cfg.supabasePublishableKey,Authorization:'Bearer '+data.session.access_token,'Content-Type':'application/json'},body:JSON.stringify(payload),cache:'no-store'});
 const b=await r.json().catch(()=>({}));if(!r.ok)throw Error(b.error||'service_unavailable');return b;
}
function closeForm(){if(form){try{form.unmount();}catch{}form=null;}$('payment').hidden=true;$('submit').disabled=true;$('consent').checked=false;selected=null;}
function loadSDK(){if(window.MercadoPago)return Promise.resolve();return new Promise((resolve,reject)=>{const s=document.createElement('script');s.src='https://sdk.mercadopago.com/js/v2';s.onload=resolve;s.onerror=reject;document.head.append(s);});}
async function check(){
 if(busy||attempted)return;busy=true;$('check').disabled=true;$('plan').disabled=true;closeForm();$('price').textContent='';msg('Consultando o servidor…');
 try{
  const {data,error}=await db.auth.getUser();if(error||!data.user)throw Error('login_required');
  const plan=$('plan').value,p=await call({action:'config',plan});
  if(p.environment!=='test'||!Number.isInteger(p.price_cents))throw Error('invalid_config');
  $('price').textContent=format(p.price_cents)+' por mês · simulação';
  if(!p.public_key_configured){msg(p.public_key_state==='invalid_format'?'Public Key encontrada, mas o formato não foi reconhecido. Confira a credencial de teste.':'Chave pública de teste ainda não localizada. Nenhum dado de cartão será solicitado.');return;}
  if(p.test_seller_verified!==true){msg('Public Key reconhecida, mas a conta vendedora de teste ainda não foi validada.');return;}
  if(p.test_plan_verified!==true){msg('O plano ainda não foi confirmado na conta vendedora de teste. Nenhuma cobrança será iniciada.');return;}
  if(!p.checkout_enabled){msg('Public Key reconhecida e vendedor de teste validado. Checkout piloto ainda bloqueado para segurança.');return;}
  if(!/^(?:TEST|APP_USR)-[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(p.public_key||''))throw Error('invalid_config');
  selected=plan;price=p.price_cents;await loadSDK();$('email').value='';$('payment').hidden=false;
  const mp=new window.MercadoPago(p.public_key,{locale:'pt-BR'});
  form=mp.cardForm({amount:(price/100).toFixed(2),iframe:true,form:{id:'card-form',cardNumber:{id:'card-number'},expirationDate:{id:'expiry'},securityCode:{id:'cvv'},cardholderName:{id:'holder'},issuer:{id:'issuer'},installments:{id:'installments'},identificationType:{id:'doc-type'},identificationNumber:{id:'doc-number'},cardholderEmail:{id:'email'}},callbacks:{onFormMounted:error=>{if(error){msg('Não foi possível montar os campos de teste.');$('submit').disabled=true;return;}msg('Formulário de teste disponível.');$('submit').disabled=false;},onSubmit:async e=>{
   e.preventDefault();if(busy||attempted||!$('consent').checked||!selected||$('plan').value!==selected)return;
   const buyer=$('email').value.trim().toLowerCase();if(!/^test_[a-z0-9_]+@testuser\.com$/.test(buyer)){msg('Informe o e-mail da conta compradora de teste do Mercado Pago.');return;}
   const token=form.getCardFormData()?.token;if(!token){msg('Token de teste indisponível.');return;}
   attempted=true;busy=true;$('submit').disabled=true;$('check').disabled=true;$('plan').disabled=true;msg('Enviando assinatura de teste…');
   try{const r=await call({plan:selected,price_cents:price,consent:true,consent_version:'monthly-v1',card_token_id:token,test_buyer_email:buyer});msg(r.status==='authorized'?'Autorização de teste registrada. Nenhum acesso foi liberado.':'Resultado inconclusivo. Solicite conferência administrativa.');}
   catch{msg('Resultado não confirmado. Não repita a operação antes da conferência administrativa.');}
   finally{busy=false;closeForm();}
  }}});
 }catch(e){closeForm();msg(e.message==='login_required'?'Entre no BoniVerso para continuar.':e.message==='admin_only'?'Laboratório restrito a administradores.':'Não foi possível validar o ambiente de teste.');}
 finally{busy=false;if(!attempted){$('check').disabled=false;$('plan').disabled=false;}}
}
$('card-form').addEventListener('submit',e=>e.preventDefault());
$('check').addEventListener('click',check);$('plan').addEventListener('change',check);
db.auth.onAuthStateChange(e=>{if(e==='SIGNED_OUT'){closeForm();msg('Sessão encerrada.');}});
check();