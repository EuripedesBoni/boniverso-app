import { createClient } from "npm:@supabase/supabase-js@2.57.2";
// Read-only readiness probe. No send operations or purchases.
const reply=(body:object,status=200)=>Response.json(body,{status,headers:{"Cache-Control":"no-store"}});
Deno.serve(async(req:Request)=>{
 if(req.method!=="POST")return reply({error:"Método inválido"},405);
 const token=req.headers.get("x-bv-cron");
 if(!token||!(/^[a-f0-9]{64}$/).test(token))return reply({error:"Acesso negado"},403);
 const db=createClient(Deno.env.get("SUPABASE_URL")!,Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
 const {data:allowed,error}=await db.rpc("bv_external_cron_authorized",{candidate:token});
 if(error||allowed!==true)return reply({error:"Acesso negado"},403);
 const key=Deno.env.get("BREVO_API_KEY");
 if(!key)return reply({configured:false},503);
 const get=async(path:string)=>{
  try{
   const response=await fetch("https://api.brevo.com/v3/"+path,{headers:{"api-key":key,Accept:"application/json"},signal:AbortSignal.timeout(12000)});
   const data=await response.json().catch(()=>({}));
   return {status:response.status,data:response.ok?data:{}};
  }catch{return {status:null,data:{}}}
 };
 const [account,templates]=await Promise.all([get("whatsappCampaigns/config"),get("whatsappCampaigns/template-list?limit=100")]);
 const list=Array.isArray(templates.data.templates)?templates.data.templates:[];
 const approved=list.filter((t:{status?:string,category?:string})=>String(t.status).toLowerCase()==="approved"&&String(t.category).toLowerCase()==="utility").length;
 return reply({read_only:true,account_api_status:account.status,templates_api_status:templates.status,templates_returned:templates.status===200?list.length:null,approved_utility_templates:templates.status===200?approved:null,send_enabled:false});
});