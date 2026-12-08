/* BoniVerso RSB Educação — conexão pública Supabase.
   A chave publicável não é secreta; nunca adicione service_role ou sb_secret_. */
window.BONIVERSO_CONFIG = Object.freeze({
  requireCurrentPasswordEnabled: true,
  turnstileSiteKey: '0x4AAAAAAGfGJEnuRe2SUuhr',
  turnstileEnabled: true, // Widget visível em todos os formulários.
  turnstileRequired: false, // A exigência efetiva depende do Supabase Auth.
  supabaseUrl: 'https://opzchnufngyegggkpdcn.supabase.co',
  supabasePublishableKey: 'sb_publishable_QWB7lg7Mn3OXxJFK5fGCKQ_ufOtLnGH'
});

/* BoniVerso 1.0.2 — conectar turmas às redações, sem alterar os dados existentes.
   O controle de acesso continua sob as regras de segurança (RLS) do Supabase. */
(() => {
  'use strict';
  const params = new URLSearchParams(location.search);
  const inClassrooms = /\/turmas\.html$/i.test(location.pathname);
  const onEssayLink = params.get('pagina') === 'redacoes';
  const target = params.get('atividade') || '';
  const assignmentId = /^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(target) ? target : '';
  const baseLink = './?pagina=redacoes';

  if (inClassrooms) {
    // The pre-existing link previously pointed to './' (the home screen).
    const original = document.querySelector('#student-view .actions a[href="./"]');
    if (original) {
      original.href = baseLink;
      original.textContent = 'Abrir Redações no aplicativo';
    }

    // Add a direct, per-proposal button without replacing the existing classroom code.
    const taskArea = document.getElementById('my-tasks');
    if (!taskArea) return;
    let syncing = false;
    let lastSignature = '';
    async function enhance() {
      if (syncing) return;
      const cards = Array.from(taskArea.querySelectorAll(':scope > .section'));
      if (!cards.length || cards.every(card => card.querySelector('.bv-open-essay'))) return;
      syncing = true;
      try {
        const { supabaseUrl, supabasePublishableKey } = window.BONIVERSO_CONFIG;
        if (!supabaseUrl || !supabasePublishableKey) return;
        const { createClient } = await import('https://esm.sh/@supabase/supabase-js@2.57.2');
        const client = createClient(supabaseUrl,supabasePublishableKey,{
          auth: { persistSession:true,autoRefreshToken:true,detectSessionInUrl:false }
        });
        const { data: session, error: authError } = await client.auth.getUser();
        if (authError || !session?.user?.id) return;
        const { data: memberships, error: membershipError } = await client
          .from('classroom_memberships').select('section_id')
          .eq('user_id',session.user.id).eq('status','active');
        if (membershipError) throw membershipError;
        const sections = [...new Set((memberships || []).map(m=>m.section_id).filter(Boolean))];
        if (!sections.length) return;
        const { data: assignments, error: assignmentsError } = await client
          .from('assignments').select('id,title,section_id,published,created_at')
          .in('section_id',sections).eq('published',true)
          .order('created_at',{ascending:false});
        if (assignmentsError) throw assignmentsError;
        const used = new Set();
        for (const card of cards) {
          if (!card.isConnected || card.querySelector('.bv-open-essay')) continue;
          const title = card.querySelector('strong')?.textContent?.trim() || '';
          const task = (assignments || []).find(a => a.title===title && !used.has(a.id));
          if (!task) continue;
          used.add(task.id);
          const link=document.createElement('a');
          link.className='btn bv-open-essay';
          link.href=baseLink+'&atividade='+encodeURIComponent(task.id);
          link.textContent='Escrever ou anexar PDF';
          link.style.cssText='display:inline-block;margin-top:12px;text-decoration:none;font-size:14px';
          card.appendChild(link);
        }
      } catch (err) {
        console.warn('Atalho de redação indisponível:',err);
      } finally {
        syncing = false;
      }
    }
    const observer = new MutationObserver(() => {
      const cards = taskArea.querySelectorAll(':scope > .section');
      const signature = Array.from(cards).map(c=>c.querySelector('strong')?.textContent||'').join('|');
      if (signature && signature !== lastSignature) {
        lastSignature=signature;
        enhance();
      }
    });
    observer.observe(taskArea,{childList:true,subtree:true});
    enhance();
    return;
  }

  if (!onEssayLink) return;

  // In the authenticated single-page app, selecting a sidebar route is client-side.
  // Wait for login/data loading; then open 'Redações' and the requested proposal.
  const app = document.getElementById('app');
  if (!app) return;
  let navigating=false, opened=false;
  let lastAttempt=0;
  let finished=false;
  let timer;
  const observer = new MutationObserver(syncRoute);
  function finish(){finished=true;observer.disconnect();if(timer)clearTimeout(timer);}
  function syncRoute(){
    if(finished) return;
    const essaysNav=document.querySelector('#sideNav [data-online-action="nav"][data-id="essays"]');
    if(!essaysNav) return;  // May still be on login page.
    const active=essaysNav.classList.contains('active');
    if(!active){
      if(!navigating && Date.now()-lastAttempt>500){
        navigating=true;
        lastAttempt=Date.now();
        essaysNav.click();
        timer=setTimeout(()=>{navigating=false;syncRoute();},450);
      }
      return;
    }
    navigating=false;
    const page=document.querySelector('#view');
    if(!page?.querySelector('.page-top')) return;
    if(!assignmentId){finish();return;}
    const buttons=Array.from(page.querySelectorAll('[data-online-action="assignment"]'));
    const open=buttons.find(button=>button.getAttribute('data-id')===assignmentId);
    if(open && !opened){
      opened=true;
      open.click();
      finish();
    } else if(buttons.length && !open){
      // Show the available proposals without exposing an inaccessible submission.
      finish();
      const banner=document.createElement('div');
      banner.className='callout section';
      banner.textContent='Esta proposta não está disponível para sua conta ou série. Verifique sua matrícula.';
      page.prepend(banner);
    }
  }
  observer.observe(app,{subtree:true,childList:true});
  syncRoute();
})();

