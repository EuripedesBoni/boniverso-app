(()=>{'use strict';
const host=document.getElementById('bv-module-nav');if(!host)return;
const cfg=window.BONIVERSO_CONFIG||{};
const common=[['Estudos',[['Cursos','./?pagina=cursos'],['Turmas','./turmas.html'],['Redações','./?pagina=redacoes'],['Materiais e progresso','./painel-aprendizagem.html'],['Repertórios semanais','./repertorios-semanais.html'],['Aulas ao vivo','./live-central.html'],['Biblioteca de gravações','./biblioteca-live.html']]],['Comunicação',[['Mensagens','./mensagens-turma-v3.html'],['Fórum das turmas','./forum-turmas.html'],['Notificações','./?avisos=1']]],['Conta',[['Perfil','./?pagina=perfil'],['Segurança da conta','./mfa-admin.html'],['Privacidade e dados pessoais','./privacidade.html']]]];
const staff=[['Professor',[['Painel do professor','./?pagina=admin'],['Cursos e aulas','./?pagina=editor'],['Central de Redações','./gestao-redacoes.html'],['Diário de Classe','./diario-classe.html'],['Gestão de vídeos','./gestao-videos.html'],['Importar vídeos','./importar-videos.html'],['Gestão de gravações','./painel-gravacoes.html'],['Calibração Luna','./luna-calibracao-v2.html'],['Validação Pedagógica Luna','./luna-validacao-pedagogica.html'],['Auditoria Luna','./luna-auditoria-v1.html'],['Regras de editais','./luna-regras-editais-v1.html']]]];
const admin=[['Administração',[['Segurança operacional','./seguranca-operacional.html'],['Diagnóstico e homologação','./diagnostico.html'],['Gestão de Alunos','./gestao-alunos.html'],['Gestão de matrículas','./turmas.html#bvAdminManagerV4'],['Lixeira administrativa','./lixeira.html']]]];
const el=(tag,text)=>{const n=document.createElement(tag);if(text)n.textContent=text;return n};
const link=(text,href,cls)=>{const a=el('a',text);a.href=href;if(cls)a.className=cls;return a;};
const button=text=>{const b=el('button',text);b.type='button';return b};
const brand=link('BoniVerso · Início','./','bv-brand'),label=el('span',host.dataset.title||'BoniVerso');label.className='bv-page';
const controls=el('div');controls.className='bv-commands';const back=link('← Voltar','./'),search=button('Buscar'),menuButton=button('Menu'),notices=link('Avisos','./?avisos=1');search.dataset.bvSearchOpen='true';search.hidden=notices.hidden=menuButton.hidden=true;
let hasBack=false;try{const prev=new URL(document.referrer),base=new URL('./',location.href);const name=prev.pathname.slice(base.pathname.length);if(prev.origin===base.origin&&prev.pathname.startsWith(base.pathname)&&/^(?:[\w-]+\.html)?$/.test(name)&&prev.href!==location.href&&!prev.searchParams.has('recuperar')){const safe=new URL(name||'./',base);for(const key of ['pagina','turma','serie','curso','destino','sessao','redacao','video','origem','aviso','material']){const v=prev.searchParams.get(key);if(v&&v.length<120)safe.searchParams.set(key,v)}back.href=safe.href;hasBack=true;}}catch{}
const menu=el('div');menu.className='bv-menu';menu.id='bv-module-menu';menu.hidden=true;menuButton.setAttribute('aria-controls',menu.id);menuButton.setAttribute('aria-expanded','false');
function close(){menu.hidden=true;menuButton.setAttribute('aria-expanded','false')}
menuButton.onclick=()=>{const next=menu.hidden;menu.hidden=!next;menuButton.setAttribute('aria-expanded',String(next));if(next)menu.querySelector('a')?.focus()};
document.addEventListener('keydown',e=>{if(e.key==='Escape'&&!menu.hidden){close();menuButton.focus()}});document.addEventListener('click',e=>{if(!host.contains(e.target))close()});search.onclick=close;
controls.append(back,search,notices,menuButton);host.append(brand,label,controls,menu);
let client=null,generation=0;
async function sync(){const token=++generation;close();search.hidden=notices.hidden=menuButton.hidden=true;menu.replaceChildren();brand.href='./';if(!hasBack)back.href='./';
try{if(!cfg.supabaseUrl||!cfg.supabasePublishableKey)return;if(!client){const {createClient}=await import('https://esm.sh/@supabase/supabase-js@2.57.2');client=createClient(cfg.supabaseUrl,cfg.supabasePublishableKey,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:false}});}
const {data,error}=await client.auth.getUser();if(error||!data.user||token!==generation)return;
const [access,role]=await Promise.all([client.rpc('bv_my_account_status_v1'),client.rpc('current_staff_role')]);if(token!==generation||access.error||!['active','restricted'].includes(access.data)||role.error)return;
const isStaff=['admin','teacher'].includes(role.data);brand.href=isStaff?'./?pagina=admin':'./';if(!hasBack)back.href=brand.href;
for(const [heading,links] of [...(role.data==='admin'?admin:[]),...(isStaff?staff:[]),...common]){menu.append(el('h2',heading));for(const [name,href] of links){const a=link(name+' ›',href);if(new URL(a.href).pathname===location.pathname)a.setAttribute('aria-current','page');menu.append(a)}}
search.hidden=notices.hidden=menuButton.hidden=false;
}catch(e){/* cada página mantém sua autorização original */}}
sync();window.addEventListener('pageshow',e=>{if(e.persisted)sync()});document.addEventListener('visibilitychange',()=>{if(!document.hidden)sync()});
})();