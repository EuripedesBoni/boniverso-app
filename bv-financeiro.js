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
const isAnnual=c=>['annual12-v1','pix-year-v1'].includes(c.method);
const version='BV-2026-12-21.1',hash='7a12735362fc2a480a0c65dd58ff2339fa0af2654aa26a2acc1427e3d0df4127';
const support='institutoalpha.go@gmail.com';
function linkTo(root,label,path){const a=el(root,'a',label);a.href=path;a.target='_blank';a.rel='noopener noreferrer';return a}
function check(root,text){const label=el(root,'label',null,'consent');const box=el(label,'input');box.type='checkbox';el(label,'span',text);return box}
function input(root,label,type){const l=el(root,'label',label);const a=el(l,'input');a.type=type;a.required=true;return a}
function verification(root){
 const d=el(root,'details');el(d,'summary','Verificar contratante e vínculo com estudante');
 el(d,'p','Use somente após conferência segura da maioridade e, quando aplicável, da representação. Não guarde cópias de documentos aqui. A validação substitui a anterior para novas contratações.');
 const form=el(d,'form'),s=input(form,'E-mail confirmado do estudante','email');
 const kind=el(el(form,'label','Situação verificada'),'select');
 for(const [key,name] of Object.entries({adult:'Adulto em nome próprio',child:'Criança com responsável',teen:'Adolescente com responsável',revoke:'Revogar para novas contratações'}))el(kind,'option',name).value=key;
 const a=input(form,'E-mail da conta própria do responsável','email'),until=input(form,'Validade da verificação (até 366 dias ou mudança de faixa, o que vier primeiro)','date');
 kind.onchange=()=>{a.parentNode.hidden=a.disabled=['adult','revoke'].includes(kind.value);until.parentNode.hidden=until.disabled=kind.value==='revoke'};kind.onchange();
 const checked=check(form,'Conferi os dados e a legitimidade da solicitação.');checked.required=true;
 const send=el(form,'button','Registrar verificação'),status=el(form,'p');status.setAttribute('role','status');
 form.onsubmit=async e=>{e.preventDefault();if(send.disabled||!confirm('Confirmar a operação para '+s.value+'?'))return;
 send.disabled=true;
 try{const r=await db.rpc('bv_legal_verify_v1',{p_student:s.value,p_signer:a.disabled?s.value:a.value,p_kind:kind.value,p_until:until.disabled?null:until.value,p_checked:checked.checked});
 if(r.error||!r.data)throw Error();status.textContent='Operação registrada.';form.reset();kind.onchange()}catch{status.textContent='Confira os e-mails, o vínculo, a data e a autenticação administrativa.'}finally{send.disabled=false}};
}
async function signatureForm(c,price,pix,n,annual){
 const {data,error}=await db.rpc('bv_legal_choices_v1');if(n!==seq)return;
 if(error||!data?.length){msg('É necessário validar a maioridade e, se houver menor, o vínculo do responsável. Fale com '+support+'. Não envie documentos por e-mail.');return}
 msg('Revise o pedido antes de assinar. Você pode corrigir os dados ou fechar sem contratar.');
 el(pay,'strong',names[c.plan]+' · '+money(price)+(annual&&pix?' • Pix anual à vista, 12 meses de fidelização sem renovação automática':annual?' • 12 × '+money(price/12)+' sem juros, 12 meses sem renovação automática. Fidelização de 12 meses.':pix?' • um mês, sem renovação automática':' • cobrança mensal automática até cancelar'));
 el(pay,'p','O período contratado começa após a liberação do saldo. Você pode desistir em sete dias e solicitar restituição integral.');
 el(pay,'p','Alpha Assessoria Educacional • CNPJ 27.532.492/0001-12 • '+support);
 const choice=el(el(pay,'label','Estudante beneficiário'),'select');
 for(const item of data)el(choice,'option',item.name+(item.kind==='adult'?' • minha conta':' • menor sob minha responsabilidade')).value=item.link;
 const name=input(pay,'Seu nome completo para assinar','text');name.maxLength=150;name.autocomplete='name';
 el(pay,'p','Conta verificada • '+session.user.email);
 linkTo(pay,'Ler ou imprimir os quatro documentos • '+version,'./contrato.html');
 const fidelity=annual?check(pay,'Aceito a fidelização de 12 meses com desconto de '+(pix?'10% no Pix à vista':'5% no cartão parcelado')+'. Após os sete dias de arrependimento, se eu cancelar por conveniência, a multa será de 10% sobre o saldo dos dias restantes. O desconto é mantido. Não há multa por falha da Alpha. Consultei a cláusula 2.3.'):null;
 const accept=check(pay,'Li e aceito o contrato, a oferta e a política de cancelamento. Confirmo minha assinatura eletrônica simples.');
 const notice=check(pay,'Li o aviso de privacidade. Esta ciência não autoriza publicidade nem divulgação de imagem.');
 const guardian=check(pay,'Li a política de menores. Sou responsável legal pelo estudante e assumo os pagamentos em meu nome.');
 choice.onchange=()=>{if(fidelity)fidelity.checked=false;guardian.parentNode.hidden=data[choice.selectedIndex].kind==='adult';guardian.checked=accept.checked=notice.checked=false};choice.onchange();
 name.oninput=()=>{if(fidelity)fidelity.checked=false;accept.checked=false};
 return ()=>{const row=data[choice.selectedIndex];
 if((annual&&!fidelity.checked)||!row||name.value.trim().length<5||!name.value.trim().includes(' ')||!accept.checked||!notice.checked||(row.kind!=='adult'&&!guardian.checked)){
 msg('Confira seu nome completo e marque as declarações aplicáveis.');modal.scrollTop=0;return null}
 return {name:name.value.trim(),link:row.link,accept:true,notice:true,responsible:guardian.checked,version,hash,plan:c.plan,price, ...(annual?{fidelity12:true,feePercent:10,installments:pix?1:12,unit:pix?price:price/12,interestFree:true}:{}),method:annual&&pix?'pix-year-v1':annual?'annual12-v1':pix?'pix-v1':'monthly-v1'}};
}
function reviewAnnual(a,c,own){
 if(c.review){
  el(a,'strong','Revisão registrada em '+date(c.review.time));
  el(a,'p','Multa de '+money(c.review.fee)+' • Devolução definida em '+money(c.review.refund)+'. O registro não comprova o estorno. Consulte o pagamento e a fatura.');
  return;
 }
 if(own||!admin||!page.admin||!c.quote||c.manage||!isAnnual(c))return;
 const panel=el(a,'details');el(panel,'summary','Revisar cancelamento anual');
 el(panel,'p','Confira o pagamento, a data original do pedido e eventuais falhas do serviço. Registrar a decisão não movimenta dinheiro.');
 const label=el(panel,'label','Motivo da decisão'),mode=el(label,'select');
 for(const [k,v] of [['','Escolha uma opção'],['full','Restituição integral'],['waiver','Saldo proporcional sem multa'],['voluntary','Saída por conveniência']])el(mode,'option',v).value=k;
 const fee=input(panel,'Multa em reais','text');fee.inputMode='decimal';
 const note=input(panel,'Justificativa interna, sem dados pessoais','text');note.maxLength=400;
 const result=el(panel,'p');result.setAttribute('aria-live','polite');
 const amount=()=>/^\d{1,4}([.,]\d{1,2})?$/.test(fee.value)?Math.round(Number(fee.value.replace(',','.'))*100):-1;
 const limit=()=>mode.value==='voluntary'?c.quote.maxFee:0;
 const calc=()=>{
  const n=amount();
  if(!mode.value||n<0||n>limit()){result.textContent='Escolha o motivo e informe uma multa entre zero e '+money(limit())+'.';return false}
  result.textContent='Multa de '+money(n)+' • Devolução de '+money((mode.value==='full'?c.price:c.quote.balance)-n);return true
 };
 mode.onchange=()=>{fee.value='0,00';fee.disabled=!limit();calc()};fee.oninput=calc;mode.onchange();
 const submit=btn(panel,'Registrar decisão',async()=>{
  if(!calc())return;
  if(note.value.trim().length<10){result.textContent='Justifique a decisão com pelo menos 10 caracteres.';return}
  if(!confirm(result.textContent+'. Registrar a decisão definitiva sem emitir o estorno?'))return;
  submit.disabled=true;
  try{
   const {data,error}=await db.rpc('bv_review_annual_v3',{p_id:c.id,p_reason:mode.value,p_note:note.value.trim(),p_fee:amount()});
   if(error||data!==true)throw Error();
   await load();
  }catch{result.textContent='Decisão não confirmada. Atualize o painel e confira a autenticação e o pagamento.';submit.disabled=false}
 });
}
function agreementTools(a,c,own){
 if(!c.signed)return;
 if(c.student)el(a,'p','Estudante • '+c.student);
 btn(a,'Consultar contrato assinado',async()=>{
 const ticket=++seq;modal.showModal();pay.replaceChildren();$('card-form').hidden=true;$('title').textContent='Contrato e comprovante';msg('Consultando registro…');
 const {data,error}=await db.rpc('bv_signed_copy_v1',{p_id:c.id});if(ticket!==seq||!modal.open)return;
 if(error||!data){msg('Não foi possível consultar o contrato.');return}
 const e=data.evidence;
 const text=['BoniVerso • Comprovante de assinatura eletrônica simples','Pedido '+e.order,'Contratante • '+e.name+' • '+e.email,'Estudante • '+e.beneficiary,'Plano • '+names[e.plan]+' • '+money(e.amount)+(e.method==='pix-year-v1'?' • Pix anual à vista, sem renovação automática':e.installments===12?' • crédito anual em 12 × '+money(e.amount/12)+' sem juros, sem renovação automática':e.recurring?' • cartão mensal autorizado':' • Pix mensal sem recorrência'),'Assinado em '+date(e.time)+' (Brasília)','Aceite do contrato e cancelamento, ciência de privacidade'+(e.guardian?' e declaração de responsabilidade legal.':'.'),...(e.fidelity12?['Aceite específico de fidelização por 12 meses e multa de 10% sobre o saldo restante nas condições da cláusula 2.3.']:[]),'Versão '+e.version,'SHA-256 dos termos '+e.terms_hash,'SHA-256 do registro '+data.fingerprint,data.body].join('\n\n');
 msg('Guarde uma cópia em local seguro.');
 btn(pay,'Salvar cópia em texto',()=>{const url=URL.createObjectURL(new Blob([text],{type:'text/plain;charset=utf-8'}));const l=document.createElement('a');l.href=url;l.download='BoniVerso-'+c.id+'.txt';l.click();setTimeout(()=>URL.revokeObjectURL(url),30000)});
 el(pay,'div',text).style.cssText='white-space:pre-wrap;overflow-wrap:anywhere;margin-top:15px';
 },'alt');
 const quote=c.quote;
 const preview=quote?'Saldo dos dias restantes de '+money(quote.balance)+(quote.maxFee?' • Multa estimada por saída voluntária de '+money(quote.maxFee)+' • Devolução estimada de '+money(quote.net)+'. Sem multa em caso de falha da Alpha ou isenção legal.':'. Sem multa.'):'';
 if(!c.review&&preview&&(own||c.withdrawal))el(a,'p',preview+' A equipe confere o motivo e eventuais estornos antes de aplicar qualquer desconto.');
 if(c.withdrawal){el(a,'p','Pedido de devolução em '+date(c.requested)+' • Protocolo '+c.withdrawal,'wait');reviewAnnual(a,c,own);return}
 if(own&&c.manage&&c.state!=='failed'){
 btn(a,isAnnual(c)?'Cancelar plano anual e solicitar reembolso':'Solicitar arrependimento e reembolso',async ev=>{
 if(!confirm(isAnnual(c)?'Encerrar o acesso anual agora? Devolução integral no prazo de arrependimento. '+(preview||'A equipe verificará o pagamento e as condições do contrato assinado.'):'Registrar a desistência da contratação e solicitar a devolução do valor? A equipe verificará os prazos e o pagamento.'))return;
 ev.target.disabled=true;
 const {data,error}=await db.rpc('bv_withdraw_v1',{p_id:c.id});
 if(error||!data){ev.target.disabled=false;alert('Não foi possível registrar. Escreva para '+support+' e guarde a mensagem.');return}
 let renewal='';
 if(c.method==='monthly-v1'&&['authorized','paid'].includes(c.state)){
 try{const r=await call(c,'cancel',{consent:true,price_cents:c.price});renewal=r.status==='cancelled'?' Renovação cancelada.':' A equipe precisa conferir a renovação.'}catch{renewal=' A equipe precisa conferir a renovação.'}}
 alert('Solicitação recebida. Protocolo '+data+'. O reembolso será tratado pela equipe.'+renewal);load();
 },'danger')}
}