/* v1.1.1 — atalhos das salas integrados em index.html e turmas.html.
   Não altera autorização, dados de turmas ou sessões. */
(() => {
  const page=location.pathname.split('/').pop()||'index.html';
  if(page!=='index.html' && page!=='turmas.html')return;
  const css=document.createElement('link');css.rel='stylesheet';css.href='./turmas-navegacao.css';document.head.append(css);
  const script=document.createElement('script');script.src='./turmas-navegacao.js';script.defer=true;document.head.append(script);
})();


/* BoniVerso: gesto global de atualização, com proteção de edição e aulas. */
(() => {
 if(window.__bvPullRefresh) return; window.__bvPullRefresh=true;
 let start=null, distance=0, dirty=false, indicator;
 const protectedPage=()=> /live-room|live-session|redac|editor|checkout|pagamento/i.test(location.pathname+' '+location.search) || !!document.querySelector('video:not([paused]),[contenteditable="true"]:focus');
 document.addEventListener('input',e=>{if(e.target.matches('input:not([type=search]),textarea,select,[contenteditable]'))dirty=true;},true);
 function top(){return (document.scrollingElement?.scrollTop||0)<=1;}
 function hide(){if(indicator)indicator.hidden=true;start=null;distance=0;}
 function show(text){if(!indicator){indicator=document.createElement('div');indicator.setAttribute('role','status');Object.assign(indicator.style,{position:'fixed',top:'max(8px, env(safe-area-inset-top))',left:'50%',transform:'translateX(-50%)',zIndex:'2147483647',background:'#172b49',color:'#fff',padding:'12px 20px',borderRadius:'24px',boxShadow:'0 4px 18px #0004',font:'600 14px system-ui',pointerEvents:'none',whiteSpace:'nowrap'});document.body.append(indicator);}indicator.hidden=false;indicator.textContent=text;}
 document.addEventListener('touchstart',e=>{hide();if(e.touches.length!==1||!top()||e.target.closest('input,textarea,select,button,a,[contenteditable],video,iframe'))return;for(let n=e.target;n&&n!==document.body;n=n.parentElement){if(n.scrollHeight>n.clientHeight+5&&/auto|scroll/.test(getComputedStyle(n).overflowY))return;}start={x:e.touches[0].clientX,y:e.touches[0].clientY};},{passive:true});
 document.addEventListener('touchmove',e=>{if(!start||e.touches.length!==1)return;const t=e.touches[0],dy=t.clientY-start.y;if(dy<0||Math.abs(t.clientX-start.x)>Math.max(30,dy*.7)||!top()){hide();return;}distance=dy;if(dy>25){if(e.cancelable)e.preventDefault();show(dy>=95?'Solte para atualizar':'↓ Puxe para atualizar');}},{passive:false});
 document.addEventListener('touchcancel',hide,{passive:true});
 document.addEventListener('touchend',()=>{const refresh=start&&distance>=95;hide();if(!refresh)return;if(/live-room\.html$/i.test(location.pathname)){show('Atualizando a sala…');Promise.resolve().then(()=>{if(typeof window.bvRefreshLiveRoom!=='function')throw Error('Sala ainda carregando');return window.bvRefreshLiveRoom()}).then(()=>show('Sala atualizada')).catch(()=>show('Aguarde a conexão da sala')).finally(()=>setTimeout(()=>{if(!start)hide()},1500));return;}if(dirty||protectedPage()){if(!confirm('Atualizar esta página? Alterações não salvas ou uma transmissão em andamento podem ser interrompidas.'))return;}show('Atualizando…');location.reload();},{passive:true});
})();

/* Session guard: server verdict, local logout only. */
(()=>{let busy=false,ended=false;async function check(){if(busy||ended||document.hidden)return;busy=true;try{const cfg=window.BONIVERSO_CONFIG;const raw=localStorage.getItem('sb-'+new URL(cfg.supabaseUrl).hostname.split('.')[0]+'-auth-token');if(!raw)return;const session=JSON.parse(raw);if(!session.access_token)return;const res=await fetch(cfg.supabaseUrl+'/rest/v1/rpc/bv_my_session_allowed_v1',{method:'POST',headers:{apikey:cfg.supabasePublishableKey,Authorization:'Bearer '+session.access_token,'Content-Type':'application/json'},body:'{}',cache:'no-store'});if(!res.ok||await res.json()!==false)return;const latest=JSON.parse(localStorage.getItem('sb-'+new URL(cfg.supabaseUrl).hostname.split('.')[0]+'-auth-token')||'null');if(latest?.access_token!==session.access_token)return;ended=true;document.querySelectorAll('video,audio').forEach(v=>{v.pause();v.removeAttribute('src');v.srcObject=null;v.load()});document.querySelectorAll('iframe').forEach(f=>f.remove());localStorage.removeItem('sb-'+new URL(cfg.supabaseUrl).hostname.split('.')[0]+'-auth-token');sessionStorage.setItem('bv-session-replaced','1');location.replace('./?session_replaced=1');}catch{}finally{busy=false}}setInterval(check,5000);document.addEventListener('visibilitychange',check);window.addEventListener('focus',check);check();})();
