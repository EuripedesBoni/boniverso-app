import { createClient } from "npm:@supabase/supabase-js@2.57.2";
const ALLOWED = new Set(["https://app.boniverso.com.br","https://euripedesboni.github.io"]);
const base='https://api.apidasquestoes.com.br/api/v1/';
let refs:any;
const counts=new Map<string,{until:number,total:number}>();
Deno.serve(async req=>{
 const origin=req.headers.get("origin")||"";
 const headers={"Content-Type":"application/json","Access-Control-Allow-Origin":ALLOWED.has(origin)?origin:"https://app.boniverso.com.br","Access-Control-Allow-Headers":"authorization, apikey, content-type, x-client-info","Access-Control-Allow-Methods":"POST, OPTIONS","Cache-Control":"no-store","Vary":"Origin"};
 const reply=(data:object,status=200)=>new Response(JSON.stringify(data),{headers,status});
 if(req.method==="OPTIONS")return new Response(null,{headers});
 if(req.method!=="POST")return reply({error:"Método inválido."},405);
 const authorization=req.headers.get("authorization")||"";
 if(!/^Bearer \S+$/i.test(authorization))return reply({error:"Faça login."},401);
 let release:(()=>Promise<unknown>)|null=null;
 try{
 const dbUrl=Deno.env.get("SUPABASE_URL")!;
 const db=createClient(dbUrl,Deno.env.get("SUPABASE_ANON_KEY")!,{global:{headers:{Authorization:authorization}},auth:{persistSession:false,autoRefreshToken:false}});
 const token=authorization.replace(/^Bearer\s+/i,"");
 const {data:{user},error:authError}=await db.auth.getUser(token);

 if(!user||authError)return reply({error:"Sessão inválida."},401);
 const body=await req.json(),{action,course}=body;
 const gate=async(units:number)=>{const {data,error}=await db.rpc('bv_ext_gate',{c:course||null,units});if(error)throw new Error('gate');return data};
 const g=await gate(0);
 if(!g || g.uid!==user.id || !["admin","teacher","student"].includes(g.role))return reply({error:"Sessão sem acesso autorizado."},403);
 const svc=createClient(dbUrl,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
 async function service(op:string,p:any={}){const {data,error}=await svc.rpc('bv_ext_service',{op,p});if(error){console.error('bv_ext_service',op,error.code||'unknown');throw Error('db')}return data}
 async function api(path:string,k=''){const r=await fetch(base+path,{headers:k?{'X-Api-Key':k}:{},redirect:'error',signal:AbortSignal.timeout(12000)});if(!r.ok)throw Error(String(r.status));return await r.json()}
 async function budget(n=0,settle:string|null=null,actual:number|null=null){
 const {data,error}=await svc.rpc('bv_ext_limit',{u:user.id,n,staff:['admin','teacher'].includes(g.role),settle,actual});
 if(error||!data)throw Error('db');
 if(g.role!=='admin'){delete data.dayUsed;delete data.monthUsed}
 return data
 }
 if(action==='status')return reply({ready:g.ready,role:g.role,quota:await budget()});
 if(action==='setup'){
 if(g.role!=='admin'||!/^[-a-zA-Z0-9_.=+/]{12,500}$/.test(body.key||''))return reply({error:'Confira a chave e o acesso administrativo.'});
 const setup=await budget(1);if(setup.error)return reply({error:setup.error});
 const check=await api('questoes?materiaId=134&size=1&anulada=false',body.key);
 if(!check.content?.length)return reply({error:'Nenhuma questão encontrada na validação.'});
 await service('save',{key:body.key});return reply({ready:true})
 }
 if(!g.ready)return reply({error:'Integração pendente de ativação.'});
 if(!refs||refs.until<Date.now()){
 const [m,b]=await Promise.all([api('materias'),api('bancas/em-uso')]);
 const subject=m.find((v:any)=>v.id===134&&v.label.includes('Portuguesa'));if(!subject)throw Error('subject');
 refs={until:Date.now()+3600000,topics:subject.topics.map(({id,label}:any)=>({id,label})),boards:b.map(({id,label}:any)=>({id,label}))}
 }
 if(action==='catalog')return reply({role:g.role,topics:refs.topics,boards:refs.boards});
 const n=Number(body.count),page=Number(body.page||0);
 if(action!=='start'||![5,10,15,20].includes(n)||!Number.isInteger(page)||page<0||page>5000)return reply({error:'Seleção inválida.'});
 const qs=new URLSearchParams({materiaId:'134',anulada:'false',size:String(n),page:String(page),sort:'ano,desc'});
 const pick=(arr:any[],id:any)=>arr.find(x=>String(x.id)===String(id));
 const board=pick(refs.boards,body.board),topic=pick(refs.topics,body.topic);
 if(body.board&&!board||body.topic&&!topic||body.year&&!/^(19|20)\d{2}$/.test(body.year))return reply({error:'Confira os filtros.'});
 if(board)qs.set('bancaId',board.id);if(topic)qs.set('topicoId',topic.id);if(body.year)qs.set('ano',body.year);
 const preview=body.preview===true&&['teacher','admin'].includes(g.role);
 if(body.preview===true&&!preview)return reply({error:'Acesso docente necessário.'},403);
 if(!preview&&!g.allowed)return reply({error:'Selecione um curso autorizado.'});
 const res=await budget(n);if(res.error)return reply({error:res.error+' O banco próprio continua disponível.'});
 release=()=>budget(0,res.id,0);
 const key=await service('read');
 const list=await api('questoes?'+qs,key);
 let cost=list.content.length;
 const reconcile=async(delivered:number)=>{const {error}=await svc.rpc('bv_ext_reconcile',{u:user.id,reservation:res.id,delivered,cost});if(error)throw Error('db');release=null};
 const items:any[]=[];
 for(let i=0;i<list.content.length;i+=5){
 const group=await Promise.all(list.content.slice(i,i+5).map(async(q:any)=>{
 if(!Number.isSafeInteger(q.id)||q.anulada||!Array.isArray(q.options)||![2,3,4,5].includes(q.options.length)||!q.enunciado||q.options.some((o:any)=>!o.text||!o.key)||body.year&&String(q.ano)!==String(body.year)||board&&q.banca?.id&&q.banca.id!==board.id)return null;
 cost++;let ans;try{ans=await api('questoes/'+q.id+'/gabarito',key)}catch(e){if(e.message==='404')return null;throw e}
 const ci=q.options.findIndex((o:any)=>String(o.key).toLowerCase()===String(ans.resposta).toLowerCase());
 if(ci<0||ans.anulada||Number(ans.id)!==q.id)return null;
 const label=(v:any)=>typeof v==='string'?v:v?.label||v?.nome;
 return {provider:'adq',id:'adq-'+q.id,origin:'API das Questões',board:label(q.banca)||board?.label||'Concurso',topic:topic?.label||label(q.topicos?.[0])||'Língua Portuguesa',exam_year:q.ano,difficulty:label(q.dificuldade),prompt:q.enunciado,stimulus:{type:'adq',body:q.textoBase?.texto||'',title:label(q.prova)||label(q.instituicao)||''},options:q.options.map((o:any)=>o.text),correct_index:ci,explanations:[]}
 }));items.push(...group.filter(Boolean))
 }
 if(!items.length){
 await reconcile(0);
 const alternatives=[];
 if(!list.totalElements&&page===0){
 for(const [keyName,drop] of [['topicoId','topic'],['bancaId','board'],['ano','year']]){
 if(!qs.has(keyName))continue;
 const probe=new URLSearchParams(qs);probe.delete(keyName);probe.set('size','1');
 const path='questoes?'+probe;
 let hit=counts.get(path);
 if(!hit||hit.until<Date.now()){
 try{const hold=await budget(1);if(hold.error)break;
 const sample=await api(path,key);hit={total:Number(sample.totalElements),until:Date.now()+600000};
 if(counts.size>400)counts.clear();counts.set(path,hit)}catch{continue}
 }
 if(hit.total>0)alternatives.push({drop,total:hit.total})
 }
 }
 return reply({empty:true,total:list.totalElements,pages:list.totalPages,alternatives})
 }
 if(preview){await reconcile(items.length);return reply({preview:true,questions:items,total:list.totalElements,pages:list.totalPages})}
 const attempt=await service('attempt',{uid:user.id,course,items});
 await reconcile(items.length);
 return reply({...attempt,total:list.totalElements,pages:list.totalPages});
 }catch(e){console.warn('boniverso-provas', String(e?.message||'unknown').slice(0,80));if(release)await release().catch(()=>{});const msg:Record<string,string>={'401':'Chave recusada. Confira a configuração.','402':'Acesso do fornecedor expirado ou pendente.','403':'Acesso recusado pelo fornecedor.','429':'Cota do fornecedor atingida.','gate':'Verifique o curso ou aguarde a renovação do limite do piloto.'};return reply({error:msg[e.message]||'Consulta indisponível. O banco próprio continua disponível.'})}
});