function profile(root,u,own){
 const list=u.contracts||[];
 if(!list.length)el(root,'p',u.courses?.length?'Matrícula administrativa • sem cobrança vinculada':'Sem assinatura registrada.');
 for(const c of list){
  const a=el(root,'article'),pix=['pix-v1','pix-year-v1'].includes(c.method),annual=isAnnual(c);
  el(a,'h3',names[c.plan]+' · '+money(c.price));
  el(a,'span',state(c),'badge'+(c.active?'':' wait'));
  el(a,'p',annual&&pix?'Pix anual à vista • 12 meses sem renovação automática':annual?'Crédito anual • 12 × '+money(c.price/12)+' sem juros, sem renovação automática':pix?'Pix mensal • renovação manual':c.state==='cancelled'?'Renovação cancelada':c.state==='pending'?'Cartão • em confirmação':'Cartão • cobrança mensal');
  if(c.until)el(a,'p','Fim do acesso pago em '+date(c.until)+(c.active?' · '+Math.max(0,Math.ceil((Date.parse(c.until)-Date.now())/86400000))+' dia(s) restantes':''));
  agreementTools(a,c,own);
  if(own&&c.manage&&['authorized','paid'].includes(c.state)){
   if(!pix&&!annual){btn(a,'Alterar cartão',()=>openPay(c,'card'));btn(a,'Cancelar renovação',()=>openPay(c,'cancel'),'danger')}
   else if(pix&&c.state==='authorized')btn(a,'Consultar Pix',()=>openPay(c,'resumePix'));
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
  verification(s);
  const search=el(s,'input');search.placeholder='Buscar por nome';search.type='search';search.setAttribute('aria-label',search.placeholder);
  const list=el(s,'div');
  search.oninput=()=>{list.replaceChildren();for(const u of page.students.filter(u=>!u.own||u.contracts||u.courses).filter(u=>u.name.toLowerCase().includes(search.value.toLowerCase()))){
   const d=el(list,'details');el(d,'summary',u.name+(u.contracts?.some(c=>c.withdrawal&&isAnnual(c)&&!c.review)?' · Cancelamento a revisar':'')+' · '+(u.contracts?.length?state(u.contracts[0]):'Sem cobrança vinculada'));profile(d,u,false);
  }if(!list.children.length)el(list,'p','Nenhum aluno encontrado.')};search.oninput();return;
 }
 const u=page.students.find(x=>x.own);if(!u)throw Error('profile');
 const s=el(content,'section');el(s,'h2','Assinatura e vencimento');profile(s,u,true);
 {
  const p=el(content,'section');el(p,'h2','Contratar ou renovar');
  el(p,'p','O Pix mensal vale por um mês e exige novo pagamento ao vencer. O cartão mensal renova automaticamente com autorização. No anual, economize 10% no Pix à vista ou 5% no cartão em 12 parcelas sem juros, sem renovação automática. Fidelização anual de 12 meses. Após os sete dias de arrependimento, a saída por conveniência pode gerar multa de 10% sobre o saldo dos dias restantes. Mantém-se o desconto. Não há multa por falha da Alpha. O acesso começa quando o saldo é liberado pelo Mercado Pago.');
  if(!page.legal_ready||!page.sales_ready)el(p,'p','Vendas fechadas. Consulte o contrato antes do lançamento.','wait');
  const grid=el(p,'div',null,'plans');
  for(const plan of Object.keys(names)){
   const a=el(grid,'article');el(a,'h3',names[plan]);const monthly={basic:4990,plus:5990,prime:8990}[plan],unit=Math.floor(monthly*95/100);
   el(a,'p',{basic:'ENEM • 4 aulas ao vivo por mês, cinco competências, repertórios e correções revisadas.',plus:'Vestibulares e concursos • 2 aulas ao vivo por mês, gêneros textuais, argumentação e correções revisadas.',prime:'Todos os cursos comerciais do catálogo Premium • 6 aulas coletivas e 1 individual por mês, prioridade nas correções e plano de estudos personalizado.'}[plan]);
   el(a,'strong','Mensal • '+money(monthly));el(a,'p','Melhor oferta • Pix anual de '+money(monthly*108/10)+' à vista com 10% de desconto.');el(a,'p','Anual no cartão • 5% de desconto • 12 × '+money(unit)+' sem juros. Total de '+money(12*unit)+'.');
   btn(a,'Pix mensal',()=>openPay({plan},'pix'));btn(a,'Cartão mensal',()=>openPay({plan},'subscribe'),'alt');btn(a,'Pix anual • 10% de desconto',()=>openPay({plan},'yearPix'));btn(a,'Crédito anual em 12×',()=>openPay({plan},'annual'));
  }
 }
 const help=el(content,'section');el(help,'h2','Formas de pagamento');el(help,'p','A disponibilidade de cartão de débito para cobranças recorrentes depende do emissor e do Mercado Pago. No cartão mensal, o cancelamento interrompe as próximas cobranças e mantém o período já pago.');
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
 let getSignature;
 const yearPix=action==='yearPix',annual=yearPix||action==='annual',cancel=action==='cancel',pix=yearPix||action==='pix',change=action==='card';
 async function send(price,extra={}){
  if(busy||n!==seq)return;
  if(annual||pix||action==='subscribe'){const signature=getSignature?.();if(!signature)return;extra.signature=signature;pay.querySelectorAll('button,select,input').forEach(e=>e.disabled=true)}
  busy=true;$('close').disabled=true;$('submit').disabled=true;msg('Processando…');
  try{
   const r=await call(c,action,{consent:true,consent_version:annual&&pix?'pix-year-v1':annual?'annual12-v1':pix?'pix-v1':'monthly-v1',price_cents:price,...extra});
   if(n!==seq)return;if(r.checkout_enabled===false){msg('Vendas ainda fechadas.');return}
   if(r.status==='review'){pay.replaceChildren();$('card-form').hidden=true;msg('Compra ainda não confirmada. Pode haver reserva temporária de limite. Não repita o pagamento. Consulte o atendimento.');return}
   if(r.status==='declined'){$('card-form').hidden=true;pay.replaceChildren();msg('O Mercado Pago recusou a solicitação. Feche esta janela para revisar os dados ou escolher outra forma de pagamento.');return}
   if(pix)showPix(r);else{$('card-form').hidden=true;pay.replaceChildren();msg(cancel?'Renovação cancelada.':change?'Atualização do cartão aceita.':'Autorização registrada. Aguarde a confirmação do pagamento e a liberação do saldo.')}
  }catch{msg('Resultado não confirmado. Atualize seu financeiro antes de tentar novamente.')}finally{busy=false;$('close').disabled=false}
 }
 try{
  if(action==='resumePix'){const r=await call(c,action);if(n===seq)showPix(r);return}
  if(cancel){msg('Interromper as próximas cobranças de '+money(c.price)+'? O período já pago será preservado.');btn(pay,'Confirmar cancelamento',e=>{e.target.disabled=true;send(c.price)},'danger');return}
  if(!change&&(!page.legal_ready||!page.sales_ready)){msg('Contratações ainda fechadas. Nenhuma cobrança foi criada.');linkTo(pay,'Consultar contrato e políticas','./contrato.html');return}
  const r=await call(c,yearPix?'yearPixConfig':annual?'annualConfig':change?'cardConfig':'config');if(n!==seq)return;
  if(yearPix?!(r.method==='pix-year-v1'&&r.price_cents==={basic:53892,plus:64692,prime:97092}[c.plan]):!r.public_key){msg('As vendas ainda estão fechadas. Nenhuma cobrança foi criada.');return}
  const price=r.price_cents;$('title').textContent+=' · '+money(price);
  if(!change){getSignature=await signatureForm(c,price,pix,n,annual);if(!getSignature||n!==seq)return}
  if(pix){btn(pay,'Assinar e gerar Pix de '+money(price),()=>send(price));return}
  await loadSDK();if(n!==seq)return;
  $('card-form').hidden=false;$('email').value=session.user.email;
  $('terms').textContent=annual?'Autorizo uma compra anual de '+money(price)+' em 12 × '+money(price/12)+' sem juros no crédito. Não haverá renovação automática.':'Autorizo a cobrança automática mensal de '+money(price)+' neste cartão até o cancelamento.';
  $('submit').textContent=annual?'Assinar e pagar em 12 × '+money(price/12):change?'Confirmar troca de cartão':'Assinar e autorizar '+money(price)+' ao mês';
  const mp=new window.MercadoPago(r.public_key,{locale:'pt-BR'});
  form=mp.cardForm({amount:(price/100).toFixed(2),iframe:true,form:{id:'card-form',cardNumber:{id:'card-number'},expirationDate:{id:'expiry'},securityCode:{id:'cvv'},cardholderName:{id:'holder'},issuer:{id:'issuer'},installments:{id:'installments'},identificationType:{id:'doc-type'},identificationNumber:{id:'doc-number'},cardholderEmail:{id:'email'}},callbacks:{
   onFormMounted:error=>{if(n===seq){$('submit').disabled=!!error;msg(error?'Não foi possível carregar o formulário seguro.':'Preencha os dados do cartão.');}},
   onSubmit:e=>{e.preventDefault();if(n!==seq||!$('consent').checked)return;const data=form.getCardFormData(),token=data?.token;
    if(annual&&Number(data.installments)!==12){msg('Selecione 12 parcelas sem juros. Se indisponível, escolha outro cartão.');return}if(!token){msg('Confira os dados do cartão.');return}send(price,{card_token_id:token,...(annual?{installments:12,payment_method_id:data.paymentMethodId}:{})})}
  }});
 }catch{msg('Não foi possível consultar o pagamento. Atualize o financeiro.')}
}
$('card-form').onsubmit=e=>e.preventDefault();
$('close').onclick=()=>modal.close();modal.oncancel=e=>{if(busy)e.preventDefault()};
modal.onclose=()=>{clearTimeout(pixTimer);try{form?.unmount()}catch{}form=null;$('card-form').reset();pay.replaceChildren();load()};
$('self').onclick=()=>{admin=false;render()};$('admin').onclick=()=>{admin=true;render()};$('refresh').onclick=load;
db.auth.onAuthStateChange(e=>{if(['SIGNED_OUT','SIGNED_IN'].includes(e)){++seq;page=null;admin=false;content.replaceChildren();$('tabs').hidden=true;if(modal.open)modal.close();setTimeout(load,0)}});
window.addEventListener('pageshow',e=>{if(e.persisted)load()});load();
