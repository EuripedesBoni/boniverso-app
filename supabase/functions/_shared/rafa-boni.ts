export const model = "gpt-6-luna";
export const criteria = [
  "Adequação ao tema e ao gênero",
  "Estrutura e projeto de texto",
  "Argumentação e repertório sociocultural",
  "Coesão e coerência textual",
  "Domínio da modalidade escrita formal",
];

const guidance = (levels: string) => [
  "Método Rafa Boni para dissertação argumentativa geral. C1 a C5 valem de 0 a 2 cada e somam até 10.",
  levels,
  "C1: delimitação do tema, atendimento ao recorte e defesa de um ponto de vista. Diferencie fuga total, tangenciamento e adequação de gênero. Sinalize ocorrências para o professor e não aplique zeramento global sem regra expressa.",
  "C2: articulação da tese, do desenvolvimento e da conclusão. Considere a progressão do projeto de texto sem exigir número fixo de parágrafos.",
  "C3: razões efetivamente desenvolvidas, pertinência e produtividade de exemplos e repertórios e vínculo com a tese. Não invente fatos ou referências do estudante.",
  "C4: encadeamento lógico, retomadas e uso funcional dos recursos coesivos. Considere as relações dentro e entre parágrafos.",
  "C5: modalidade escrita formal, clareza sintática e recorrência dos desvios. Diferencie erro de escolha de estilo. Não penalize duas vezes a mesma ocorrência.",
  "Só exija proposta de intervenção se a atividade pedir. Fundamente o parecer com trechos reais e indique pontos fortes e até três prioridades de aprendizagem. Preserve a autoria e as notas oficiais para revisão docente.",
].join("\n");

export const rafaBoniGuidance = guidance("Use cinco níveis de desempenho por critério: incipiente (0,4), básico (0,8), em desenvolvimento (1,2), consistente (1,6) e avançado (2,0). Reserve 0 para ausência de evidência avaliável naquele critério. Na escala interna, multiplique por 100.");
export const rafaBoniDissertationGuidance = guidance("Use seis níveis de desempenho por critério: incipiente (0,4), básico (0,8), em desenvolvimento (1,2), em transição para consistente (1,4), consistente (1,6) e avançado (2,0). Atribua 1,4 quando as evidências superarem 1,2 mas ainda não sustentarem 1,6; justifique concretamente. Reserve 0 para ausência de evidência avaliável naquele critério. Na escala interna, multiplique por 100.");

export const fields = ["c1", "c2", "c3", "c4", "c5"];
export const scores = [0, 40, 80, 120, 160, 200];
const scoresForGenre = (genre: string) => genre === "dissertacao" ? [0, 40, 80, 120, 140, 160, 200] : scores;
const criterion = (genre: string) => ({
  type: "object",
  properties: { score: { type: "integer", enum: scoresForGenre(genre) }, comment: { type: "string" } },
  required: ["score", "comment"],
  additionalProperties: false,
});

export const reviewFormatForGenre = (genre: string) => ({
  type: "json_schema",
  name: "boniverso_essay_review",
  strict: true,
  schema: {
    type: "object",
    properties: {
      ...Object.fromEntries(fields.map((field) => [field, criterion(genre)])),
      general_feedback: { type: "string" },
      improvements: { type: "string" },
    },
    required: [...fields, "general_feedback", "improvements"],
    additionalProperties: false,
  },
});

export const reviewFormat = reviewFormatForGenre("enem");

export function readReviewJson(response: {
  status?: string;
  output_text?: string;
  output?: Array<{ content?: Array<{ type: string; text?: string }> }>;
}) {
  if (response.status !== "completed") throw new Error("Resposta incompleta.");
  const raw = response.output_text ??
    response.output?.flatMap((item) => item.content ?? []).find((item) => item.type === "output_text")?.text;
  if (!raw) throw new Error("Parecer ausente.");
  return JSON.parse(raw);
}

export function parseReview(response: Parameters<typeof readReviewJson>[0]) {
  return validateReview(readReviewJson(response), "enem");
}

export function validateReview(parsed: Record<string, any>, genre: string) {
  const competencies: Record<string, { score: number; comment: string }> = {};
  for (const field of fields) {
    const item = parsed[field];
    if (!item || !scoresForGenre(genre).includes(item.score) || typeof item.comment !== "string" || item.comment.trim().length < 8) {
      throw new Error("Critério incompleto.");
    }
    competencies[field] = { score: item.score, comment: item.comment.slice(0, 1200) };
  }
  if (typeof parsed.general_feedback !== "string" || parsed.general_feedback.trim().length < 15 ||
      typeof parsed.improvements !== "string") {
    throw new Error("Parecer incompleto.");
  }
  return {
    competencies,
    general_feedback: parsed.general_feedback.slice(0, 3000),
    improvements: parsed.improvements.slice(0, 2000),
  };
}
