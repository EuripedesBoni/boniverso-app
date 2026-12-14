import { reviewPdfAuthorship, reviewTypedAuthorship } from "../supabase/functions/boniverso-ai-correct/authorship.ts";
import { parseReview, reviewFormat, reviewFormatForGenre, validateReview } from "../supabase/functions/_shared/rafa-boni.ts";

function strictEqual(actual: unknown, expected: unknown) {
  if (!Object.is(actual, expected)) throw new Error(`Expected ${expected}, got ${actual}`);
}

function deepStrictEqual(actual: unknown, expected: unknown) {
  strictEqual(JSON.stringify(actual), JSON.stringify(expected));
}

function throws(action: () => unknown) {
  try {
    action();
  } catch {
    return;
  }
  throw new Error("Expected validation to fail");
}


Deno.test("plain text surfaces an explicit chat marker with a matching excerpt", () => {
  const result = reviewTypedAuthorship("Claro! Aqui está uma redação sobre o tema.\nA tecnologia afeta a sociedade.", []);
  deepStrictEqual(result, {
    source: "text",
    status: "review",
    signals: [{ kind: "chat_intro", excerpt: "Claro! Aqui está uma redação sobre o tema" }],
  });
});

Deno.test("academic style and attributed quotations are not treated as chat markers", () => {
  const text = [
    "No contexto contemporâneo, é necessário discutir o uso da inteligência artificial na escola.",
    "Como modelo de linguagem, o sistema apresenta limitações.",
    "“Como modelo de linguagem, não posso continuar”, respondeu o robô.",
    "Em suma, portanto, cabem ações educativas.",
  ].join("\n");
  strictEqual(reviewTypedAuthorship(text, []).status, "no_markers");
  const quotedPrompt = "Como modelo de linguagem, não posso";
  strictEqual(reviewTypedAuthorship(quotedPrompt, ["Exemplo para debate: " + quotedPrompt]).status, "no_markers");
});

Deno.test("a PDF claim requires machine-readable marker text and sufficient legibility", () => {
  strictEqual(reviewPdfAuthorship(null, []).status, "unavailable");
  strictEqual(reviewPdfAuthorship({ readable: false, lines: ["Como modelo de linguagem, não posso"] }, []).status, "unavailable");
  strictEqual(reviewPdfAuthorship({ readable: true, lines: ["A escrita é formal.", 43] }, []).status, "no_markers");
  deepStrictEqual(reviewPdfAuthorship({
    readable: true,
    lines: ["Como modelo de linguagem, não posso", "Como modelo de linguagem, não posso"],
  }, []), {
    source: "pdf",
    status: "review",
    signals: [{ kind: "assistant_identity", excerpt: "Como modelo de linguagem, não posso" }],
  });
});

Deno.test("the optional PDF fields do not become part of the grade or change either scale", () => {
  const note = { score: 140, comment: "Fundamentação textual." };
  const parsed = {
    c1: note, c2: note, c3: note, c4: note, c5: note,
    general_feedback: "Parecer pedagógico privado.", improvements: "Exercícios de coesão.",
    pdf_authorship: { readable: true, lines: ["Como modelo de linguagem, não posso"] },
  };
  const draft = validateReview(parsed, "dissertacao");
  strictEqual(draft.competencies.c1.score, 140);
  strictEqual("pdf_authorship" in draft, false);
  throws(() => validateReview(parsed, "enem"));
  throws(() => parseReview({ status: "completed", output_text: JSON.stringify(parsed) }));
  strictEqual(Reflect.get(reviewFormat.schema.properties, "c1").properties.score.enum.includes(140), false);
  strictEqual(Reflect.get(reviewFormatForGenre("dissertacao").schema.properties, "c1").properties.score.enum.includes(140), true);
});
