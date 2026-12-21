import {createClient} from 'https://esm.sh/@supabase/supabase-js@2.57.2';
const cfg=window.BONIVERSO_CONFIG,db=createClient(cfg.supabaseUrl,cfg.supabasePublishableKey,{auth:{detectSessionInUrl:false}});
const $=id=>document.getElementById(id), names={basic:'ENEM 2027',plus:'Redação Geral',prime:'Premium Top'};
const date=x=>x?new Date(x).toLocaleString('pt-BR',{dateStyle:'short',timeStyle:'short',timeZone:'America/Sao_Paulo'}):'—';
const money=x=>(x/100).toLocaleString('pt-BR',{style:'currency',currency:'BRL'});
function el(root,tag,text,cls){const n=document.createElement(tag);if(text!=null)n.textContent=text;if(cls)n.className=cls;root.append(n);return n}
function btn(root,label,fn,cls){const b=el(root,'button',label,cls);b.onclick=fn;return b}
const statuses={pending:'Aguardando confirmação',approved:'Pagamento confirmado',refunded:'Estornado',rejected:'Recusado',charged_back:'Pagamento contestado',in_mediation:'Em análise',cancelled:'Cancelado',expired:'Vencido',authorized:'Aguardando pagamento',paid:'Pago',failed:'Falha'};
let page,admin=false,session,seq=0,form,busy=false;
const content=$('content'),modal=$('modal'),pay=$('pay'),msg=t=>$('msg').textContent=t;
function state(c){
 if(c.active)return c.state==='cancelled'?'Ativo até o vencimento • renovação cancelada':'Acesso pago ativo';
 if(c.payments?.[0]?.state==='pending'&&c.payments[0].paid)return 'Pagamento aprovado • aguardando liberação do saldo';
 if(c.until&&new Date(c.until)<=new Date())return 'Acesso pago encerrado';
 return statuses[c.payments?.[0]?.state]||statuses[c.state]||'Em análise';
}
function profile(root,u,own){
 const list=u.contracts||[];
 if(!list.length)el(root,'p',u.courses?.length?'Matrícula administrativa • sem cobrança vinculada':'Sem assinatura registrada.');
 for(const c of list){
  const a=el(root,'article'),pix=c.method==='pix-v1';
  el(a,'h3',names[c.plan]+' · '+money(c.price));
  el(a,'span',state(c),'badge'+(c.active?'':' wait'));
  el(a,'p',pix?'Pix mensal • renovação manual':c.state==='cancelled'?'Renovação cancelada':c.state==='pending'?'Cartão • em confirmação':'Cartão • cobrança mensal');
  if(c.until)el(a,'p','Fim do acesso pago em '+date(c.until)+(c.active?' · '+Math.max(0,Math.ceil((Date.parse(c.until)-Date.now())/86400000))+' dia(s) restantes':''));
  if(own&&['authorized','paid'].includes(c.state)){
   if(!pix){btn(a,'Alterar cartão',()=>openPay(c,'card'));btn(a,'Cancelar renovação',()=>openPay(c,'cancel'),'danger')}
   else if(c.state==='authorized')btn(a,'Consultar Pix',()=>openPay(c,'resumePix'));
  }
  if(c.payments?.length){
   const d=el(a,'details');el(d,'summary','Pagamentos e recibos ('+c.payments.length+')');
   for(const f of c.payments){
    el(d,'hr');el(d,'strong',(statuses[f.state]||'Em análise')+' · '+money(c.price));
    if(f.paid)el(d,'p','Pagamento em '+date(f.paid)+(f.state==='pending'?' • aguardando liberação do saldo':''));
    if(f.state==='approved'){
     el(d,'p','Saldo liberado em '+date(f.released)+' · válido até '+date(f.until));
     el(d,'p','Recibo '+f.receipt);el(d,'small',f.mail==='sent'?'E-mail aceito pelo serviço de envio':'Envio de e-mail pendente');
    }
   }
  }
 }
 if(u.courses?.length){const d=el(root,'details');el(d,'summary','Matrículas concedidas pela equipe');for(const c of u.courses)el(d,'p',c.title+(c.until?' · até '+date(c.until):' · sem vencimento definido'))}
}
function render(){
 content.replaceChildren();$('tabs').hidden=!page.admin;
 $('heading').textContent=admin?'Financeiro dos alunos':'Meu financeiro';
 $('self').setAttribute('aria-pressed',String(!admin));$('admin').setAttribute('aria-pressed',String(admin));
 if(admin&&page.admin){
  const s=el(content,'section');el(s,'h2','Situação financeira por aluno');
  const search=el(s,'input');search.placeholder='Buscar por nome';search.type='search';search.setAttribute('aria-label',search.placeholder);
  const list=el(s,'div');
  search.oninput=()=>{list.replaceChildren();for(const u of page.students.filter(u=>!u.own||u.contracts||u.courses).filter(u=>u.name.toLowerCase().includes(search.value.toLowerCase()))){
   const d=el(list,'details');el(d,'summary',u.name+' · '+(u.contracts?.length?state(u.contracts[0]):'Sem cobrança vinculada'));profile(d,u,false);
  }if(!list.children.length)el(list,'p','Nenhum aluno encontrado.')};search.oninput();return;
 }
 const u=page.students.find(x=>x.own);if(!u)throw Error('profile');
 const s=el(content,'section');el(s,'h2','Assinatura e vencimento');profile(s,u,true);
 if(!u.contracts?.some(c=>c.active||['pending','authorized','paid'].includes(c.state))){
  const p=el(content,'section');el(p,'h2','Contratar ou renovar');
  el(p,'p','O Pix vale por um mês e exige novo pagamento ao vencer. No cartão, a cobrança mensal depende da sua autorização. O acesso começa quando o saldo é liberado pelo Mercado Pago.');
  const grid=el(p,'div',null,'plans');
  for(const plan of Object.keys(names)){
   const a=el(grid,'article');el(a,'h3',names[plan]);btn(a,'Pix mensal',()=>openPay({plan},'pix'));btn(a,'Cartão',()=>openPay({plan},'subscribe'),'alt');
  }
 }
 const help=el(content,'section');el(help,'h2','Formas de pagamento');el(help,'p','A disponibilidade de cartão de débito para cobranças recorrentes depende do emissor e do Mercado Pago. O cancelamento interrompe as próximas cobranças e mantém o período já pago.');
 const link=el(help,'a','Gerenciar assinaturas no Mercado Pago ↗');link.href='https://www.mercadopago.com.br/subscriptions';link.target='_blank';link.rel='noopener noreferrer';
}
async function load(){
 const n=++seq;content.replaceChildren();$('tabs').hidden=true;$('toast').textContent='Consultando sua conta…';
 try{
  const a=await db.auth.getSession();if(n!==seq)return;session=a.data.session;if(!session)throw Error();
  const {data,error}=await db.rpc('bv_fin_dashboard');if(n!==seq)return;
  if(error||!data?.students)throw Error();page=data;admin=admin&&page.admin;$('toast').textContent='';render();
 }catch{if(n===seq){$('toast').textContent='Entre no BoniVerso para consultar seu financeiro. Se já entrou, atualize a página.';content.replaceChildren();el(content,'a','Acessar o aplicativo').href='./'}}
}
async function call(c,action,extra={}){
 const {data,error}=await db.functions.invoke('boniverso-mp-finance',{body:{action,plan:c.plan,id:c.id,...extra}});
 if(error||!data)throw Error();return data;
}
let pixTimer;
function showPix(r){
 clearTimeout(pixTimer);pay.replaceChildren();
 const messages={
  indexing:'Pedido registrado. Aguarde alguns minutos e atualize o Financeiro para consultar o Pix. Não gere outro pedido.',
  approved:'O Mercado Pago aprovou o pagamento. Aguarde a confirmação do saldo e atualize o Financeiro. Não pague novamente.',
  cancelled:'O Mercado Pago cancelou este Pix. Atualize o Financeiro antes de tentar novamente.',
  rejected:'O Mercado Pago recusou este Pix. Aguarde a atualização do Financeiro para tentar novamente.',
  refunded:'O pagamento foi estornado.',
  expired_waiting_confirmation:'Este código Pix venceu. Aguarde o Mercado Pago confirmar a situação antes de gerar outro código.'
 };
 const expire=()=>{pay.replaceChildren();msg(messages.expired_waiting_confirmation)};
 if(messages[r.status]){msg(messages[r.status]);return}
 const limit=Date.parse(r.expiry);
 if(!r.code||r.status!=='pending'||!Number.isFinite(limit)){msg('Pagamento em conferência. Feche e atualize para consultar o resultado.');return}
 if(limit<=Date.now()){expire();return}
 pixTimer=setTimeout(expire,limit-Date.now());
 msg('Confira o valor e o destinatário no banco antes de pagar.');
 el(pay,'p',(Number.isInteger(r.price_cents)?money(r.price_cents)+' · ':'')+'Código válido até '+date(r.expiry)+' (Brasília).');
 if(r.qr){const img=el(pay,'img');img.alt='QR Code Pix';img.src='data:image/png;base64,'+r.qr}
 const field=el(pay,'textarea');field.readOnly=true;field.value=r.code;field.setAttribute('aria-label','Pix Copia e Cola');
 btn(pay,'Copiar código Pix',async()=>{
  if(Date.now()>=limit){expire();return}
  try{await navigator.clipboard.writeText(r.code);if(field.isConnected)msg('Código copiado. Confira o destinatário no banco.')}
  catch{if(field.isConnected){field.select();msg('Selecione Copiar no seu dispositivo.')}}
 });
}
function loadSDK(){if(window.MercadoPago)return Promise.resolve();return new Promise((resolve,reject)=>{const s=document.createElement('script');s.src='https://sdk.mercadopago.com/js/v2';s.onload=resolve;s.onerror=reject;document.head.append(s);});}
async function openPay(c,action){
 if(busy)return;
 const n=++seq;modal.showModal();pay.replaceChildren();msg('Consultando o Mercado Pago…');
 $('title').textContent=names[c.plan];$('card-form').hidden=true;$('consent').checked=false;$('submit').disabled=true;
 const cancel=action==='cancel',pix=action==='pix',change=action==='card';
 async function send(price,extra={}){
  if(busy||n!==seq)return;busy=true;$('close').disabled=true;$('submit').disabled=true;msg('Processando…');
  try{
   const r=await call(c,action,{consent:true,consent_version:pix?'pix-v1':'monthly-v1',price_cents:price,...extra});
   if(n!==seq)return;if(r.checkout_enabled===false){msg('Vendas ainda fechadas.');return}
   if(r.status==='declined'){$('card-form').hidden=true;pay.replaceChildren();msg('O Mercado Pago recusou a solicitação. Feche esta janela para revisar os dados ou escolher outra forma de pagamento.');return}
   if(pix)showPix(r);else{$('card-form').hidden=true;pay.replaceChildren();msg(cancel?'Renovação cancelada.':change?'Atualização do cartão aceita.':'Autorização registrada. Aguarde a confirmação do pagamento e a liberação do saldo.')}
  }catch{msg('Resultado não confirmado. Atualize seu financeiro antes de tentar novamente.')}finally{busy=false;$('close').disabled=false}
 }
 try{
  if(action==='resumePix'){const r=await call(c,action);if(n===seq)showPix(r);return}
  if(cancel){msg('Interromper as próximas cobranças de '+money(c.price)+'? O período já pago será preservado.');btn(pay,'Confirmar cancelamento',e=>{e.target.disabled=true;send(c.price)},'danger');return}
  const r=await call(c,change?'cardConfig':'config');if(n!==seq)return;
  if(!r.public_key){msg('As vendas ainda estão fechadas. Nenhuma cobrança foi criada.');return}
  const price=r.price_cents;$('title').textContent+=' · '+money(price);
  if(pix){msg('Pagamento único de um mês, sem débito automático.');btn(pay,'Gerar Pix de '+money(price),e=>{e.target.disabled=true;send(price)});return}
  await loadSDK();if(n!==seq)return;
  $('card-form').hidden=false;$('email').value=session.user.email;
  $('terms').textContent='Autorizo a cobrança automática mensal de '+money(price)+' neste cartão até o cancelamento.';
  $('submit').textContent=change?'Confirmar troca de cartão':'Assinar por '+money(price)+' ao mês';
  const mp=new window.MercadoPago(r.public_key,{locale:'pt-BR'});
  form=mp.cardForm({amount:(price/100).toFixed(2),iframe:true,form:{id:'card-form',cardNumber:{id:'card-number'},expirationDate:{id:'expiry'},securityCode:{id:'cvv'},cardholderName:{id:'holder'},issuer:{id:'issuer'},installments:{id:'installments'},identificationType:{id:'doc-type'},identificationNumber:{id:'doc-number'},cardholderEmail:{id:'email'}},callbacks:{
   onFormMounted:error=>{if(n===seq){$('submit').disabled=!!error;msg(error?'Não foi possível carregar o formulário seguro.':'Preencha os dados do cartão.');}},
   onSubmit:e=>{e.preventDefault();if(n!==seq||!$('consent').checked)return;const token=form.getCardFormData()?.token;if(!token){msg('Confira os dados do cartão.');return}send(price,{card_token_id:token})}
  }});
 }catch{msg('Não foi possível consultar o pagamento. Atualize o financeiro.')}
}
$('card-form').onsubmit=e=>e.preventDefault();
$('close').onclick=()=>modal.close();modal.oncancel=e=>{if(busy)e.preventDefault()};
modal.onclose=()=>{clearTimeout(pixTimer);try{form?.unmount()}catch{}form=null;$('card-form').reset();pay.replaceChildren();load()};
$('self').onclick=()=>{admin=false;render()};$('admin').onclick=()=>{admin=true;render()};$('refresh').onclick=load;
db.auth.onAuthStateChange(e=>{if(['SIGNED_OUT','SIGNED_IN'].includes(e)){++seq;page=null;admin=false;content.replaceChildren();$('tabs').hidden=true;if(modal.open)modal.close();setTimeout(load,0)}});
window.addEventListener('pageshow',e=>{if(e.persisted)load()});load();
