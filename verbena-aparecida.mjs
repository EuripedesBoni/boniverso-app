// Edital de Abertura 01/2026 (consolidado pelo Complementar 02/2026), itens 8.1 e 8.2.
export const VERBENA_RUBRIC = 'verbena-aparecida-01-2026';
export const VERBENA_COURSE = '20bf2f22-6eb8-4537-a8b0-59e0163b1988';
export const VERBENA_CLASSROOM = '23ad2e79-e08e-4124-83c5-7912f5f66457';
export const verbenaCriteria = [
  {key:'c1',label:'Adequação à modalidade escrita',max:20},
  {key:'c2',label:'Adequação ao gênero textual',max:20},
  {key:'c3',label:'Coerência e coesão',max:20},
  {key:'c4',label:'Adequação ao tema',max:40},
];
export const verbenaZeroReasons = {
  fuga_tema:'Fuga total ao tema',
  sem_texto:'Ausência de texto',
  letra_ilegivel:'Letra ilegível',
  identificacao:'Identificação indevida no texto da prova',
};
export const isVerbenaAssignment = a =>
  a?.course_id === VERBENA_COURSE && a?.classroom_id === VERBENA_CLASSROOM && a?.writing_genre === 'dissertacao';

export const verbenaGuidance = [
  'Instituto Verbena/UFG, concurso da Educação de Aparecida de Goiânia, Edital 01/2026 consolidado, itens 8.1 e 8.2.',
  'Avalie a dissertação argumentativa em quatro critérios, de 0 a 100 pontos. O mínimo oficial da prova é 50. Sugira números inteiros dentro da faixa de cada critério e justifique com evidências do texto. A escala inteira é uma convenção do simulado; o edital não publica degraus internos.',
  'C1, até 20: norma-padrão, construção morfológica e sintática, escolhas semânticas e convenções ortográficas. Use ocorrências reais.',
  'C2, até 20: adequação ao gênero dissertativo-argumentativo, tese identificável e desenvolvimento argumentativo. Não exija proposta de intervenção, número fixo de parágrafos nem repertório de autoridade.',
  'C3, até 20: encadeamento lógico, consistência e progressão das ideias, retomadas e relações de coesão. Evite dupla penalização.',
  'C4, até 40: examine aderência ao recorte exato da proposta, profundidade temática e pertinência dos argumentos. Priorize o enunciado e a coletânea quando o título for administrativo. Diferencie abordagem parcial de fuga total. Se o recorte estiver indisponível, indique a limitação para o professor e não presuma fuga.',
  'A prova prevê até 30 linhas. Registre o excesso só quando verificável no original; não estime pelo texto digitado ou pela quebra visual de um PDF e não invente penalidade numérica.',
  'Sugira zero geral somente com evidência de fuga total, ausência efetiva de texto, letra efetivamente ilegível ou identificação indevida no corpo da prova. Não confunda falha de digitalização com caligrafia ilegível nem metadados de arquivo com marca no texto. Em caso de dúvida, encaminhe à revisão docente e use zero_reason vazio. Não avalie fatos de fiscalização da prova.',
  'Com zero_reason preenchido, indique zero nos quatro critérios e justifique a ocorrência. A nota e o zeramento são sempre revisados pelo professor.',
].join('\n');

export function verbenaFormat() {
  return {
    type:'json_schema', name:'verbena_aparecida_review', strict:true,
    schema:{
      type:'object',
      properties:{
        ...Object.fromEntries(verbenaCriteria.map(({key,max})=>[key,{
          type:'object',
          properties:{score:{type:'integer',enum:Array.from({length:max+1},(_,i)=>i)},comment:{type:'string'}},
          required:['score','comment'],additionalProperties:false,
        }])),
        zero_reason:{type:'string',enum:['',...Object.keys(verbenaZeroReasons)]},
        general_feedback:{type:'string'},improvements:{type:'string'},
      },
      required:[...verbenaCriteria.map(c=>c.key),'zero_reason','general_feedback','improvements'],
      additionalProperties:false,
    },
  };
}

export function validateVerbenaReview(parsed) {
  const zero = parsed.zero_reason;
  if (zero !== '' && !Object.hasOwn(verbenaZeroReasons,zero)) throw Error('Motivo de zeramento inválido.');
  const competencies = {_rubric:VERBENA_RUBRIC,_zero_reason:zero};
  for (const {key,max} of verbenaCriteria) {
    const row = parsed[key];
    if (!row || !Number.isInteger(row.score) || row.score < 0 || row.score > max ||
        (zero && row.score !== 0) || typeof row.comment !== 'string' || row.comment.trim().length < 8) {
      throw Error('Confira a nota e a justificativa do critério '+key.toUpperCase()+'.');
    }
    competencies[key] = {score:row.score,comment:row.comment.trim().slice(0,1200)};
  }
  if (typeof parsed.general_feedback !== 'string' || parsed.general_feedback.trim().length < 15 ||
      typeof parsed.improvements !== 'string') throw Error('Complete o parecer geral.');
  return {competencies,general_feedback:parsed.general_feedback.trim().slice(0,3000),improvements:parsed.improvements.trim().slice(0,2000)};
}

export function verbenaTotal(competencies) {
  if (competencies?._rubric !== VERBENA_RUBRIC) return null;
  const points=verbenaCriteria.map(({key,max})=>{
    const score=competencies[key]?.score;
    return Number.isInteger(score)&&score>=0&&score<=max?score:null;
  });
  return points.includes(null)?null:points.reduce((sum,value)=>sum+value,0);
}
