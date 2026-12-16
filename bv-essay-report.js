import {verbenaCriteria,verbenaTotal} from './verbena-aparecida.mjs';
// Gera o relatório localmente, sem reenviar a redação nem usar a API da Luna.
const generic=['Adequação da linguagem','Atendimento ao tema e à proposta','Desenvolvimento e argumentação','Coesão e coerência','Adequação ao gênero'];
const rubrics={dissertacao:['Adequação ao tema e ao gênero','Estrutura e projeto de texto','Argumentação e repertório sociocultural','Coesão e coerência textual','Domínio da modalidade escrita formal'],enem:['Domínio da modalidade escrita formal','Compreensão do tema e repertório','Argumentação e projeto de texto','Coesão','Proposta de intervenção'],carta:['Linguagem e destinatário','Tema e finalidade','Argumentos e solicitação','Estrutura e coesão','Fechamento e adequação à carta'],resenha:['Linguagem','Apresentação da obra','Síntese fiel','Análise crítica e coesão','Estrutura de resenha'],artigo:['Linguagem','Tema e ponto de vista','Argumentação','Coesão e progressão','Organização e adequação ao artigo']};
export const labelsFor=g=>rubrics[g]||generic;
export const formatScore=n=>Number(n).toLocaleString('pt-BR',{maximumFractionDigits:2});
export function cleanLegacyFeedback(s){return String(s||'').replace(/\\n/g,'\n').replace(/^\s*(?:Sugest[aã]o inicial de IA, revisada e aprovada pelo professor\.|Corre[cç][aã]o revisada e aprovada pelo professor\.)\s*/i,'').trim()}
export function finalEssayScore(result, maxPoints) {
 const total=verbenaTotal(result.competencies);
 if (total!==null) return 'Verbena/UFG: '+formatScore(total)+' / 100 · BoniVerso: '+formatScore(total/10)+' / 10';
 return 'Nota '+formatScore(result.score)+(Number(maxPoints)>0?' / '+formatScore(maxPoints):'');
}
export function reportParts(r){const total=verbenaTotal(r.competencies);if(total!==null){
 const criteria=verbenaCriteria.map(({key,label,max})=>{const c=r.competencies[key];return {label,max:formatScore(max),score:formatScore(c.score),comment:c.comment};});
 return {criteria,general:r.general_feedback??cleanLegacyFeedback(r.feedback),improvements:r.improvements??'',verbenaScore:total};
 }const legacy=cleanLegacyFeedback(r.feedback);const general=r.general_feedback??null,improvements=r.improvements??null;return {criteria:labelsFor(r.writing_genre).map((label,i)=>{const c=r.competencies?.['c'+(i+1)];return c&&typeof c.score==='number'?{label,score:formatScore(r.writing_genre==='dissertacao'?c.score/100:c.score),max:r.writing_genre==='dissertacao'?'2,0':'200',comment:c.comment||''}:null}).filter(Boolean),general:general??legacy,improvements:improvements??''}}
export async function buildEssayPdfs(r,original){
 const {PDFDocument,StandardFonts,rgb}=await import('https://esm.sh/pdf-lib@1.17.1');
 const report=await PDFDocument.create(),font=await report.embedFont(StandardFonts.Helvetica),bold=await report.embedFont(StandardFonts.HelveticaBold),navy=rgb(.08,.17,.30),gray=rgb(.32,.39,.47),blue=rgb(.15,.32,.56),line=rgb(.83,.88,.93);
 const safe=(v,f=font)=>Array.from(String(v??'').normalize('NFC').replace(/[\u0000-\u001f]/g,c=>c==='\n'?'\n':' ')).map(c=>{try{f.encodeText(c);return c}catch{return '�'===c?'?':'?'}}).join('');
 const width=515,margin=40;let page,y,pages=0;
 function fresh(){page=report.addPage([595.28,841.89]);pages++;page.drawRectangle({x:0,y:765,width:595.28,height:77,color:navy});page.drawText('BONIVERSO  |  RSB EDUCAÇÃO',{x:margin,y:811,size:10,font:bold,color:rgb(.93,.79,.54)});page.drawText('Relatório de correção',{x:margin,y:783,size:23,font:bold,color:rgb(1,1,1)});page.drawLine({start:{x:margin,y:45},end:{x:555,y:45},thickness:.7,color:line});page.drawText('Método Rafa Boni  •  Devolutiva pedagógica',{x:margin,y:28,size:9,font,color:gray});page.drawText(String(pages),{x:545,y:28,size:9,font,color:gray});y=739;}
 function ensure(h){if(y-h<62)fresh()}
 function wrapped(text,size,f){const out=[];for(const paragraph of safe(text,f).split('\n')){let row='';for(const word of paragraph.split(/\s+/)){if(!word)continue;const candidate=row?row+' '+word:word;if(f.widthOfTextAtSize(candidate,size)<=width){row=candidate;continue}if(row)out.push(row);row='';let part='';for(const ch of word){if(f.widthOfTextAtSize(part+ch,size)>width){out.push(part);part=''}part+=ch;}row=part;}out.push(row);}return out;}
 function text(v,{size=11,f=font,color=navy,leading=size+5,gap=7}={}){for(const row of wrapped(v,size,f)){ensure(leading);if(row)page.drawText(row,{x:margin,y,size,font:f,color});y-=leading;}y-=gap;}
 function heading(v){ensure(50);y-=5;text(v,{size:13,f:bold,color:blue,leading:18,gap:3})}
 const date=v=>v?new Date(v).toLocaleDateString('pt-BR'):'—';
 fresh();text(r.title,{size:17,f:bold});text('Estudante: '+(r.display_name||'Não informado'));text('Curso: '+r.course_title,{color:gray});text('Entrega: '+date(r.submitted_at)+'   |   Correção: '+date(r.graded_at),{size:10,color:gray});
 ensure(55);page.drawRectangle({x:margin,y:y-34,width,height:48,color:rgb(.91,.95,.99)});page.drawText(safe(finalEssayScore(r,r.max_points),bold),{x:margin+12,y:y-17,size:16,font:bold,color:blue});y-=54;
 const p=reportParts(r);for(const [i,c] of p.criteria.entries()){heading('C'+(i+1)+' — '+c.label+'  ('+c.score+' / '+c.max+')');text(c.comment);}
 heading('Parecer geral');text(p.general||'Sem parecer geral registrado.');
 if(p.improvements){heading('Orientações para aprimoramento');text(p.improvements)}
 if(!original&&r.body){heading('Redação original — texto digitado');text(r.body);}
 report.setTitle('BoniVerso — Relatório de correção');report.setAuthor('BoniVerso');const reportBytes=await report.save();
 if(!original)return {report:reportBytes,combined:reportBytes};
 try{const combined=await PDFDocument.create();const source=await PDFDocument.load(original);for(const pg of await combined.copyPages(source,source.getPageIndices()))combined.addPage(pg);for(const pg of await combined.copyPages(report,report.getPageIndices()))combined.addPage(pg);combined.setTitle('BoniVerso — Redação e devolutiva');combined.setAuthor('BoniVerso');return {report:reportBytes,combined:await combined.save()};}catch{return {report:reportBytes,combined:null};}
}
