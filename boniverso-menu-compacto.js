/* Mantém as rotinas originais de navegação e os controles de acesso.
 * A apresentação compacta usa os controles existentes sem duplicar seus handlers. */
(()=>{
 const labels={admin:'Painel inicial',home:'Início',editor:'Cursos e aulas',courses:'Cursos',planner:'Planejamento',essays:'Redações',performance:'Desempenho',plans:'Assinaturas',profile:'Meu perfil',roadmap:'Etapas do projeto'};
 const groups=['Ensino e conteúdos','Comunicação','Minha conta','Administração','Mais ferramentas'];
 let scheduled=false,signature='',lastNav=null,openGroups=new Set(),pending=null,correctionCount=null,pendingBusy=false;
 const style=document.createElement('style');style.textContent=`
 #sideNav.bv-compact-active > :not(.bv-compact-menu){display:none!important}
 #sideNav .bv-compact-menu{display:flex;flex-direction:column;gap:4px;width:100%;min-width:0}
 #sideNav .bv-compact-menu .bv-compact-link{display:flex;align-items:center;gap:8px;min-height:43px;width:100%;padding:10px 12px;border:0;border-radius:9px;text-align:left;background:transparent;color:inherit;font:inherit;font-size:13px;font-weight:600;text-decoration:none;cursor:pointer;box-sizing:border-box;white-space:normal}
 #sideNav .bv-compact-link:hover,#sideNav .bv-compact-link[aria-current=page]{background:#8aa8d329}
 #sideNav .bv-compact-menu .bv-compact-priority{background:#d6b16f24;border:1px solid #d6b16f55;font-weight:750}
 #sideNav .bv-compact-counter{margin-left:auto;min-width:23px;text-align:center;border-radius:12px;background:#d6b16f;color:#142643;font-size:12px;font-weight:800;padding:2px 6px}
 #sideNav .bv-compact-menu details{margin:3px 0;border-top:1px solid #8aa8d329}
 #sideNav .bv-compact-menu summary{display:flex;align-items:center;justify-content:space-between;padding:11px 12px;font-size:12px;font-weight:750;cursor:pointer;list-style:none}
 #sideNav .bv-compact-menu summary:after{content:'+';font-size:17px}#sideNav .bv-compact-menu details[open]>summary:after{content:'−'}
 #sideNav .bv-compact-menu details .bv-compact-link{padding-left:20px}
 .bv-course-only #sideNav.bv-compact-active > .bv-compact-menu{display:none!important}
 `;document.head.append(style);
 const route=a=>{try{const u=new URL(a.href,location.href);return u.pathname.split('/').pop()+(u.hash||'')}catch{return ''}};
 function classify(node,staff){
  const k=node.dataset.id,r=route(node),id=node.id;
  if(k==='home'||k==='admin'||(!staff&&['courses','essays'].includes(k)))return 'priority';
  if(k==='corrections'&&staff)return 'skip';
  if(k==='essays'&&staff)return 'skip';
  if(r==='gestao-redacoes.html'&&staff)return 'priority';
  if(k==='editor'||['courses','planner','essays','performance'].includes(k)||/turmas|live-central|aprendizagem|repertorios|biblioteca-live|gestao-videos|curso-videos|diario-classe/.test(r))return groups[0];
  if(/mensagens|forum|central-comunicacao/.test(r)||/notices-nav/.test(id))return groups[1];
  if(['profile','plans'].includes(k)||/mfa-admin|privacidade/.test(r)||id==='bvContactNav'||id==='bvSecurityNav')return groups[2];
  if(/gestao-alunos|cadastros-pendentes|seguranca|infraestrutura|diagnostico|lixeira/.test(r))return groups[3];
  return groups[4];
 }
 function makeLink(label,source,href,priority=false){
  const n=document.createElement(href?'a':'button');if(href)n.href=href;else{n.type='button';n.onclick=()=>{if(source?.isConnected)source.click()}};
  n.className='bv-compact-link'+(priority?' bv-compact-priority':'');n.textContent=label;
  if(source?.classList.contains('active'))n.setAttribute('aria-current','page');return n;
 }
 function setCounter(){for(const e of document.querySelectorAll('[data-bv-review-count]')){const value=pending===null?'…':String(pending);if(e.textContent!==value)e.textContent=value;}}
 async function refreshCount(){if(pendingBusy||document.hidden||!document.querySelector('#sideNav.bv-compact-active .bv-compact-priority[data-bv-review-link]'))return;const db=window.BONIVERSO_DB;if(!db)return;pendingBusy=true;try{const {pendingReviewCount,pendingCorrectionCount}=await import('./bv-review-queue.js?v=20261208-priority');const role=await db.rpc('current_staff_role');if(role.error||!['teacher','admin'].includes(role.data)){pending=null;setCounter();return}[pending,correctionCount]=await Promise.all([pendingReviewCount(db),pendingCorrectionCount(db)]);setCounter();for(const e of document.querySelectorAll('[data-bv-correction-count]')){e.textContent=String(correctionCount);e.hidden=correctionCount===0;}}catch{pending=null;setCounter()}finally{pendingBusy=false}}
 function render(){
  const nav=document.getElementById('sideNav');if(!nav)return;
  const original=[...nav.children].filter(n=>!n.classList.contains('bv-compact-menu')&&(n.tagName==='A'||n.tagName==='BUTTON'));
  const staff=original.some(n=>n.dataset.id==='admin'),student=original.some(n=>n.dataset.id==='home');
  if(document.documentElement.classList.contains('bv-course-only')||(!staff&&!student)){nav.classList.remove('bv-compact-active');nav.querySelector('.bv-compact-menu')?.remove();signature='';pending=null;return}
  const sig=JSON.stringify(original.map(n=>[n.tagName,n.id,n.dataset.id,n.href||'',n.classList.contains('active'),n.textContent.replace(/\s+/g,' ').trim(),n.querySelector('.bv-msg-unread-badge')?.hidden]));
  if(nav===lastNav&&sig===signature&&nav.querySelector('.bv-compact-menu'))return;
  if(lastNav!==nav){lastNav=nav;pending=null;correctionCount=null;}signature=sig;
  const root=document.createElement('div');root.className='bv-compact-menu';
  const grouped=new Map(groups.map(k=>[k,[]])),seen=new Set();
  for(const n of original){
   const k=n.dataset.id,r=route(n),key=k?'page:'+k:r?'route:'+r:'id:'+n.id;
   const g=classify(n,staff);if(g==='skip'||seen.has(key))continue;seen.add(key);
   let name=labels[k]||n.textContent.replace(/^[^\p{L}\p{N}]+/u,'').replace(/\s+/g,' ').trim();
   if(r==='gestao-redacoes.html')name='Redações e propostas';
   if(n.id==='bv-notices-nav')name='Notificações';
   if(n.hasAttribute('data-bv-messages-link'))name='Mensagens';
   const item=makeLink(name,n,n.tagName==='A'&&n.id!=='bvContactNav'?n.href:null);if(n.hasAttribute('data-bv-messages-link')){const originalBadge=n.querySelector('.bv-msg-unread-badge');if(originalBadge&&!originalBadge.hidden&&Number.parseInt(originalBadge.textContent,10)>0){const badge=document.createElement('span');badge.className='bv-compact-counter';badge.textContent=originalBadge.textContent;item.append(badge);}}
   if(g==='priority')root.append(item);else grouped.get(g)?.push(item);
  }
  if(staff){
   const item=makeLink('Validações pendentes',null,'./redacoes-validacao.html?estado=validacao',true);item.dataset.bvReviewLink='1';const ico=document.createElement('span');ico.textContent='✓';ico.setAttribute('aria-hidden','true');item.prepend(ico);
   const count=document.createElement('span');count.className='bv-compact-counter';count.dataset.bvReviewCount='1';count.textContent=pending===null?'…':String(pending);item.append(count);
   const first=root.firstElementChild;const queue=makeLink('Fila de correções',null,'./redacoes-validacao.html',true);const pen=document.createElement('span');pen.textContent='✎';pen.setAttribute('aria-hidden','true');queue.prepend(pen);const qc=document.createElement('span');qc.className='bv-compact-counter';qc.dataset.bvCorrectionCount='1';qc.textContent=correctionCount===null?'…':String(correctionCount);qc.hidden=correctionCount===0;queue.append(qc);if(first)first.after(queue,item);else root.prepend(queue,item);
   if(!seen.has('route:gestao-redacoes.html'))root.append(makeLink('Redações e propostas',null,'./gestao-redacoes.html'));
   grouped.get(groups[4]).unshift(makeLink('Validação pedagógica da Luna',null,'./luna-validacao-pedagogica.html'));
  }
  for(const [name,items] of grouped){if(!items.length)continue;const details=document.createElement('details');details.open=openGroups.has(name);const summary=document.createElement('summary');summary.textContent=name;details.append(summary,...items);details.addEventListener('toggle',()=>{if(details.open)openGroups.add(name);else openGroups.delete(name)});root.append(details)}
  nav.querySelector('.bv-compact-menu')?.remove();nav.prepend(root);nav.classList.add('bv-compact-active');refreshCount();
 }
 function schedule(){if(scheduled)return;scheduled=true;queueMicrotask(()=>{scheduled=false;render()})}
 new MutationObserver(schedule).observe(document.getElementById('app')||document.body,{childList:true,subtree:true});
 window.addEventListener('boniverso-db-ready',()=>{schedule();refreshCount()});document.addEventListener('visibilitychange',()=>{if(!document.hidden){schedule();refreshCount()}});window.addEventListener('pageshow',()=>{schedule();refreshCount()});setInterval(refreshCount,60000);schedule();
})();
