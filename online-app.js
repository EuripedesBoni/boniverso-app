import {essayOverview,performanceOverview,bindEssayFilters,essayTheme,finalEssayScore} from './bv-student-essays.js?v=20261216-calibracao';
/* BoniVerso RSB Educação — modo online autenticado.
   Vitrine comercial em preparação, sem chaves secretas. Permissões no Supabase RLS. */
export async function startBoniVerso(db, {recoveryLink=false}={}) {
  const $ = (s, root=document) => root.querySelector(s);
  const esc = x => String(x ?? '').replace(/[&<>"']/g, k => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[k]));
  const brl = cents => (Number(cents||0)/100).toLocaleString('pt-BR',{style:'currency',currency:'BRL'});
  const brDate = date => date ? new Date(date.includes('T')?date:date+'T12:00:00').toLocaleDateString('pt-BR') : 'Sem prazo';
  const svg = (name,size=19) => { const p={home:'<path d="m3 10 9-7 9 7v10H3z"/>',book:'<path d="M12 6c-3-2-6-2-10-2v15c4 0 7 0 10 2m0-15c3-2 6-2 10-2v15c-4 0-7 0-10 2m0-15v15"/>',calendar:'<rect x="3" y="5" width="18" height="16" rx="2"/><path d="M7 3v4m10-4v4M3 10h18"/>',pen:'<path d="m4 20 4-1L20 7l-4-4L4 15zM14 5l4 4"/>',chart:'<path d="M4 20v-8m5 8V5m5 15v-5m5 5V8"/>',profile:'<circle cx="12" cy="8" r="4"/><path d="M4 22c0-5 3-8 8-8s8 3 8 8"/>',people:'<circle cx="8" cy="8" r="3"/><path d="M2 20v-2a6 6 0 0 1 12 0v2m3-13a3 3 0 0 1 0 6"/>',credit:'<rect x="2" y="5" width="20" height="14" rx="3"/><path d="M2 11h20"/>',check:'<path d="m4 12 5 5L20 6"/>',plus:'<path d="M12 5v14M5 12h14"/>',play:'<path d="m8 5 11 7-11 7z"/>',lock:'<rect x="5" y="10" width="14" height="12" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3"/>',logout:'<path d="M10 4H4v16h6m5-3 5-5-5-5m5 5H8"/>',menu:'<path d="M4 6h16M4 12h16M4 18h16"/>'}[name]||'<circle cx="12" cy="12" r="9"/>'; return `<svg aria-hidden="true" width="${size}" height="${size}" viewBox="0 0 24 24" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" fill="none">${p}</svg>`; };
  const originalShell = $('#app').innerHTML;
  let courseOnly=false, courseOnlyWriting=false, courseOnlyQuestions=false;
  let user=null, profile=null, staffRole=null, screen='home', recovery=false, avatarUrl=null, accountStatus='active', contact=null, contactError=false, passwordBusy=false;
  const currentPasswordEnforced=window.BONIVERSO_CONFIG?.requireCurrentPasswordEnabled===true;
  const contactLabel=v=>{const s=String(v||'');return /^\+55\d{11}$/.test(s)?'+55 ('+s.slice(3,5)+') '+s.slice(5,10)+'-'+s.slice(10):s||'Não cadastrado';};
  window.addEventListener('bv-contact-updated',e=>{if(user&&e.detail?.user_id===user.id){contact={mobile:e.detail.mobile};contactError=false;const field=$('#bvProfileMobile');if(field)field.value=contactLabel(contact.mobile);}});
  let courses=[],lessons=[],tasks=[],assignments=[],submissions=[],essayRetries=[],plans=[],enrollments=[],subscriptions=[],progress=[];
  const viewNames={home:'Início',courses:'Cursos',planner:'Plano de estudos',essays:'Redações',performance:'Desempenho',plans:'Planos',profile:'Meu perfil',admin:'Painel do professor',editor:'Editor de cursos',corrections:'Correções',roadmap:'Evolução do projeto'};
  const navStudent=[['home','Início','home'],['courses','Cursos','book'],['planner','Meu planejamento','calendar'],['essays','Redações','pen'],['performance','Desempenho','chart'],['plans','Assinaturas','credit'],['profile','Meu perfil','profile']];
  const navStaff=[['admin','Painel do professor','home'],['editor','Cursos e aulas','book'],['corrections','Corrigir redações','pen'],['essays','Atividades','calendar'],['profile','Meu perfil','profile'],['roadmap','Etapas do projeto','calendar']];
  const limitedNav=()=>[
    ['courses','Cursos','book'],
    ...(courseOnlyWriting?[
      ['essays','Redações','pen'],
      ['performance','Meu Desempenho','chart'],
      ['repertoires','Repertório Semanal','book','./repertorios-semanais.html']
    ]:[]),
    ...(courseOnlyQuestions?[['questions','Banco de questões','book','./questoes-v2.html?rev=scope1']]:[]),
    ['profile','Meu perfil','profile']
  ];
  function renderNavItem([key,title,icon,href], className, mobile=false){
    const classes=className+(key===screen?' active':'');
    const allowed=courseOnly?' data-bv-limited-nav':'';
    const content=svg(icon)+'<span>'+esc(mobile&&key==='repertoires'?'Repertório':title)+'</span>';
    return href
      ? `<a class="${classes}" href="${href}" aria-label="${esc(title)}" ${key==='repertoires'?'data-bv-weekly-nav':''}${allowed}>${content}</a>`
      : `<button class="${classes}" data-online-action="nav" data-id="${key}"${allowed}>${content}</button>`;
  }
  function toast(msg){const c=$('#toasts');if(!c){alert(msg);return;}const x=document.createElement('div');x.className='toast';x.textContent=msg;c.appendChild(x);setTimeout(()=>x.remove(),4200);}
  function errorLabel(err){return /Invalid login credentials/i.test(err?.message||'')?'E-mail ou senha não conferem.':err?.message||'Não foi possível concluir esta ação.';}
  function pageTitle(k,title,subtitle){return `<div class="page-top"><div><div class="eyebrow">BONIVERSO · RSB EDUCAÇÃO</div><h1>${esc(title)}</h1><p>${esc(subtitle||'')}</p></div></div>`;}
  function cardStat(name,val,icon){return `<div class="stat-card"><span class="stat-icon blue">${svg(icon)}</span><div><b>${esc(val)}</b><small>${esc(name)}</small></div></div>`;}
  function empty(title,descr){return `<div class="empty">${svg('book',35)}<h3>${esc(title)}</h3><p>${esc(descr)}</p></div>`;}
  function action(label,act,id='',kind=''){return `<button class="btn ${kind}" type="button" data-online-action="${esc(act)}" data-id="${esc(id)}">${esc(label)}</button>`;}
  function formRow(label,name,val='',type='text',extra=''){return `<div class="form-field"><label for="f_${esc(name)}">${esc(label)}</label><input id="f_${esc(name)}" name="${esc(name)}" type="${esc(type)}" value="${esc(val)}" ${extra}/></div>`;}
  function showAuth(mode='login',message='') {
    window.BV_CAPTCHA?.dispose();
    user=null;
    $('#app').innerHTML=`<main class="login-layout"><section class="login-showcase"><div class="login-brand"><img src="icon-192.png" alt="BoniVerso"/><div><h1>Boni<span>Verso</span></h1><p>Uma plataforma RSB Educação</p></div></div><div class="login-hero"><div class="eyebrow" style="color:#D6B16F">SEU UNIVERSO DE CONHECIMENTO</div><h2>Aprender pode transformar o seu futuro.</h2><p>Redação, Língua Portuguesa e literatura com o Prof. Rafa Boni.</p></div><img class="login-teacher" src="rafa-boni-cutout.png" alt="Prof. Rafael Bonifácio"/></section><section class="login-formside"><div class="login-formcard"><div class="eyebrow">INSTITUTO RSB EDUCAÇÃO</div><h2>${mode==='signup'?'Crie sua conta':mode==='reset'?'Recuperar acesso':mode==='reset-sent'?'Confira seu e-mail':'Bem-vindo ao BoniVerso'}</h2><p class="muted" style="margin:8px 0 23px">${mode==='signup'?'Organize seus estudos e acompanhe sua evolução.':mode==='reset'?'Informe seu e-mail e clique em Enviar instruções. Depois, abra sua caixa de entrada e siga o link de recuperação.':mode==='reset-sent'?'A solicitação foi registrada. A recuperação continua no link que chegar ao seu e-mail, não nesta página.':'Entre com seu e-mail e senha para acessar sua plataforma.'}</p>${message?`<div class="callout" role="status">${esc(message)}</div>`:''}${mode==='reset-sent'?'<div class="callout section" role="status">Abra seu e-mail para continuar. Confira também o spam; use apenas o link mais recente.</div>':`<form id="authForm" data-mode="${mode}">${mode==='signup'?formRow('Como devemos chamar você?','name','','text','required maxlength="80"'):''}${formRow('E-mail','email','','email','required autocomplete="email"')}${mode!=='reset'?formRow('Senha','password','','password',mode==='signup'?'required minlength="10" autocomplete="new-password"':'required autocomplete="current-password"'):''}<div id="bvAuthCaptcha" hidden></div><button class="btn btn-block" type="submit">${mode==='signup'?'Criar minha conta':mode==='reset'?'Enviar instruções':'Entrar no aplicativo'}</button></form>`}<div class="auth-links">${mode!=='login'?`<button data-online-action="auth-mode" data-id="login">Já tenho uma conta</button>`:''}${mode!=='signup'&&mode!=='reset-sent'?`<button data-online-action="auth-mode" data-id="signup">Criar conta</button>`:''}${mode!=='reset'?`<button data-online-action="auth-mode" data-id="reset">Esqueci a senha</button>`:''}</div><div class="callout section"><a href="./assinaturas.html">Conheça os planos do BoniVerso</a> · Matrículas comerciais em preparação.</div></div></section></main>`;
    window.BV_CAPTCHA?.mount($('#bvAuthCaptcha'));
    window.BV_BOOT?.reveal();
  }
  async function fetchData(){
    const access=await db.rpc('bv_my_account_status_v1');if(access.error)throw access.error;accountStatus=access.data;
    if(!['active','restricted'].includes(accountStatus)){const e=Error('Acesso suspenso pelo administrador. Entre em contato com a equipe do BoniVerso.');e.code='BV_ACCOUNT_BLOCKED';throw e;}
    const one = async(q) => { const {data,error}=await q; if(error)throw error; return data||[]; };
    const [p,role,c,l,t,a,s,retries,pl,en,subs,pr] = await Promise.all([
      one(db.from('profiles').select('id,display_name,full_name,school_name,school_year,city,state,avatar_path').eq('id',user.id).maybeSingle()).then(x=>x||{display_name:'Estudante'}),
      db.rpc('current_staff_role').then(({data,error})=>{if(error)throw error;return data;}),
      one(db.from('courses').select('*').order('created_at',{ascending:false})),
      one(db.from('lessons').select('id,course_id,title,description,video_provider,video_reference,duration_seconds,position,published').order('position')),
      one(db.from('study_tasks').select('*').order('due_date')),
      one(db.from('assignments').select('*').order('due_at')),
      one(db.from('submissions').select('*').is('archived_at',null).order('submitted_at',{ascending:false})),
      one(db.rpc('bv_my_essay_retries')),
      one(db.from('plans').select('id,name,monthly_price_cents,tier,is_active').order('tier')),
      one(db.from('enrollments').select('course_id,valid_until').eq('user_id',user.id)),
      one(db.from('subscriptions').select('plan_id,status,valid_until').eq('user_id',user.id).eq('status','active')).catch(()=>[]),
      one(db.from('lesson_progress').select('lesson_id,completed_at').eq('user_id',user.id))
    ]);
    profile=p;avatarUrl=null;contact=null;contactError=false;
    const ownContact=await db.from('bv_contact_preferences').select('mobile').eq('user_id',user.id).maybeSingle();contactError=!!ownContact.error;contact=ownContact.data||null;
    if(profile?.avatar_path){
      const {data:avatarLink,error:avatarError}=await db.storage.from('boniverso-avatars').createSignedUrl(profile.avatar_path,3600);
      if(!avatarError)avatarUrl=avatarLink?.signedUrl||null;
    }
    staffRole=role||null; courses=c;lessons=l;tasks=t;assignments=a;submissions=s;essayRetries=retries;plans=pl;enrollments=en;subscriptions=subs;progress=pr;
  }
  async function redraw(){
    const mode=await db.rpc('bv_my_course_only');
    if(mode.error) throw mode.error;
    courseOnly=mode.data===true;
    courseOnlyWriting=courseOnly&&(await db.rpc('bv_my_course_only_writing_access')).data===true;
    courseOnlyQuestions=courseOnly&&(await db.rpc('bv_my_course_only_question_access')).data===true;
    document.documentElement.classList.toggle('bv-course-only-questions',courseOnlyQuestions);
    document.documentElement.classList.toggle('bv-course-only',courseOnly);
    const nav=courseOnly?limitedNav():staffRole?navStaff:navStudent;
    if(courseOnly&&!nav.some(([key,,,href])=>key===screen&&!href))screen='courses';
    window.BV_CAPTCHA?.dispose();
    $('#app').innerHTML=originalShell;
    $('.brand-caption').textContent='por RSB Educação';
    $('.demo-pill').innerHTML='<span class="pulse-dot"></span> Conta autenticada';
    $('.sidebar-note').textContent=accountStatus==='restricted'?'BONIVERSO · COMUNICAÇÃO RESTRITA':'BONIVERSO · CONECTADO';
    if(accountStatus==='restricted')$('.demo-pill').textContent='Comunicação restrita';
    $('.top-greeting').innerHTML='Olá, '+esc((profile?.display_name||'estudante').split(' ')[0])+' <span>✦</span>';
    if(avatarUrl){$('#topAvatar').innerHTML=`<img src="${esc(avatarUrl)}" alt="Foto do perfil" style="width:100%;height:100%;object-fit:cover;border-radius:50%"/>`;}
    else{$('#topAvatar').textContent=(profile?.display_name||'E')[0].toUpperCase();}
    $('.top-avatar').title='Meu perfil';
    $('#profileSwitch').innerHTML=`<div class="online-identity">${avatarUrl?`<img src="${esc(avatarUrl)}" alt="Foto do perfil" style="width:28px;height:28px;object-fit:cover;border-radius:50%"/>`:svg('profile')} <div><b>${esc(profile?.display_name||'Estudante')}</b><small>${staffRole?'Professor / equipe':'Estudante'}</small></div></div>`;
    $('#sideNav').innerHTML=nav.map(item=>renderNavItem(item,'nav-link')).join('');
    if(staffRole&&!courseOnly){const q=document.createElement('a');q.id='bvReviewTop';q.href='./redacoes-validacao.html';q.className='circle-button';q.style.cssText='position:relative;display:inline-flex;align-items:center;justify-content:center;text-decoration:none;color:inherit';q.title='Redações aguardando correção';q.setAttribute('aria-label',q.title);q.innerHTML=svg('pen',22)+'<span data-bv-correction-count style="position:absolute;right:-3px;top:-4px;min-width:18px;border-radius:12px;background:#d6b16f;color:#142643;font-size:11px;font-weight:800;text-align:center" hidden></span>';$('#notifications')?.before(q);}
    if(staffRole==='admin'){
      const a=document.createElement('a');
      a.id='bvStudentManagerNav';
      a.className='nav-link';
      a.href='./gestao-alunos.html?v=20261203-11';
      a.style.cssText='display:flex;align-items:center;text-decoration:none;gap:12px;min-height:44px';
      a.innerHTML=svg('profile')+'<span>Gestão de Alunos</span>';
      const ref=$('#sideNav').querySelector('button[data-id="admin"]');
      if(ref)ref.insertAdjacentElement('afterend',a);else $('#sideNav').append(a);
      const diag=document.createElement('a');diag.id='bvLaunchDiagnosticsNav';diag.href='./diagnostico.html?v=20261203-11';diag.className='nav-link';diag.style.cssText='display:flex;align-items:center;gap:12px;text-decoration:none';diag.innerHTML=svg('chart')+'<span>Diagnóstico e homologação</span>';$('#sideNav').append(diag);

    }
    $('#mobileBottom').innerHTML=nav.slice(0,5).map(item=>renderNavItem(item,'mobile-nav-link',true)).join('');
    $('#breadcrumb').textContent=viewNames[screen]||'Início';
    $('#thisYear').textContent=new Date().getFullYear();
    await renderPage();
    window.BV_BOOT?.reveal();
  }
  // Somente apresentação. As políticas do servidor continuam autorizando cada leitura.
  function hasEnrollmentOrPlan(c){
    if(!c?.published)return false;
    const now=Date.now();
    if(enrollments.some(e=>e.course_id===c.id&&(e.valid_until==null||Date.parse(e.valid_until)>now)))return true;
    if(courseOnly||c.visibility!=='catalog'||!['basic','plus','prime'].includes(c.required_plan))return false;
    return subscriptions.some(s=>s.status==='active'&&Date.parse(s.valid_until)>now&&
      (s.plan_id===c.required_plan||s.plan_id==='prime'));
  }
  function hasAccess(c){
    return Boolean(staffRole)||hasEnrollmentOrPlan(c)||
      (!courseOnly&&c.published&&c.visibility==='catalog'&&c.is_free===true);
  }
  function cards(list=courses){return list.map(c=>{const ls=lessons.filter(l=>l.course_id===c.id),done=ls.filter(l=>progress.some(p=>p.lesson_id===l.id)).length,accessible=hasAccess(c);return `<div class="course-card"><div class="course-art" style="--art1:#DEECFF;--art2:#9FC3FF;--art3:#2D69CA"><span class="art-corner">${esc(c.category)}</span><div class="art-symbol">${svg('book',42)}</div></div><div class="course-content"><small>${c.published?'PUBLICADO':'RASCUNHO'}</small><h3><button type="button" class="bv-title-link" data-online-action="course-title" data-id="${esc(c.id)}">${esc(c.title)} ›</button></h3><p>${esc(c.summary)}</p><div class="course-meta">${svg('play',15)} ${ls.length} aula(s)</div>${accessible&&ls.length?`<div class="progress-track" style="margin-top:10px"><div class="progress-fill" style="width:${Math.round(done/ls.length*100)}%"></div></div>`:''}<div class="course-footer"><span class="tag">${c.is_free?'Gratuito':brl(c.price_cents)}</span>${action(accessible?'Ver aulas':'Detalhes','course',c.id,'btn-sm')}</div></div></div>`;}).join('');}
  function retryState(id){
    const history=essayRetries.filter(row=>row.assignment_id===id);
    return {history, available:history.some(row=>row.available)};
  }
  function assignmentOpen(a){
    const retry=retryState(a.id);
    return a.published&&!a.archived_at&&
      (retry.history.length?retry.available:(!a.due_at||new Date(a.due_at)>new Date()));
  }
  function studentPlansShortcut(){
    if(courseOnly||staffRole)return '';
    return '<a class="bv-plans-home" href="./assinaturas.html"><svg aria-hidden="true" viewBox="0 0 24 24" width="26" height="26" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="2" y="4" width="20" height="16" rx="3"/><path d="M2 10h20M6 15h5"/></svg><span><strong>Assinaturas</strong><small>Compare os planos e veja os valores</small></span><b aria-hidden="true">›</b></a>';
  }
  function dashboard(){if(staffRole)return teacherHome();const mine=courses.filter(hasEnrollmentOrPlan);const pending=assignments.filter(a=>assignmentOpen(a)&&!submissions.some(x=>x.assignment_id===a.id&&x.user_id===user.id));return '<section class="hero"><div class="hero-copy"><div class="hero-eyebrow">BONIVERSO · PROF. RAFA BONI</div><h1>Meus estudos</h1><p>Acesse seus cursos e atividades.</p><button type="button" class="bv-teacher-intro" data-online-action="teacher-intro">Conheça o professor Rafael. <span>Clique aqui ›</span></button></div><img class="hero-portrait" src="rafa-boni-cutout.png" alt="Professor Rafael Bonifácio"/></section>'+studentPlansShortcut()+(pending.length?'<div class="panel section"><h2>Atividades disponíveis ('+pending.length+')</h2>'+pending.map(a=>'<div class="task-row"><div class="task-detail"><strong>'+esc(a.title)+'</strong>'+essayTheme(a)+'<small>'+esc(courses.find(c=>c.id===a.course_id)?.title||'Curso')+' · '+a.max_points+' pontos</small></div>'+action('Enviar redação','assignment',a.id,'btn-sm')+'</div>').join('')+'</div>':'')+'<div class="section-head"><h2>Meus cursos</h2>'+action('Explorar catálogo','nav','courses','btn-sm btn-outline')+'</div><div class="course-grid">'+(cards(mine)||empty('Nenhum curso matriculado','Explore o catálogo ou consulte o professor.'))+'</div>';}
  function courseList(){if(courseOnly)return `${pageTitle('courses','Meu curso','Acesse suas aulas e materiais.')}<div class="course-grid section">${cards()||empty('Nenhum curso disponível','Consulte o professor.')}</div>`;return `${pageTitle('courses','Explore seus cursos','As aulas pagas são liberadas somente após autorização segura de acesso.')}<div class="callout gold">As compras online não estão disponíveis nesta versão. Os cursos podem ser cadastrados pelo professor e liberados gratuitamente ou por autorização administrativa.</div><div class="course-grid section">${cards()||empty('Catálogo em preparação','Assim que o professor publicar os cursos, eles aparecerão aqui.')}</div>`;}
  function taskList(){return `${pageTitle('planner','Meu plano de estudos','Planejamento sincronizado com sua conta.')}<div class="two-cols"><div class="panel"><h2 class="section-title">Adicionar tarefa</h2><form id="newTask" class="section">${formRow('O que você vai estudar?','title','','text','required maxlength="150"')}${formRow('Data de conclusão','due_date','','date')}<button class="btn" type="submit">Adicionar ao plano</button></form></div><div class="panel"><h2 class="section-title">Minhas tarefas</h2><div class="section">${tasks.length?tasks.map(t=>`<div class="task-row"><input type="checkbox" aria-label="Concluir tarefa" data-online-action="toggle-task" data-id="${esc(t.id)}" ${t.completed?'checked':''}/><div class="task-detail"><strong>${esc(t.title)}</strong><small>${brDate(t.due_date)}</small></div><button class="mini-delete" data-online-action="delete-task" data-id="${esc(t.id)}" title="Excluir">✕</button></div>`).join(''):empty('Tudo organizado','Adicione a primeira tarefa ao seu plano.')}</div></div></div>`;}
  function essayPage(){if(!staffRole)return pageTitle('essays','Minhas redações','Acompanhe propostas, entregas e correções em um só lugar.')+essayOverview(assignments,submissions,courses,user.id,assignmentOpen,id=>retryState(id).available);const rows=assignments.map(a=>{const mine=submissions.find(x=>x.assignment_id===a.id&&x.user_id===user.id);return `<div class="task-row"><div class="stat-icon rose">${svg('pen')}</div><div class="task-detail"><strong><button type="button" class="bv-title-link" data-online-action="assignment" data-id="${esc(a.id)}">${esc(a.title)} ›</button></strong><small>${brDate(a.due_at)} · ${a.max_points} pontos ${mine?'· Enviada':''} ${staffRole?(a.published?'· Publicada':'· Rascunho'):''}</small></div>${staffRole?action(a.published?'Despublicar':'Publicar','publish-assignment',a.id,'btn-sm btn-outline'):''}${action('Abrir','assignment',a.id,'btn-sm')}</div>`;}).join('');return `${pageTitle('essays','Oficina de redação','Atividades, entregas, notas e devolutivas com registro na sua conta.')}<div class="panel"><h2 class="section-title">Propostas disponíveis</h2><div class="section">${rows||empty('Sem atividades','O professor ainda não publicou uma proposta.')}</div></div>${staffRole?`<div class="panel section"><h2 class="section-title">Publicar uma atividade</h2><form id="newAssignment">${formRow('Título','title','','text','required maxlength="150"')}<div class="form-field"><label>Curso</label><select name="course_id" required>${courses.map(c=>`<option value="${esc(c.id)}">${esc(c.title)}</option>`).join('')}</select></div><div class="form-field"><label>Orientações</label><textarea name="instructions" required maxlength="5000"></textarea></div>${formRow('Prazo','due_at','','datetime-local')}${formRow('Pontuação máxima','max_points','1000','number','min="1" max="1000" required')}<button class="btn" type="submit">Criar atividade (rascunho)</button></form></div>`:''}`;}
  function performance(){return pageTitle('performance','Meu desempenho','Acompanhe sua evolução e planeje o próximo passo.')+performanceOverview(assignments,submissions,courses,user.id)+'<div class="panel section"><h2 class="section-title">Atividades de estudo</h2><div class="stats-row">'+cardStat('Aulas finalizadas',progress.length,'check')+cardStat('Tarefas concluídas',tasks.filter(t=>t.completed).length,'calendar')+'</div></div>';}
  function planPage(){return `${pageTitle('plans','Assinaturas BoniVerso','Escolha seu próximo passo com o professor Rafael.')}<div class="panel section"><h2>Conheça nossos planos</h2><p>ENEM 2027, Redação Geral e Premium Top. Compare benefícios e valores na vitrine oficial do BoniVerso.</p><a class="btn" href="./assinaturas.html">Ver planos e assinaturas</a><p class="muted">Matrículas comerciais em preparação.</p></div>`;}
  function profilePage(){
    const years=['','EJA','6º ano EF','7º ano EF','8º ano EF','9º ano EF','1º ano EM','2º ano EM','3º ano EM','Concluído','Outra'];
    const ufs=['','AC','AL','AP','AM','BA','CE','DF','ES','GO','MA','MT','MS','MG','PA','PB','PR','PE','PI','RJ','RN','RS','RO','RR','SC','SP','SE','TO'];
    const yearOpts=years.map(y=>`<option value="${esc(y)}" ${profile?.school_year===y?'selected':''}>${y?esc(y):'Selecione (opcional)'}</option>`).join('');
    const ufOpts=ufs.map(y=>`<option value="${esc(y)}" ${profile?.state===y?'selected':''}>${y||'Selecione (opcional)'}</option>`).join('');
    const avatarPreview=avatarUrl?`<img src="${esc(avatarUrl)}" alt="Sua foto de perfil" style="width:108px;height:108px;object-fit:cover;border-radius:50%;border:3px solid #d9e5f6"/>`:`<div aria-label="Sem foto cadastrada" style="width:108px;height:108px;border-radius:50%;background:#edf2fb;display:flex;align-items:center;justify-content:center;color:#21375b">${svg('profile',58)}</div>`;
    return `${pageTitle('profile','Meu perfil','Personalize sua conta com uma foto e os dados necessários para suas atividades.')}<div class="two-cols">
    <div class="panel"><h2 class="section-title">Seu perfil de estudante</h2>
      <div style="display:flex;gap:16px;align-items:center;flex-wrap:wrap;margin:16px 0">${avatarPreview}<div><b>${esc(profile?.display_name||'Estudante')}</b><p class="muted">Sua foto fica em armazenamento privado.</p></div></div>
      <form id="avatarUpload" class="section"><div class="form-field"><label for="studentAvatar">Escolher foto (JPG, PNG ou WebP, até 2 MB)</label><input id="studentAvatar" type="file" name="avatar" accept="image/jpeg,image/png,image/webp,.jpg,.jpeg,.png,.webp" required /></div><button class="btn btn-outline" type="submit">Salvar foto</button></form>
      ${profile?.avatar_path?`<div class="section">${action('Remover minha foto','remove-avatar','','btn-sm btn-outline')}</div>`:''}
      <div class="callout section">Informações escolares opcionais. Evite fornecer CPF, endereço residencial ou outros dados que não sejam necessários. Sua foto não é pública.</div>
      <form id="profileUpdate" class="section">
        ${formRow('Nome exibido no aplicativo','display_name',profile?.display_name||'','text','required minlength="2" maxlength="80" autocomplete="nickname"')}
        ${formRow('Nome completo (opcional)','full_name',profile?.full_name||'','text','maxlength="100" autocomplete="name"')}
        ${formRow('Escola ou instituição (opcional)','school_name',profile?.school_name||'','text','maxlength="120"')}
        <div class="form-field"><label for="f_school_year">Ano / etapa escolar (opcional)</label><select name="school_year" id="f_school_year">${yearOpts}</select></div>
        ${formRow('Cidade (opcional)','city',profile?.city||'','text','maxlength="80"')}
        <div class="form-field"><label for="f_state">UF (opcional)</label><select name="state" id="f_state">${ufOpts}</select></div>
        <div class="form-field"><label>E-mail de acesso (não editável aqui)</label><input value="${esc(user.email)}" disabled autocomplete="off"/></div>
        <div class="form-field"><label for="bvProfileMobile">Celular cadastrado</label><input id="bvProfileMobile" type="tel" value="${esc(contactError?'Consulta indisponível':contactLabel(contact?.mobile))}" readonly autocomplete="off"/><small class="muted">Seu número é privado. Use a opção abaixo para cadastrar ou atualizar.</small><button type="button" class="btn btn-sm btn-outline" data-online-action="edit-contact">Cadastrar / atualizar celular</button></div>
        <button class="btn" type="submit">Salvar meus dados</button>
      </form>
      <p class="muted section">A escola informada no perfil não concede acesso automático a uma turma. As matrículas serão configuradas na Etapa 3.</p>
    </div>
    <div class="panel"><h2 class="section-title">Segurança da conta</h2><p><a class="btn btn-outline" href="./privacidade.html?v=29">Privacidade e meus dados ›</a></p><p class="muted">Altere sua senha com segurança ou solicite um link de recuperação por e-mail.</p>
      <form id="changePassword" class="section"><fieldset ${currentPasswordEnforced?'':'disabled'} style="border:0;margin:0;padding:0;min-width:0">${formRow('Senha atual','current_password','','password','required maxlength="128" autocomplete="current-password"')}${formRow('Nova senha','password','','password','required minlength="10" maxlength="128" autocomplete="new-password"')}${formRow('Confirmar nova senha','password_confirm','','password','required minlength="10" maxlength="128" autocomplete="new-password"')}<button class="btn" type="submit">Trocar minha senha</button></fieldset>${currentPasswordEnforced?'':'<p class="muted" role="status">A troca por senha atual está temporariamente indisponível até a configuração de segurança ser ativada. Utilize a recuperação por e-mail, se necessário.</p>'}</form>
      <div class="section"><p class="muted">Esqueceu a senha? Enviaremos um link para o e-mail cadastrado.</p><div id="bvProfileCaptcha" hidden></div>${action('Enviar link para recuperar acesso','send-password-recovery','','btn-outline')}</div>
      <div class="section">${action('Sair da conta','signout','','btn-outline')}</div>
      <div class="callout section">Nunca compartilhe sua senha. A recuperação acontece somente pelo e-mail de sua conta.</div>
    </div></div>`;
  }
  function roadmapPage(){
    if(!staffRole)return dashboard();
    const stages=[
      {name:'1 · Segurança e recuperação de acesso',status:'Disponível para teste',detail:'Trocar senha dentro do perfil, solicitar e-mail de recuperação e atualizar senha após acessar o link. Aguardando verificação real das duas contas.'},
      {name:'2 · Perfil do aluno',status:'Planejada',detail:'Foto, nome, dados essenciais, opções de privacidade e consentimento adequado para estudantes menores.'},
      {name:'3 · Turmas Jaó e Areião',status:'Planejada',detail:'Turmas gratuitas distintas; inscrição autorizada; propostas por gênero; IA sugere avaliações; Rafael valida notas; relatório por turma em CSV/PDF; arquivamento seguro.'},
      {name:'4 · Aparecida de Goiânia e aula ao vivo',status:'Urgente — 31/10/2026',detail:'Acesso exclusivo dos alunos pagantes, convites individuais sem senhas compartilhadas, link de transmissão interativa e plano de contingência para a aula de 31 de outubro.'},
      {name:'5 · Testar o envio em PDF',status:'Implementada; teste pendente',detail:'Aluno escolhe digitar ou anexar PDF; professor visualiza arquivo; IA pré-corrige; Rafael aprova e libera resultado.'}
    ];
    return `${pageTitle('roadmap','Etapas de desenvolvimento','Acompanhamento interno do Prof. Rafa Boni e da equipe BoniVerso.')}<div class="callout gold">Atenção: a turma de Aparecida precisa de uma solução de transmissão para sábado, 31/10/2026. O link da aula e a lista de alunos pagantes ainda deverão ser cadastrados.</div><div class="panel section"><h2 class="section-title">Plano de execução</h2><div class="section">${stages.map(s=>`<div class="task-row" style="align-items:flex-start"><span class="stat-icon blue">${svg('check')}</span><div class="task-detail"><strong>${esc(s.name)}</strong><small><b>${esc(s.status)}</b></small><p class="muted">${esc(s.detail)}</p></div></div>`).join('')}</div></div>`;
  }
  function teacherHome(){return `${pageTitle('admin','Painel do Prof. Rafa Boni','Gestão segura de cursos e acompanhamento dos alunos.')}<div class="stats-row">${cardStat('Cursos criados',courses.length,'book')}${cardStat('Aulas cadastradas',lessons.length,'play')}${cardStat('Atividades',assignments.length,'calendar')}${cardStat('Redações pendentes',submissions.filter(x=>x.status==='submitted').length,'pen')}</div><div class="panel section"><h2 class="section-title">Atalhos de gestão</h2><div class="section" style="display:flex;flex-wrap:wrap;gap:10px">${staffRole==='admin'?'<a class="btn" href="./gestao-alunos.html?v=20261203-11">Gestão de alunos</a><a class="btn btn-outline" href="./central-comunicacao.html">Central de Comunicação</a><a class="btn btn-outline" href="./diagnostico.html?v=20261203-11">Diagnóstico e homologação</a>':''}<a class="btn btn-outline" href="./turmas.html?v=20261203-4">Turmas e matrículas</a><a class="btn" href="./redacoes-validacao.html">Validações pendentes</a><a class="btn btn-outline" href="./gestao-redacoes.html">Redações e propostas</a><a class="btn btn-outline" href="./painel-aprendizagem.html">Materiais e progresso</a><a class="btn btn-outline" href="./live-central.html">Aulas ao vivo</a><a class="btn btn-outline" href="./diario-classe.html">Diário de Classe</a><a class="btn btn-outline" href="./biblioteca-live.html">Gravações</a></div></div><div class="two-cols"><div class="panel"><h2 class="section-title">Cursos e aulas</h2><p class="muted">Cadastre e publique conteúdos para o catálogo.</p><div class="section">${action('Administrar cursos','nav','editor')}</div></div><div class="panel"><h2 class="section-title">Correção de redações</h2><p class="muted">Avalie textos enviados pelos alunos e registre feedback.</p><div class="section">${action('Relatórios de entregas','nav','corrections')}</div></div></div>`;}
  function editorPage(){return `${pageTitle('editor','Editor de cursos','Somente professores autorizados conseguem editar o catálogo.')}<div class="two-cols"><div class="panel"><h2 class="section-title">Novo curso</h2><form id="newCourse" class="section">${formRow('Nome do curso','title','','text','required maxlength="140"')}${formRow('Categoria','category','Redação','text','required maxlength="60"')}<div class="form-field"><label>Descrição</label><textarea name="summary" maxlength="500" required></textarea></div>${formRow('Preço sugerido em R$','price','','number','min="0" step="0.01" required')}<div class="form-field"><label>Regras</label><label><input type="checkbox" name="is_free"/> Curso gratuito</label><label><input type="checkbox" name="published"/> Publicar no catálogo</label></div><button class="btn" type="submit">Criar curso</button></form></div><div class="panel"><h2 class="section-title">Cursos cadastrados</h2><div class="section">${courses.map(c=>`<div class="task-row"><div class="task-detail"><strong><button type="button" class="bv-title-link" data-online-action="course-title" data-id="${esc(c.id)}">${esc(c.title)} ›</button></strong><small>${c.published?'Publicado':'Rascunho'} · ${c.is_free?'Gratuito':brl(c.price_cents)}</small></div>${action('Aulas','course',c.id,'btn-sm')}</div>`).join('')||empty('Sem cursos','Cadastre o primeiro curso.')}</div></div></div>`;}
  function correctionsPage(){const pending=submissions.filter(s=>s.status==='submitted');return `${pageTitle('corrections','Corrigir redações','Correções que serão disponibilizadas individualmente aos estudantes.')}<div class="panel"><h2 class="section-title">Entregas aguardando correção</h2><div class="section">${pending.map(s=>`<div class="submission-card"><h3>Redação enviada em ${brDate(s.submitted_at)}</h3><p>${esc(s.body.slice(0,260))}…</p><div style="margin-top:12px">${action('Ler e corrigir','review',s.id,'btn-sm')}</div></div>`).join('')||empty('Nada pendente','Novas redações aparecerão quando forem enviadas.')}</div></div>`;}
  async function renderPage(){const pages={home:dashboard,courses:courseList,planner:taskList,essays:essayPage,performance,plans:planPage,profile:profilePage,admin:teacherHome,editor:editorPage,corrections:correctionsPage,roadmap:roadmapPage};if(!staffRole && ['admin','editor','corrections','roadmap'].includes(screen))screen='home';$('#view').innerHTML=(pages[screen]||dashboard)();if(screen==='essays'&&!staffRole)bindEssayFilters($('#view'));window.BV_CAPTCHA?.mount($('#bvProfileCaptcha'));}
  function modal(html){const dialog=$('#dialog');dialog.classList.toggle('bv-essay-send',html.includes('id="sendEssay"'));$('#dialogContents').innerHTML=`<div class="dialog-inner">${html}<div class="dialog-actions">${action('Fechar','close','','btn-outline')}</div></div>`;dialog.showModal();}
  function close(){const d=$('#dialog');if(d?.open)d.close();}
  function courseEssaySection(c,accessible){if(!accessible||(courseOnly&&(!courseOnlyWriting||!assignments.some(a=>a.course_id===c.id))))return '';const rows=assignments.filter(a=>a.course_id===c.id&&(staffRole||a.published&&!a.archived_at)).map(a=>{const mine=submissions.find(x=>x.assignment_id===a.id&&x.user_id===user.id);return '<div class="task-row"><div class="task-detail"><strong>'+esc(a.title)+'</strong>'+essayTheme(a)+'<small>'+a.max_points+' pontos · '+(mine?(mine.status==='graded'?'Corrigida':'Enviada'):retryState(a.id).available?'Novo envio autorizado':assignmentOpen(a)?'Disponível':'Envio encerrado')+'</small></div>'+action(mine?'Ver entrega':assignmentOpen(a)?'Enviar redação':'Abrir proposta','assignment',a.id,'btn-sm')+'</div>'}).join('');return '<details class="panel section" open><summary style="font-weight:700;cursor:pointer">Redações e entregas</summary><div class="section">'+(rows||empty('Sem redações','As propostas publicadas aparecerão aqui.'))+'</div></details>';}
  async function openCourse(id){const c=courses.find(c=>c.id===id);if(!c)return;const accessible=hasAccess(c);const rows=accessible?lessons.filter(l=>l.course_id===c.id).map(l=>`<div class="lesson-row"><div class="lesson-icon">${svg('play')}</div><div><strong><button type="button" class="bv-title-link" data-online-action="lesson" data-id="${esc(l.id)}">${esc(l.title)} ›</button></strong><small>${progress.some(p=>p.lesson_id===l.id)?'✓ Concluída':'Não concluída'}</small></div>${action('Abrir aula','lesson',l.id,'btn-sm')}</div>`).join(''):'';
    modal(`<h2>${esc(c.title)}</h2><p class="muted">${esc(c.summary)}</p><div class="section">${accessible?(rows||empty('Aulas em preparação','O professor ainda não cadastrou as aulas.')):`<div class="callout gold">${svg('lock')} Conteúdo reservado. A compra e o acesso por assinatura estarão disponíveis depois da integração do sistema de pagamentos.</div>`}</div>${courseEssaySection(c,accessible)}${staffRole?`<hr/><h3>Adicionar aula</h3><form id="newLesson" data-course="${esc(c.id)}">${formRow('Título','title','','text','required maxlength="140"')}${formRow('Descrição','description','','text','maxlength="300"')}<label class="form-field"><span class="muted">Link de vídeo (somente conteúdos públicos gratuitos; NÃO utilizar links privados pagos)</span><input name="video_reference" type="url" placeholder="https://..."/></label><label><input type="checkbox" name="published"/> Publicar aula</label><button class="btn section" type="submit">Salvar aula</button></form>`:''}`);
  }
  async function openSubmittedPdf(id){
    const s=submissions.find(x=>x.id===id);if(!s?.attachment_path)return;
    if(!staffRole && s.user_id!==user.id)return toast('Acesso negado ao anexo.');
    location.href='./redacao-devolutiva.html?redacao='+encodeURIComponent(id);
  }
  async function openLesson(id){const l=lessons.find(x=>x.id===id);if(!l)return;const course=courses.find(c=>c.id===l.course_id);if(!course||!hasAccess(course))return toast('Seu plano não libera esta aula.');const link=course.is_free&&/^https:\/\/(www\.)?(youtube\.com|youtu\.be|vimeo\.com)\//i.test(l.video_reference||'')?`<a class="btn btn-outline" href="${esc(l.video_reference)}" rel="noopener noreferrer" target="_blank">Assistir à videoaula pública</a>`:'<div class="callout gold">Videoaulas protegidas serão integradas em uma etapa posterior.</div>';modal(`<h2>${esc(l.title)}</h2><p class="muted">${esc(l.description||'')}</p><div class="section">${link}</div><div class="section">${action(progress.some(x=>x.lesson_id===id)?'Marcar como não concluída':'Marcar como concluída','complete-lesson',id)}</div>`);}
  async function openAssignment(id){
    const a=assignments.find(x=>x.id===id);if(!a)return;
    const mine=submissions.find(s=>s.user_id===user.id&&s.assignment_id===id);
    const retry=retryState(id);
    const history=retry.history.length
      ? '<details class="panel section"><summary>Entregas anteriores</summary>'+retry.history.map((row,i)=>
        '<p><a href="./redacao-devolutiva.html?redacao='+encodeURIComponent(row.previous_submission_id)+
        '">Ver entrega anterior '+(retry.history.length-i)+'</a> · <a href="./recibo.html?entrega='+
        encodeURIComponent(row.previous_submission_id)+'">Comprovante</a></p>'
      ).join('')+'</details>' : '';
    const retryNotice=retry.available
      ? '<p class="callout section" role="status">Uma nova tentativa foi autorizada para sua conta.</p>' : '';
    const already=mine?`<div class="panel section" style="overflow-wrap:anywhere"><strong>${mine.status==='graded'?'Redação corrigida':'Enviada com sucesso'}</strong>
      ${mine.attachment_path?`<p class="muted">PDF enviado: ${esc(mine.attachment_name||'redacao.pdf')}</p>`:`<details><summary>Ver texto enviado</summary><p style="white-space:pre-wrap">${esc(mine.body)}</p></details>`}
      ${mine.status==='graded'?`<p style="font-size:1.35em;margin:12px 0"><b>${esc(finalEssayScore(mine,a.max_points))}</b></p><p class="muted">Devolutiva pedagógica publicada pelo professor. Consulte os comentários por competência e baixe os arquivos.</p><a class="btn" href="./redacao-devolutiva.html?redacao=${esc(mine.id)}">Ver correção e baixar PDF</a>`:mine.attachment_path?`<a class="btn btn-outline" href="./redacao-devolutiva.html?redacao=${esc(mine.id)}">Baixar meu PDF</a>`:''}</div>`:''; 
    const send=`<form id="sendEssay" data-assignment="${esc(id)}">
      <fieldset class="essay-mode-choices" style="border:1px solid #DDE6F4;border-radius:12px;padding:15px;margin:14px 0">
        <legend style="font-weight:700;padding:0 5px">Como deseja enviar a redação?</legend>
        <label style="display:inline-flex;gap:8px;margin-right:20px;align-items:center"><input type="radio" name="essay_mode" value="text" checked/> Escrever aqui</label>
        <label style="display:inline-flex;gap:8px;align-items:center"><input type="radio" name="essay_mode" value="pdf"/> Anexar PDF</label>
      </fieldset>
      <div class="essay-entry-text form-field"><label for="essayBody">Sua redação</label><textarea id="essayBody" name="body" required minlength="100" maxlength="20000" rows="12" placeholder="Digite sua redação aqui..."></textarea></div>
      <div class="essay-entry-pdf form-field" hidden style="display:none"><label for="essayPdf">Escolha um PDF com sua redação</label><input id="essayPdf" name="essay_pdf" disabled type="file" accept=".pdf,application/pdf"/><small>PDF de até 5 MB. Evite incluir dados pessoais. A Luna fará a pré-correção automática, sujeita à revisão do professor.</small><p id="essayPdfInfo" aria-live="polite" class="muted">Selecione um PDF para pré-visualizar.</p><a id="essayPdfPreview" class="btn btn-outline btn-sm" target="_blank" rel="noopener noreferrer" hidden style="display:none">Pré-visualizar PDF selecionado</a><small>Confira todas as páginas antes de enviar. Para trocar o arquivo, escolha outro PDF.</small></div><div class="callout gold section" role="note"><strong>Atenção: envio definitivo.</strong> Depois de confirmar o envio, não será possível editar a redação, substituir ou remover o PDF. Confira o conteúdo antes de prosseguir.</div><label style="display:flex;align-items:flex-start;gap:8px;margin:12px 0"><input type="checkbox" id="essayFinalConfirm" required/> Conferi minha redação e estou ciente de que o envio é definitivo.</label>
      <div class="bv-essay-submit"><p id="essaySendStatus" role="status" aria-live="polite"></p><button class="btn" type="submit">Confirmar envio definitivo</button></div>
    </form>`;
    modal(`<h2>${esc(a.title)}</h2><p class="muted">${esc(a.instructions)}</p><div class="callout section">Prazo: ${brDate(a.due_at)} · Nota máxima: ${a.max_points}</div>${retryNotice}${mine?already:assignmentOpen(a)?send:'<div class="callout warn section">Envio encerrado.</div>'}${history}`);
  }
  function openReview(id){const s=submissions.find(x=>x.id===id);if(!s||!staffRole)return;const a=assignments.find(x=>x.id===s.assignment_id);if(a?.max_points===10){location.href='./gestao-redacoes.html';return;}modal(`<h2>Correção de redação</h2>${s.attachment_path?`<p>📄 Redação enviada como PDF: ${esc(s.attachment_name||'redacao.pdf')}</p>${action('Abrir PDF original','view-essay-pdf',s.id,'btn-sm btn-outline')}`:`<p style="white-space:pre-wrap;line-height:1.7">${esc(s.body)}</p>`}<form id="gradeEssay" data-submission="${esc(id)}" class="section">${formRow('Nota (0–1000)','score','0','number','min="0" max="1000" required')}<div class="form-field"><label>Devolutiva para o aluno</label><textarea name="feedback" required maxlength="5000"></textarea></div><button class="btn" type="submit">Enviar correção</button></form>`);}
  let deepAssignmentUsed=false;
  async function refresh(next){await fetchData();screen=next||screen;await redraw();if(!deepAssignmentUsed&&screen==='essays'){const q=new URLSearchParams(location.search);const id=q.get('redacao')||q.get('atividade');if(id){deepAssignmentUsed=true;if(assignments.some(a=>a.id===id)){const button=[...document.querySelectorAll('button[data-online-action="assignment"]')].find(b=>b.dataset.id===id);if(button)button.click();else openAssignment(id);}else toast('Esta proposta não está disponível para sua conta.');}}if(!deepAssignmentUsed&&screen==='courses'){const q=new URLSearchParams(location.search),lesson=q.get('aula'),course=q.get('curso');if(lesson||course){deepAssignmentUsed=true;if(lesson&&lessons.some(l=>l.id===lesson)){await openLesson(lesson);}else if(course&&courses.some(c=>c.id===course)){const button=[...document.querySelectorAll('button[data-online-action="course"]')].find(b=>b.dataset.id===course);if(button)button.click();else await openCourse(course);}else toast('Este conteúdo não está disponível para sua conta.');}}}
  function entryScreen(){const q=new URLSearchParams(location.search);if(q.has('redacao')||q.has('atividade'))return 'essays';if(q.has('curso')||q.has('aula'))return 'courses';const p=q.get('pagina');return ({redacoes:'essays',cursos:'courses',desempenho:'performance',planejamento:'planner',perfil:'profile',admin:'admin',correcoes:'corrections',editor:'editor'})[p]||null;}
  function captchaOptions(host){if((window.BONIVERSO_CONFIG?.turnstileRequired===true||new URLSearchParams(location.search).get('captcha')==='1')&&!window.BV_CAPTCHA)throw Error('Atualize o aplicativo.');return window.BV_CAPTCHA?.options(host)||{};}
  function setBusy(form,busy){const b=form?.querySelector('button[type="submit"]');if(b)b.disabled=busy;}
  document.addEventListener('click', async ev=>{
    const button=ev.target.closest('[data-online-action]');if(!button)return;
    const act=button.dataset.onlineAction,id=button.dataset.id;
    try{
      if(act==='auth-mode'){if(id==='reset'){window.location.assign(location.pathname+'?recuperar=1'+(new URLSearchParams(location.search).get('captcha')==='1'?'&captcha=1':''));return;}if(new URLSearchParams(location.search).has('recuperar'))history.replaceState(null,'',location.pathname);return showAuth(id);}
      if(act==='nav'){if(id==='plans'&&!courseOnly){location.assign(new URL('./assinaturas.html',location.href).href);return;}screen=id;await redraw();window.scrollTo(0,0);return;}
      if(act==='teacher-intro'){modal(`<section class="bv-teacher-bio"><div class="bv-teacher-banner"><div><small>RSB EDUCAÇÃO · BONIVERSO</small><h2>Professor Rafael Bonifácio</h2><p>Formação acadêmica e experiência em produção textual</p></div><img src="./rafa-boni-cutout.png" alt="Professor Rafael Bonifácio"></div><div class="bv-teacher-credentials"><span>Graduado em Letras</span><span>Graduado em Sociologia</span><span>Mestre em Letras — Literatura e Crítica Literária · PUC Goiás</span></div><p>Rafael Souza Bonifácio é professor graduado em Letras e Sociologia, mestre em Letras, na área de Literatura e Crítica Literária, pela Pontifícia Universidade Católica de Goiás (PUC Goiás). Possui vasta experiência no ensino de produção textual e na correção de redações relacionadas ao Exame Nacional do Ensino Médio (ENEM).</p><p>Sua proposta pedagógica valoriza o desenvolvimento da autoria, a organização das ideias, a construção de argumentos consistentes e o aprimoramento da escrita. No BoniVerso, os estudantes encontram orientação para compreender os critérios de avaliação e desenvolver sua produção textual com segurança e autonomia.</p><div class="bv-teacher-links"><a class="btn" href="https://lattes.cnpq.br/0758435069275999" target="_blank" rel="noopener noreferrer">Consultar Currículo Lattes · CNPq ↗</a><a class="btn btn-outline" href="https://vestibular.brasilescola.uol.com.br/enem/redacao-do-enem-2024-professor-explica-como-fazer-proposta-de-intervencao/356627.html" target="_blank" rel="noopener noreferrer">Ler entrevista sobre redação do ENEM ↗</a></div></section>`);return;}
      if(act==='close')return close();
      if(act==='signout'){const {error}=await db.auth.signOut();if(error)throw error;return;}
      if(act==='remove-avatar'){
        if(!profile?.avatar_path)return;
        if(!confirm('Remover sua foto do perfil?'))return;
        const oldPath=profile.avatar_path;
        const {error}=await db.from('profiles').update({avatar_path:null}).eq('id',user.id);
        if(error)throw error;
        await db.storage.from('boniverso-avatars').remove([oldPath]);
        await refresh('profile');toast('Foto removida do perfil.');return;
      }
      if(act==='edit-contact'){window.dispatchEvent(new Event('bv-open-contact'));return;}
      if(act==='send-password-recovery'){if(!user?.email)throw Error('E-mail não encontrado.');if(button.disabled)return;const host=$('#bvProfileCaptcha');button.disabled=true;try{const {error}=await db.auth.resetPasswordForEmail(user.email,{redirectTo:new URL('./redefinir-senha.html',location.href).href,...captchaOptions(host)});if(error)throw error;toast('Se o e-mail estiver habilitado, enviaremos um link para recuperar sua senha. Confira também o spam.');}finally{window.BV_CAPTCHA?.reset(host);button.disabled=false;}return;}
      if(act==='course-title'){const target=[...document.querySelectorAll('#view button[data-online-action="course"]')].find(b=>b.dataset.id===id);if(target)target.click();else await openCourse(id);return;}
      if(act==='course')return openCourse(id);
      if(act==='publish-assignment'&&staffRole){const a=assignments.find(x=>x.id===id);if(!a)return;const {error}=await db.from('assignments').update({published:!a.published}).eq('id',id);if(error)throw error;await refresh();return;}
      if(act==='lesson')return openLesson(id);
      if(act==='assignment')return openAssignment(id);
      if(act==='view-essay-pdf')return await openSubmittedPdf(id);
      if(act==='review')return openReview(id);
      if(act==='toggle-task'){const t=tasks.find(x=>x.id===id);if(!t)return;const {error}=await db.from('study_tasks').update({completed:!t.completed}).eq('id',id).eq('user_id',user.id);if(error)throw error;await refresh();return;}
      if(act==='delete-task'){if(!confirm('Excluir esta tarefa?'))return;const {error}=await db.from('study_tasks').delete().eq('id',id).eq('user_id',user.id);if(error)throw error;await refresh();return;}
      if(act==='complete-lesson'){const exists=progress.some(x=>x.lesson_id===id);const q=exists?db.from('lesson_progress').delete().eq('lesson_id',id).eq('user_id',user.id):db.from('lesson_progress').insert({lesson_id:id,user_id:user.id});const {error}=await q;if(error)throw error;close();await refresh();return;}
    }catch(err){toast(errorLabel(err));}
  });
  const essayStyle=document.createElement('style');
  essayStyle.textContent=`
  #dialog.bv-essay-send{position:fixed;inset:0;margin:auto;box-sizing:border-box;max-height:88vh;max-height:calc(100dvh - 32px - env(safe-area-inset-top,0px) - env(safe-area-inset-bottom,0px));overflow:auto;overscroll-behavior:contain;scroll-padding-bottom:90px;-webkit-overflow-scrolling:touch}
  #dialog.bv-essay-send .dialog-inner{overflow-wrap:anywhere;padding:clamp(14px,4vw,26px)}
  #sendEssay fieldset,#sendEssay input,#sendEssay .form-field{min-width:0;max-width:100%;box-sizing:border-box}
  #sendEssay input[type=checkbox],#sendEssay input[type=radio]{width:20px;height:20px;flex:none;accent-color:#2358a5}
  #sendEssay .bv-essay-submit{position:sticky;bottom:0;z-index:2;background:white;border-top:1px solid #dbe5f1;padding:10px 0 calc(10px + env(safe-area-inset-bottom,0px))}
  #sendEssay .bv-essay-submit button,#essayPdfPreview{width:100%;min-height:48px;white-space:normal;justify-content:center;text-align:center;touch-action:manipulation}
  #essaySendStatus{margin:0 0 8px;color:#234e88;font-size:14px;line-height:1.35;overflow-wrap:anywhere}
  #essaySendStatus:empty{display:none}
  #essaySendStatus[data-error=true]{color:#9b2828}
  #sendEssay #essayPdfInfo{overflow-wrap:anywhere;color:#445a76}
  #sendEssay .essay-entry-pdf small{font-size:14px;line-height:1.4}
  @media(max-height:420px){#sendEssay .bv-essay-submit{position:static}}
  `;
  document.head.append(essayStyle);
  function essayMessage(form,message,error=false){
    const box=form.querySelector('#essaySendStatus');
    box.dataset.error=String(error);box.textContent=message;
    if(message&&form.isConnected)box.parentElement.scrollIntoView({block:'nearest'});
  }
  function essayPathId(){
    if(globalThis.crypto?.randomUUID)return crypto.randomUUID();
    const bytes=crypto.getRandomValues(new Uint8Array(16));
    bytes[6]=(bytes[6]&15)|64;bytes[8]=(bytes[8]&63)|128;
    return Array.from(bytes,(b,i)=>([4,6,8,10].includes(i)?'-':'')+b.toString(16).padStart(2,'0')).join('');
  }
  function essayFailure(err){
    const msg=String(err?.message||'');
    if(err?.code==='23505'||/duplicate key/i.test(msg))return 'Já existe uma entrega. Confira o envio em Minhas redações.';
    if(/row.level security|permission denied|unauthorized|jwt|forbidden/i.test(msg))return 'Envio sem autorização. Confira a sessão, a matrícula e o prazo desta proposta.';
    if(/fetch|network|timeout|connection|load failed/i.test(msg))return 'Conexão interrompida. Confira se a entrega aparece em Minhas redações antes de tentar novamente.';
    return errorLabel(err);
  }
  let essayPreviewUrl=null;
  function releaseEssayPreview(){if(essayPreviewUrl){URL.revokeObjectURL(essayPreviewUrl);essayPreviewUrl=null}}
  $('#dialog')?.addEventListener('close',releaseEssayPreview);
  const essayDialogContents=$('#dialogContents');
  if(essayDialogContents)new MutationObserver(()=>{if(!essayDialogContents.querySelector('#sendEssay'))releaseEssayPreview()}).observe(essayDialogContents,{childList:true,subtree:true});
  document.addEventListener('input',ev=>{if(ev.target.matches('#sendEssay textarea[name="body"]')){const ack=ev.target.form?.querySelector('#essayFinalConfirm');if(ack)ack.checked=false}});
  document.addEventListener('change',ev=>{
    if(ev.target.matches('#sendEssay input')){
      essayMessage(ev.target.form,'');
      if(ev.target.id==='essayFinalConfirm'&&ev.target.checked){
        const form=ev.target.form;
        requestAnimationFrame(()=>{if(form.isConnected)form.querySelector('.bv-essay-submit').scrollIntoView({block:'nearest'})});
      }
    }
    if(ev.target.matches('#sendEssay input[name="essay_pdf"]')){
      const form=ev.target.closest('#sendEssay'),file=ev.target.files?.[0],preview=form.querySelector('#essayPdfPreview'),info=form.querySelector('#essayPdfInfo');
      releaseEssayPreview();form.querySelector('#essayFinalConfirm').checked=false;
      preview.hidden=true;preview.style.display='none';preview.removeAttribute('href');
      if(!file){info.textContent='Selecione um PDF para pré-visualizar.';return}
      if(!/\.pdf$/i.test(file.name)||file.size<30||file.size>5*1024*1024){info.textContent='Escolha um PDF válido de até 5 MB.';ev.target.value='';return}
      essayPreviewUrl=URL.createObjectURL(new Blob([file],{type:'application/pdf'}));preview.href=essayPreviewUrl;preview.hidden=false;preview.style.display='inline-flex';
      info.textContent=file.name+' · '+(file.size/1024/1024).toLocaleString('pt-BR',{maximumFractionDigits:2})+' MB · ainda não enviado';
      return;
    }
    if(!ev.target.matches('#sendEssay input[name="essay_mode"]'))return;
    const form=ev.target.closest('#sendEssay');
    const isPdf=form.querySelector('input[name="essay_mode"]:checked')?.value==='pdf';
    const textBox=form.querySelector('.essay-entry-text'),pdfBox=form.querySelector('.essay-entry-pdf');
    textBox.hidden=isPdf;textBox.style.display=isPdf?'none':'';
    pdfBox.hidden=!isPdf;pdfBox.style.display=isPdf?'':'none';
    form.querySelector('#essayFinalConfirm').checked=false;
    form.querySelector('textarea[name="body"]').disabled=isPdf;
    form.querySelector('textarea[name="body"]').required=!isPdf;
    form.querySelector('input[name="essay_pdf"]').disabled=!isPdf;
    form.querySelector('input[name="essay_pdf"]').required=isPdf;
  });
  document.addEventListener('submit',async ev=>{
    const f=ev.target;if(!['authForm','newTask','newCourse','newLesson','newAssignment','sendEssay','gradeEssay','profileUpdate','changePassword','avatarUpload'].includes(f.id))return;
    ev.preventDefault();
    if(f.id==='sendEssay'&&f.dataset.sending)return;
    const d=Object.fromEntries(new FormData(f));
    setBusy(f,true);
    if(f.id==='sendEssay'){
      f.dataset.sending='true';
      f.querySelectorAll('input,textarea').forEach(el=>{if(!el.disabled){el.dataset.wasActive='1';el.disabled=true}});
      f.querySelector('button[type="submit"]').textContent='Enviando…';
      essayMessage(f,'Aguarde a confirmação do envio.');
    }
    try{
      let result;
      switch(f.id){
        case 'authForm':{
          const mode=f.dataset.mode;recoveryPending=false;const captcha=captchaOptions(f.querySelector('#bvAuthCaptcha'));
          if(mode==='signup'){result=await db.auth.signUp({email:d.email,password:d.password,options:{emailRedirectTo:new URL('./confirmar-email.html',location.href).href,data:{display_name:d.name},...captcha}});if(result.error)throw result.error;showAuth('login','Cadastro recebido! Confirme seu e-mail se a confirmação estiver habilitada.');return;}
          if(mode==='reset'){result=await db.auth.resetPasswordForEmail(String(d.email).trim(),{redirectTo:new URL('./redefinir-senha.html',location.href).href,...captcha});if(result.error)throw result.error;if(new URLSearchParams(location.search).has('recuperar'))history.replaceState(null,'',location.pathname);showAuth('reset-sent','Se existir uma conta com esse e-mail, você receberá um link para definir uma nova senha. Confira também a pasta de spam.');return;}
          result=await db.auth.signInWithPassword({email:d.email,password:d.password,options:captcha});if(result.error)throw result.error;return;}
        case 'changePassword':{
          const password=String(d.password||''), confirmPassword=String(d.password_confirm||'');
          if(password.length<10||password.length>128)throw Error('A nova senha deve ter de 10 a 128 caracteres.');
          if(password!==confirmPassword)throw Error('A confirmação não corresponde à nova senha.');
          const isRecovery=recovery===true;
          if(!isRecovery&&!currentPasswordEnforced)throw Error('Troca por senha atual indisponível. Utilize a recuperação por e-mail.');
          const current=String(d.current_password||'');
          if(!isRecovery&&!current)throw Error('Informe a senha atual.');
          if(!isRecovery&&current===password)throw Error('Escolha uma nova senha diferente da atual.');
          passwordBusy=true;
          const {error}=await db.auth.updateUser(isRecovery?{password}:{password,current_password:current});
          if(error){if(error.code==='current_password_mismatch'||error.code==='current_password_required')throw Error('Senha atual incorreta. Nenhuma alteração foi realizada.');throw error;}
          recovery=false;recoveryPending=false;
          const signedOut=await db.auth.signOut({scope:'local'});
          if(signedOut.error)throw signedOut.error;
          showAuth('login','Senha atualizada. Entre novamente com sua nova senha.');
          return;
        }
        case 'profileUpdate':{
          const display_name=String(d.display_name||'').trim();
          const full_name=String(d.full_name||'').trim()||null;
          const school_name=String(d.school_name||'').trim()||null;
          const school_year=String(d.school_year||'')||null;
          const city=String(d.city||'').trim()||null;
          const state=String(d.state||'')||null;
          if(display_name.length<2||display_name.length>80)throw Error('O nome exibido deve ter entre 2 e 80 caracteres.');
          if(full_name && (full_name.length<2||full_name.length>100))throw Error('Nome completo inválido.');
          result=await db.from('profiles').update({display_name,full_name,school_name,school_year,city,state}).eq('id',user.id);
          break;
        }
        case 'avatarUpload':{
          const file=f.querySelector('input[name="avatar"]')?.files?.[0];
          if(!file)throw Error('Selecione uma foto.');
          if(file.size<50||file.size>2*1024*1024)throw Error('A foto deve ter até 2 MB.');
          const exts={'image/jpeg':'jpg','image/png':'png','image/webp':'webp'};
          const ext=exts[file.type];
          if(!ext)throw Error('Escolha uma imagem JPG, PNG ou WebP.');
          const firstBytes=new Uint8Array(await file.slice(0,12).arrayBuffer());
          const signature=Array.from(firstBytes).map(x=>x.toString(16).padStart(2,'0')).join('');
          const isJpeg=signature.startsWith('ffd8ff');
          const isPng=signature.startsWith('89504e470d0a1a0a');
          const isWebp=String.fromCharCode(...firstBytes.slice(0,4))==='RIFF' && String.fromCharCode(...firstBytes.slice(8,12))==='WEBP';
          if(!(ext==='jpg'&&isJpeg||ext==='png'&&isPng||ext==='webp'&&isWebp))throw Error('Formato de imagem inválido.');
          const path=`${user.id}/${crypto.randomUUID()}.${ext}`;
          const prev=profile?.avatar_path||null;
          const {error:uploadError}=await db.storage.from('boniverso-avatars').upload(path,file,{contentType:file.type,upsert:false,cacheControl:'0'});
          if(uploadError)throw uploadError;
          const {error:updateError}=await db.from('profiles').update({avatar_path:path}).eq('id',user.id);
          if(updateError){await db.storage.from('boniverso-avatars').remove([path]);throw updateError;}
          if(prev)await db.storage.from('boniverso-avatars').remove([prev]);
          await refresh('profile');toast('Foto atualizada com segurança.');return;
        }
        case 'newTask':result=await db.from('study_tasks').insert({user_id:user.id,title:String(d.title).trim().slice(0,150),due_date:d.due_date||null});break;
        case 'newCourse':if(!staffRole)throw Error('Somente o professor pode cadastrar cursos.');result=await db.from('courses').insert({title:String(d.title).trim().slice(0,140),category:String(d.category).trim().slice(0,60),summary:String(d.summary).trim().slice(0,500),price_cents:Math.round(Number(d.price)*100),published:!!d.published,is_free:!!d.is_free});break;
        case 'newLesson':if(!staffRole)throw Error('Somente o professor pode cadastrar aulas.');result=await db.from('lessons').insert({course_id:f.dataset.course,title:String(d.title).trim().slice(0,140),description:String(d.description||'').trim().slice(0,300),published:!!d.published,video_provider:d.video_reference?'public_link':null,video_reference:d.video_reference||null});break;
        case 'newAssignment':if(!staffRole)throw Error('Somente o professor pode criar atividades.');result=await db.from('assignments').insert({course_id:d.course_id,title:String(d.title).trim().slice(0,150),instructions:String(d.instructions).trim().slice(0,5000),due_at:d.due_at?new Date(d.due_at).toISOString():null,max_points:Number(d.max_points),published:false});break;
        case 'sendEssay': {
          if(!f.querySelector('#essayFinalConfirm')?.checked)throw Error('Confirme que conferiu a redação e está ciente do envio definitivo.');
          if(d.essay_mode==='pdf'){
            const pdf=f.querySelector('input[name="essay_pdf"]')?.files?.[0];
            if(!pdf)throw Error('Escolha um arquivo PDF antes de enviar.');
            if(pdf.size<30||pdf.size>5*1024*1024)throw Error('O PDF deve ter entre 30 bytes e 5 MB.');
            if(!/\.pdf$/i.test(pdf.name))throw Error('Selecione um arquivo com extensão .pdf.');
            const signature=await pdf.slice(0,5).text();
            if(signature!=='%PDF-')throw Error('O arquivo escolhido não parece ser um PDF válido.');
            const path=`${user.id}/${f.dataset.assignment}/${essayPathId()}.pdf`;
            const {error:uploadError}=await db.storage.from('boniverso-essays').upload(path,pdf.slice(0,pdf.size,'application/pdf'),{contentType:'application/pdf',upsert:false,cacheControl:'0'});
            if(uploadError)throw uploadError;
            result=await db.from('submissions').insert({assignment_id:f.dataset.assignment,user_id:user.id,body:'Redação entregue como documento PDF. O conteúdo original está no arquivo privado anexado, sem transcrição obrigatória.',attachment_path:path,attachment_name:pdf.name.slice(0,150),status:'submitted'});
            if(result.error){
              // A resposta pode se perder depois da gravação. Só limpar após conferir a entrega.
              const check=await db.from('submissions').select('id,attachment_path').eq('user_id',user.id).eq('assignment_id',f.dataset.assignment).is('archived_at',null).maybeSingle();
              if(!check.error&&check.data?.attachment_path===path)result={data:check.data,error:null};
              else if(!check.error){try{await db.storage.from('boniverso-essays').remove([path])}catch{}}
            }
          }else{
            const body=String(d.body||'').trim();
            if(body.length<100)throw Error('A redação digitada deve ter pelo menos 100 caracteres.');
            result=await db.from('submissions').insert({assignment_id:f.dataset.assignment,user_id:user.id,body:body.slice(0,20000),status:'submitted'});
          }
          break;
        }
        case 'gradeEssay':if(!staffRole)throw Error('Sem permissão para corrigir.');result=await db.from('submissions').update({status:'graded',score:Number(d.score),feedback:String(d.feedback).trim().slice(0,5000),graded_at:new Date().toISOString()}).eq('id',f.dataset.submission);break;
      }
      if(result?.error)throw result.error;
      if(f.id==='sendEssay'){
        const message=d.essay_mode==='pdf'?'PDF enviado com sucesso.':'Redação enviada com sucesso.';
        if(f.isConnected&&$('#dialog').open){
          f.dataset.sent='true';
          f.querySelector('button[type="submit"]').textContent='Envio confirmado';
          essayMessage(f,message+' A entrega foi registrada em Minhas redações.');
          releaseEssayPreview();
          f.querySelector('#essayPdfPreview').hidden=true;
          f.querySelector('#essayPdfPreview').style.display='none';
          if(d.essay_mode==='pdf')f.querySelector('#essayPdfInfo').textContent=d.essay_pdf.name+' · enviado';
        }else toast(message);
        try{await refresh()}catch{toast(message+' Atualize a página para ver a entrega.')}
        return;
      }
      close();await refresh();toast('Informações salvas com segurança.');
    }catch(err){
      if(f.id==='sendEssay'&&f.isConnected&&$('#dialog').open)essayMessage(f,essayFailure(err),true);
      else toast(errorLabel(err));
    }finally{
      if(f.id==='sendEssay'){
        if(f.dataset.sent)return;
        delete f.dataset.sending;
        f.querySelectorAll('[data-was-active]').forEach(el=>{delete el.dataset.wasActive;el.disabled=false});
        f.querySelector('button[type="submit"]').textContent='Confirmar envio definitivo';
      }
      if(f.id==='authForm')window.BV_CAPTCHA?.reset(f.querySelector('#bvAuthCaptcha'));if(f.id==='changePassword')passwordBusy=false;setBusy(f,false);}
  });
  document.addEventListener('click',ev=>{
    if(ev.target.closest('#menuToggle')){$('#sidebar')?.classList.toggle('open');$('#shade')?.classList.toggle('visible');}
    if(ev.target.id==='shade'){$('#sidebar')?.classList.remove('open');$('#shade')?.classList.remove('visible');}
    if(ev.target.closest('#topAvatar')&&user){screen='profile';redraw();}
    if(ev.target.closest('#searchButton')&&user){screen='courses';redraw();}
  });
  // Subscribe before any asynchronous startup work. Never load academic data
  // for a recovery callback or for an absent session.
  let authGeneration=0, recoveryPending=recoveryLink;
  db.auth.onAuthStateChange((event,session)=>{
    if(event==='TOKEN_REFRESHED'||(event==='USER_UPDATED'&&passwordBusy))return;
    if(event==='PASSWORD_RECOVERY'){recovery=true;recoveryPending=false;}
    if(event==='SIGNED_OUT'){authGeneration++;recovery=false;recoveryPending=false;user=null;showAuth();return;}
    if(!['SIGNED_IN','INITIAL_SESSION','USER_UPDATED','PASSWORD_RECOVERY'].includes(event))return;
    const generation=++authGeneration;
    setTimeout(async()=>{
      if(generation!==authGeneration)return;
      if(recoveryPending){
        // Wait for the SDK's validated PASSWORD_RECOVERY event, not merely a URL flag.
        showAuth('reset','Se o link de recuperação não abrir o formulário, solicite um novo link.');
        return;
      }
      if(!session?.access_token){recovery=false;showAuth(new URLSearchParams(location.search).has('recuperar')?'reset':'login');return;}
      try{
        const current=await db.auth.getSession();
        if(generation!==authGeneration)return;
        if(current.error||!current.data.session?.access_token){recovery=false;showAuth('login','Sua sessão expirou. Entre novamente.');return;}
        const {data,error}=await db.auth.getUser();
        if(generation!==authGeneration)return;
        if(error||!data.user){recovery=false;showAuth('login','Sua sessão expirou. Entre novamente.');return;}
        user=data.user;
        if(recovery){showPasswordChange();return;}
        await refresh(entryScreen()||(staffRole?'admin':'home'));
      }catch(e){if(generation!==authGeneration)return;if(e?.code==='42501'&&/permission denied for function bv_my_course_only/i.test(e.message||'')){const s=await db.auth.getSession();if(!s.data.session){showAuth('login','Sua sessão expirou. Entre novamente.');return;}}showDatabaseError(e);}
    },0);
  });
  function showPasswordChange(){showAuth('login');window.BV_CAPTCHA?.dispose();$('.login-formcard').innerHTML=`<div class="eyebrow">SEGURANÇA DO BONIVERSO</div><h2>Recuperar acesso</h2><p class="muted section">Escolha uma nova senha para sua conta. O link enviado por e-mail concede acesso temporário à redefinição.</p><form id="changePassword">${formRow('Nova senha','password','','password','required minlength="10" maxlength="128" autocomplete="new-password"')}${formRow('Confirmar nova senha','password_confirm','','password','required minlength="10" maxlength="128" autocomplete="new-password"')}<button type="submit" class="btn btn-block">Atualizar minha senha</button></form>`;}
  function showDatabaseError(e){if(e?.code==='BV_ACCOUNT_BLOCKED'||(e?.code==='42501'&&/Cadastro sem acesso/i.test(e.message||''))){$('#app').innerHTML='<div class="db-error"><img src="icon-192.png" alt="BoniVerso"/><h2>Acesso suspenso</h2><p>Seu cadastro está sem acesso ao BoniVerso. Entre em contato com a administração para esclarecimentos.</p><button class="btn" data-online-action="signout">Sair</button></div>';window.BV_BOOT?.reveal();return;}$('#app').innerHTML=`<div class="db-error"><img src="icon-192.png" alt="BoniVerso"/><h2>Conexão realizada, banco ainda não preparado</h2><p>A conta foi autenticada, mas as tabelas/permissões do BoniVerso não estão acessíveis. Execute a migração do projeto EXCLUSIVO BoniVerso e confira as políticas RLS.</p><pre>${esc(errorLabel(e))}</pre><button class="btn" data-online-action="signout">Sair</button></div>`;window.BV_BOOT?.reveal();}
  // INITIAL_SESSION is the sole startup path; avoids racing PASSWORD_RECOVERY.
}

const bvLimitedStyle=document.createElement('style');bvLimitedStyle.textContent='.bv-course-only #sideNav > :not([data-bv-limited-nav]),.bv-course-only #mobileBottom > :not([data-bv-limited-nav]),.bv-course-only #searchButton,.bv-course-only #notifications,.bv-course-only:not(.bv-course-only-questions) .bv-quiz-shortcut{display:none!important}';document.head.append(bvLimitedStyle);
