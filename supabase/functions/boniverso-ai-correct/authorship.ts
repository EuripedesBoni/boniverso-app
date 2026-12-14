const rules = [
  { kind: "assistant_identity", pattern: /^como (?:um[a]? )?(?:modelo (?:de linguagem(?: (?:de|da) (?:IA|inteligência artificial))?|de IA|de inteligência artificial)|IA|inteligência artificial), (?:eu )?(?:não )?(?:posso|consigo|tenho|possuo|fui|sou)\b/iu },
  { kind: "chat_intro", pattern: /^(?:(?:claro|certamente|com certeza)[!.,:] +)?(?:aqui está|aqui vai|segue) (?:uma|a sua|sua|a) redação (?:solicitada|sobre o tema|conforme (?:solicitado|o pedido))/iu },
  { kind: "chat_offer", pattern: /^se (?:você )?(?:quiser|preferir|precisar)[, ]+posso (?:adaptar|reescrever|revisar|ajustar) (?:essa|esta|a sua|sua|a|o seu|seu|o) (?:redação|texto)\b/iu },
] as const;

const maxSignals = 3;
const simplify = (text: string) => text.normalize("NFC").replace(/\s+/gu, " ").trim();

type Signal = { kind: typeof rules[number]["kind"]; excerpt: string };
type Source = "text" | "pdf";

function reviewLines(lines: string[], source: Source, proposalContext: string[]) {
  const references = proposalContext.map((value) => simplify(value).toLocaleLowerCase("pt-BR"));
  const signals: Signal[] = [];
  const seen = new Set<string>();

  for (const line of lines) {
    const normalized = simplify(line);
    for (const { kind, pattern } of rules) {
      const excerpt = normalized.match(pattern)?.[0];
      if (!excerpt) continue;
      const key = excerpt.toLocaleLowerCase("pt-BR");
      if (!seen.has(key) && !references.some((reference) => reference.includes(key))) {
        seen.add(key);
        signals.push({ kind, excerpt });
      }
      break;
    }
    if (signals.length === maxSignals) break;
  }

  return { source, status: signals.length ? "review" : "no_markers", signals };
}

export function reviewTypedAuthorship(body: string, proposalContext: string[]) {
  return reviewLines(body.split(/\r?\n/u), "text", proposalContext);
}

export function reviewPdfAuthorship(value: unknown, proposalContext: string[]) {
  if (value && typeof value === "object" && "readable" in value && value.readable === true &&
      "lines" in value && Array.isArray(value.lines)) {
    const lines = value.lines.slice(0, maxSignals).filter((line): line is string =>
      typeof line === "string" && line.length <= 350
    );
    return reviewLines(lines, "pdf", proposalContext);
  }
  return { source: "pdf", status: "unavailable", signals: [] };
}

export const pdfAuthorshipFields = {
  type: "object",
  properties: {
    readable: { type: "boolean" },
    lines: { type: "array", items: { type: "string" } },
  },
  required: ["readable", "lines"],
  additionalProperties: false,
};

export const pdfAuthorshipGuidance = [
  "Preencha pdf_authorship à parte da correção pedagógica. Procure apenas no PDF redacao.pdf, escrito pelo aluno. Ignore título, proposta, coletânea, critérios, repertório, citações identificadas, falas de personagens e exemplos.",
  "Se puder ler a redação de forma suficiente, use readable=true. Em lines, copie literalmente até três linhas completas que comecem com um resíduo explícito de conversa com um assistente, como 'Como modelo de linguagem,', 'Claro! Aqui está uma redação sobre o tema' ou 'Se quiser, posso reescrever essa redação'. Não complete, recomponha nem invente trechos.",
  "Use lines=[] quando não encontrar esses marcadores ou não conseguir ler o PDF. Não cite dados pessoais. Não estime a autoria, não use frases genéricas ou traços de estilo e não leve o conteúdo de pdf_authorship para as notas, comentários ou parecer geral.",
].join(" ");
