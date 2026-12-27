/* Mantém as rotinas originais de navegação e os controles de acesso.
 * A apresentação compacta usa os controles existentes sem duplicar seus handlers. */
(()=>{
 const labels={admin:'Painel inicial',home:'Início',editor:'Cursos e aulas',courses:'Cursos',planner:'Planejamento',essays:'Redações',performance:'Desempenho',plans:'Assinaturas',profile:'Meu perfil',roadmap:'Etapas do projeto'};
 const groups=['Ensino e conteúdos','Comunicação','Minha conta','Administração','Mais ferramentas'];
 let scheduled=false,signature='',lastNav=null,openGroups=new Set(),pending=null,correctionCount=null,pendingBusy=false;
 const style=document.createElement('style');style.textContent=`
 #sideNav .bv-compact-menu .bv-compact-link.bv-plans-highlight{background:#ffda83!important;color:#112440!important;font-weight:800!important;min-height:44px}
 #sideNav .bv-compact-menu .bv-plans-highlight:hover{box-shadow:inset 0 0 0 2px #b98122}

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

 #sideNav .bv-compact-menu{gap:5px}
 #sideNav .bv-compact-menu .bv-compact-link{gap:12px;padding:9px 10px;min-height:46px;border-radius:11px;font-size:13px;line-height:1.35;transition:background .15s ease}
 #sideNav .bv-menu-icon{width:31px;height:31px;display:inline-grid;place-items:center;flex:0 0 31px;border-radius:9px;background:#ffffff0b;color:#c6d5ed;border:1px solid #ffffff12}
 #sideNav .bv-menu-icon svg{width:19px;height:19px}
 #sideNav .bv-menu-label{flex:1;min-width:0;overflow-wrap:anywhere}
 #sideNav .bv-compact-link[aria-current=page]{background:linear-gradient(100deg,#d6b16f28,#8aa8d31f);box-shadow:inset 3px 0 #d6b16f;color:#f5e4bf}
 #sideNav .bv-compact-link[aria-current=page] .bv-menu-icon,#sideNav .bv-compact-priority .bv-menu-icon{color:#f3d69c;background:#d6b16f19;border-color:#d6b16f30}
 #sideNav .bv-compact-menu details{margin:2px 0;border-color:#b6cbe31b}
 #sideNav .bv-compact-menu summary{gap:11px;min-height:48px;padding:8px 10px;font-size:13px;color:#e3eaf6;justify-content:flex-start;border-radius:10px}
 #sideNav .bv-compact-menu summary:hover,#sideNav .bv-compact-menu details[open]>summary{background:#ffffff08}
 #sideNav .bv-compact-menu summary:after,#sideNav .bv-compact-menu details[open]>summary:after{content:none}
 #sideNav .bv-compact-menu summary::-webkit-details-marker{display:none}
 #sideNav .bv-menu-chevron{display:inline-flex;width:17px;height:17px;color:#d6b16f;flex-shrink:0;transition:transform .15s ease}
 #sideNav .bv-menu-chevron svg{width:17px;height:17px}
 #sideNav .bv-compact-menu details[open]>summary .bv-menu-chevron{transform:rotate(180deg)}
 #sideNav .bv-compact-menu details .bv-compact-link{margin-left:12px;width:calc(100% - 12px);padding-left:12px;min-height:42px}
 #sideNav .bv-compact-menu details .bv-compact-link .bv-menu-icon{width:27px;height:27px;flex-basis:27px;background:transparent;border-color:transparent}
 #sideNav .bv-compact-menu details .bv-compact-link .bv-menu-icon svg{width:17px;height:17px}
 #sideNav .bv-compact-link:focus-visible,#sideNav .bv-compact-menu summary:focus-visible{outline:2px solid #d6b16f;outline-offset:1px}
 #sideNav .bv-compact-counter[hidden]{display:none!important}
 @media(prefers-reduced-motion:reduce){#sideNav .bv-compact-menu *{transition:none!important}}

 .bv-course-only #sideNav.bv-compact-active > .bv-compact-menu{display:none!important}
 `;document.head.append(style);
 const route=a=>{try{const u=new URL(a.href,location.href);return u.pathname.split('/').pop()+(u.hash||'')}catch{return ''}};
 function classify(node,staff){
  const k=node.dataset.id,r=route(node),id=node.id;
  if(k==='home'||k==='admin'||(!staff&&['courses','essays','plans'].includes(k)))return 'priority';
  if(k==='corrections'&&staff)return 'skip';
  if(k==='essays'&&staff)return 'skip';
  if(r==='gestao-redacoes.html'&&staff)return 'priority';
  if(k==='editor'||['courses','planner','essays','performance'].includes(k)||/turmas|live-central|aprendizagem|repertorios|biblioteca-live|gestao-videos|curso-videos|diario-classe/.test(r))return groups[0];
  if(/mensagens|forum|central-comunicacao/.test(r)||/notices-nav/.test(id))return groups[1];
  if(['profile','plans'].includes(k)||/mfa-admin|privacidade/.test(r)||id==='bvContactNav'||id==='bvSecurityNav')return groups[2];
  if(/gestao-alunos|cadastros-pendentes|seguranca|infraestrutura|diagnostico|lixeira/.test(r))return groups[3];
  return groups[4];
 }
 const paths={
 home:'<path d="m3 10 9-7 9 7v10H3z"/><path d="M9 20v-6h6v6"/>',
 book:'<path d="M12 6c-3-2-6-2-10-2v15c4 0 7 0 10 2m0-15c3-2 6-2 10-2v15c-4 0-7 0-10 2m0-15v15"/>',
 pen:'<path d="m4 20 4-1L20 7l-4-4L4 15zM14 5l4 4"/>',
 clipboard:'<rect x="5" y="4" width="14" height="17" rx="2"/><rect x="9" y="2" width="6" height="4" rx="1"/><path d="m8 13 3 3 5-6"/>',
 file:'<path d="M5 3h9l5 5v13H5zM14 3v6h5M8 13h8M8 17h8"/>',
 calendar:'<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M7 3v4m10-4v4M3 10h18M8 15h2m4 0h2"/>',
 chart:'<path d="M3 3v18h18M7 17v-5m5 5V8m5 9V5"/>',
 people:'<circle cx="9" cy="8" r="3"/><path d="M2 20v-2a7 7 0 0 1 14 0v2M16 5a3 3 0 0 1 0 6m2 3a5 5 0 0 1 4 5"/>',
 message:'<path d="M21 11a8 8 0 0 1-8 8H4l2-4a8 8 0 1 1 15-4Z"/><path d="M9 11h6"/>',
 mail:'<rect x="3" y="5" width="18" height="14" rx="2"/><path d="m3 7 9 6 9-6"/>',
 bell:'<path d="M18 8a6 6 0 0 0-12 0c0 7-3 8-3 8h18s-3-1-3-8M10 20h4"/>',
 user:'<circle cx="12" cy="8" r="4"/><path d="M4 21a8 8 0 0 1 16 0"/>',
 phone:'<rect x="7" y="2" width="10" height="20" rx="2"/><path d="M11 18h2"/>',
 shield:'<path d="m12 2 8 3v6c0 5-3 8-8 11-5-3-8-6-8-11V5z"/><path d="m8 12 3 3 5-6"/>',
 video:'<rect x="3" y="5" width="13" height="14" rx="2"/><path d="m16 10 5-3v10l-5-3"/>',
 play:'<rect x="3" y="4" width="18" height="16" rx="3"/><path d="m10 8 6 4-6 4z"/>',
 layers:'<path d="m12 3 9 5-9 5-9-5zM3 12l9 5 9-5M3 16l9 5 9-5"/>',
 moon:'<path d="M20 15a9 9 0 0 1-11-11A9 9 0 1 0 20 15z"/><path d="M18 2v6m-3-3h6"/>',
 settings:'<circle cx="12" cy="12" r="4"/><path d="M12 2v3m0 14v3M2 12h3m14 0h3M5 5l2 2m10 10 2 2M5 19l2-2M17 7l2-2"/>',
 trash:'<path d="M3 6h18M9 6V3h6v3M5 6l1 15h12l1-15M10 10v7m4-7v7"/>',
 credit:'<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M3 10h18M7 15h4"/>',
 spark:'<path d="m12 2 2.5 7.5L22 12l-7.5 2.5L12 22l-2.5-7.5L2 12l7.5-2.5z"/>',
 chevron:'<path d="m8 10 4 4 4-4"/>'
 };
 function iconFor(label,source){
  const k=source?.dataset.id||'',r=source?route(source):'',id=source?.id||'',s=(label+' '+r+' '+id).normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase();
  const fixed={home:'home',admin:'home',editor:'book',courses:'book',planner:'calendar',essays:'pen',performance:'chart',plans:'credit',profile:'user',roadmap:'layers'};
  if(fixed[k])return fixed[k];
  for(const [re,icon] of [[/questoes|simulado/,'clipboard'],[/plano de estudos/,'calendar'],[/fila de redac|fila de correc|validacoes do professor|validacoes pendentes/,'clipboard'],[/lixeira/,'trash'],[/luna|calibracao|auditoria/,'moon'],[/redac|proposta/,'file'],[/notifica|avisos/,'bell'],[/mensagen/,'mail'],[/comunicacao|forum/,'message'],[/ensino|curso|repertorio|materia/,'book'],[/celular/,'phone'],[/seguranca|privacidade/,'shield'],[/minha conta|perfil/,'user'],[/turma|aluno|matricula|cadastro/,'people'],[/ao vivo|online|live-central/,'video'],[/video|gravac/,'play'],[/calendario|diario|planejamento/,'calendar'],[/desempenho|diagnostico|infraestrutura/,'chart'],[/administracao|configuracao/,'settings'],[/ferramenta/,'layers']])if(re.test(s))return icon;
  return 'spark';
 }
 function iconNode(key,cls='bv-menu-icon'){const span=document.createElement('span');span.className=cls;span.setAttribute('aria-hidden','true');span.innerHTML='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round">'+(paths[key]||paths.spark)+'</svg>';return span;}
 function menuLabel(label,source){const span=document.createElement('span');span.className='bv-menu-label';span.textContent=label;return [iconNode(iconFor(label,source)),span]}
 function makeLink(label,source,href,priority=false){
  const n=document.createElement(href?'a':'button');if(href)n.href=href;else{n.type='button';n.onclick=()=>{if(source?.isConnected)source.click()}};
  n.className='bv-compact-link'+(priority?' bv-compact-priority':'');n.append(...menuLabel(label,source));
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
   if(k==='plans'&&!staff){item.classList.add('bv-plans-highlight');root.firstElementChild?.after(item);if(!item.parentNode)root.append(item)}else if(g==='priority')root.append(item);else grouped.get(g)?.push(item);
  }
  root.append(makeLink('Questões',null,'./questoes-v2.html'));
  if(!staff)grouped.get(groups[0]).unshift(makeLink('Meu plano de estudos',null,'./questoes-v2.html?aba=plano'));
  grouped.get(groups[0]).unshift(makeLink('Simulado semanal',null,'./questoes-v2.html?aba=simulado'));
  if(!seen.has('route:financeiro.html'))grouped.get(groups[2]).unshift(makeLink('Financeiro',null,'./financeiro.html'));
  if(!seen.has('route:calendario-aulas.html'))grouped.get(groups[0]).unshift(makeLink('Calendário de aulas',null,'./calendario-aulas.html'));
  if(staff){
   const item=makeLink('Validações do professor',null,'./redacoes-aprovacao.html',true);item.dataset.bvReviewLink='1';
   const count=document.createElement('span');count.className='bv-compact-counter';count.dataset.bvReviewCount='1';count.textContent=pending===null?'…':String(pending);item.append(count);
   const first=root.firstElementChild;const queue=makeLink('Fila de redações',null,'./redacoes-validacao.html',true);const qc=document.createElement('span');qc.className='bv-compact-counter';qc.dataset.bvCorrectionCount='1';qc.textContent=correctionCount===null?'…':String(correctionCount);qc.hidden=correctionCount===0;queue.append(qc);if(first)first.after(queue,item);else root.prepend(queue,item);
   if(!seen.has('route:gestao-redacoes.html'))root.append(makeLink('Redações e propostas',null,'./gestao-redacoes.html'));
   grouped.get(groups[4]).unshift(makeLink('Validação pedagógica da Luna',null,'./luna-validacao-pedagogica.html'));
  }
  for(const [name,items] of grouped){if(!items.length)continue;const details=document.createElement('details');details.open=openGroups.has(name);const summary=document.createElement('summary');summary.append(...menuLabel(name,null),iconNode('chevron','bv-menu-chevron'));details.append(summary,...items);details.addEventListener('toggle',()=>{if(details.open)openGroups.add(name);else openGroups.delete(name)});root.append(details)}
  nav.querySelector('.bv-compact-menu')?.remove();nav.prepend(root);nav.classList.add('bv-compact-active');refreshCount();
 }
 function schedule(){if(scheduled)return;scheduled=true;queueMicrotask(()=>{scheduled=false;render()})}
 new MutationObserver(schedule).observe(document.getElementById('app')||document.body,{childList:true,subtree:true});
 window.addEventListener('boniverso-db-ready',()=>{schedule();refreshCount()});document.addEventListener('visibilitychange',()=>{if(!document.hidden){schedule();refreshCount()}});window.addEventListener('pageshow',()=>{schedule();refreshCount()});setInterval(refreshCount,60000);schedule();
})();
