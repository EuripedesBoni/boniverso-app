import { createClient } from "npm:@supabase/supabase-js@2.57.2";
const ALLOWED = new Set(["https://app.boniverso.com.br","https://euripedesboni.github.io"]);
const TOPICS=["Norma-padrão","Interpretação do tema","Tese e estrutura","Coesão e coerência","Argumentação e repertório","Proposta de intervenção","Gêneros textuais","Interpretação e compreensão textual","Gêneros e tipologias textuais","Semântica e intertextualidade","Variação linguística e funções da linguagem","Gramática aplicada ao texto","Literatura"];
const AXES=["Técnica de escrita","Educação","Tecnologia e mídia","Meio ambiente","Saúde","Cidadania e direitos","Cultura e sociedade","Trabalho e economia"];
const DIFFICULTIES=["Básico","Intermediário","Avançado"];
const uuid=/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;
const model="gpt-6-luna";
Deno.serve(async req=>{
 const origin=req.headers.get("origin")||"";
 const headers={"Content-Type":"application/json","Access-Control-Allow-Origin":ALLOWED.has(origin)?origin:"https://app.boniverso.com.br","Access-Control-Allow-Headers":"authorization, apikey, content-type, x-client-info","Access-Control-Allow-Methods":"POST, OPTIONS","Cache-Control":"no-store","Vary":"Origin"};
 const reply=(data:object,status=200)=>new Response(JSON.stringify(data),{headers,status});
 if(req.method==="OPTIONS")return new Response(null,{headers});
 if(req.method!=="POST")return reply({error:"Método inválido."},405);
 const authorization=req.headers.get("authorization")||"";
 if(!/^Bearer \S+$/i.test(authorization))return reply({error:"Faça login."},401);
 const apiKey=Deno.env.get("OPENAI_API_KEY");
 if(!apiKey||Deno.env.get("BONIVERSO_AI_ENABLED")!=="true")return reply({error:"A geração pela Luna está temporariamente indisponível."},503);
 try{
 const dbUrl=Deno.env.get("SUPABASE_URL")!;
 const db=createClient(dbUrl,Deno.env.get("SUPABASE_ANON_KEY")!,{global:{headers:{Authorization:authorization}},auth:{persistSession:false,autoRefreshToken:false}});
 const {data:{user},error:authError}=await db.auth.getUser();
 if(authError||!user)return reply({error:"Sessão inválida."},401);
 const body=await req.json().catch(()=>null);
 if(!body||!["student","staff"].includes(body.mode)||!TOPICS.includes(body.topic)||!DIFFICULTIES.includes(body.difficulty))return reply({error:"Selecione assunto e dificuldade válidos."},400);
 const axis=body.axis||AXES[0];if(!AXES.includes(axis))return reply({error:"Eixo temático inválido."},400);
 const n=body.count;
 if(!Number.isInteger(n)||n<1||n>(body.mode==="staff"?10:5))return reply({error:"Quantidade inválida."},400);
 let reserve:any=null;
 if(body.mode==="student"){
  if(!uuid.test(body.course_id||""))return reply({error:"Curso inválido."},400);
  const {data,error}=await db.rpc("bv_student_ai_reserve_v1",{c:body.course_id,n});
  if(error||!data?.reservation)return reply({error:error?.message||"Geração não autorizada."},403);
  reserve=data;
 }else{
  const {data,error}=await db.rpc("bv_staff_ai_reserve_v1");
  if(error||data!==true)return reply({error:error?.message||"Geração não autorizada."},403);
 }
 const response=await fetch("https://api.openai.com/v1/responses",{
  method:"POST",headers:{Authorization:"Bearer "+apiKey,"Content-Type":"application/json"},
  body:JSON.stringify({model,store:false,reasoning:{effort:"low"},max_output_tokens:1150*n+600,
   input:[{role:"system",content:"Você é a Luna, assistente pedagógica do BoniVerso. Crie questões inéditas de Língua Portuguesa e Redação no padrão de provas de vestibulares, ENEM e concursos, com texto de apoio autoral contextualizado, comando preciso e nível compatível com a dificuldade. Exija leitura inferencial, tese, efeitos de sentido, relações discursivas ou gramática em contexto. NUNCA peça somas, subtrações, diferenças numéricas, identificação mecânica de maior ou menor número ou fórmulas de matemática. Ao usar dados ou infográficos, avalie a função comunicativa, limites de inferência e efeito argumentativo, não o cálculo. Não faça questões mecânicas de definições isoladas, alternativas absurdas, óbvias ou repetidas; os distratores devem ser plausíveis e ter justificativa específica. Variar os textos e o tipo de raciocínio em cada questão, sem repetir modelos. Nunca rotule uma questão inédita como questão oficial. Insira todo o texto de apoio no enunciado; não exija consulta externa. Cada questão tem 4 alternativas distintas, uma única resposta inequívoca e justificativas pedagógicas individualizadas para cada alternativa, correta ou incorreta. Enunciado autossuficiente e conciso, exemplos originais, não reproduza questões de terceiros, não invente dados, editais ou autoridades. Não atribua questão a banca oficial. Se for proposta de intervenção, explicite o contexto do ENEM; não imponha esse critério em concurso genérico. Mantenha explicações de 1 ou 2 frases. Quando o assunto for interpretação, gênero, coesão, semântica, variação linguística, gramática textual ou literatura, inclua no enunciado um trecho autossuficiente e original apropriado ao exercício; use reportagens fictícias explicitamente identificadas, diálogos, fragmentos literários inéditos ou dados simulados. Diferencie adequação de registro de preconceito linguístico. Não copie textos protegidos. Revise a consistência do gabarito antes de responder."},
    {role:"user",content:JSON.stringify({quantidade:n,tema:body.topic,eixo_tematico:axis,dificuldade:body.difficulty})}],
   text:{format:{type:"json_schema",name:"boniverso_questions",strict:true,schema:{type:"object",properties:{questions:{type:"array",items:{type:"object",properties:{prompt:{type:"string"},options:{type:"array",items:{type:"string"}},correct_index:{type:"integer"},explanations:{type:"array",items:{type:"string"}}},required:["prompt","options","correct_index","explanations"],additionalProperties:false}}},required:["questions"],additionalProperties:false}}}}),
  signal:AbortSignal.timeout(55000)
 });
 if(!response.ok)return reply({error:"A Luna não conseguiu concluir a geração. Não há cobrança adicional feita pelo BoniVerso ao aluno."},503);
 const out=await response.json();
 const raw=out.output?.flatMap((x:any)=>x.content||[]).find((x:any)=>x.type==="output_text")?.text;
 const items=JSON.parse(raw||"{}").questions;
 const valid=(q:any)=>typeof q?.prompt==="string"&&q.prompt.trim().length>=15&&q.prompt.length<=2500&&Array.isArray(q.options)&&q.options.length===4&&q.options.every((x:any)=>typeof x==="string"&&x.trim().length>=1&&x.length<=900)&&new Set(q.options.map((x:string)=>x.trim().toLowerCase())).size===4&&Number.isInteger(q.correct_index)&&q.correct_index>=0&&q.correct_index<=3&&Array.isArray(q.explanations)&&q.explanations.length===4&&q.explanations.every((x:any)=>typeof x==="string"&&x.trim().length>=8&&x.length<=1000);
 if(!Array.isArray(items)||items.length!==n||!items.every(valid)||new Set(items.map((q:any)=>q.prompt.trim().toLowerCase())).size!==n)return reply({error:"A Luna retornou questões incompletas. Tente em outra oportunidade."},502);
 const questions=items.map((q:any)=>({...q,topic:body.topic,axis,difficulty:body.difficulty,origin:"Luna"}));
 if(body.mode==="staff")return reply({questions});
 const service=createClient(dbUrl,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,{auth:{persistSession:false}});
 const {data,error}=await service.rpc("bv_student_ai_commit_v1",{r:reserve.reservation,u:user.id,c:body.course_id,items:questions});
 if(error||!data?.id)return reply({error:"Não foi possível salvar suas questões."},503);
 return reply({...data,remaining:reserve.remaining});
 }catch{return reply({error:"Não foi possível gerar as questões neste momento."},503);}
});
