const labels = {
  assistant_identity: "Autorreferência de assistente",
  chat_intro: "Abertura típica de resposta de chat",
  chat_offer: "Oferta de continuar ou reescrever",
};

export function renderAuthorship(host, review) {
  const hasSignals = review?.status === "review" && Array.isArray(review.signals) && review.signals.length > 0;
  host.open = hasSignals;
  host.querySelector("[data-authorship-title]").textContent = hasSignals
    ? "Triagem de autoria · Conferir trechos"
    : "Triagem de autoria";
  const summary = host.querySelector("[data-authorship-summary]");
  const excerpts = host.querySelector("[data-authorship-excerpts]");
  excerpts.replaceChildren();
  excerpts.hidden = true;
  if (review?.status === "no_markers") {
    summary.textContent = "Nenhum marcador explícito foi localizado. A autoria segue indeterminada.";
    return;
  }
  if (review?.status === "unavailable") {
    summary.textContent = "Triagem inconclusiva. Confira a legibilidade e o conteúdo do PDF original.";
    return;
  }
  if (!hasSignals) {
    summary.textContent = "Sem triagem registrada para esta redação.";
    return;
  }

  summary.textContent = review.source === "pdf"
    ? "Confira os possíveis marcadores abaixo no PDF original."
    : "Confira os possíveis marcadores abaixo no texto do estudante.";
  for (const signal of review.signals.slice(0, 3)) {
    if (!signal || typeof signal.excerpt !== "string" || !Object.hasOwn(labels, signal.kind)) continue;
    const item = document.createElement("li");
    item.append(document.createTextNode(labels[signal.kind] + " · "));
    const quote = document.createElement("q");
    quote.textContent = signal.excerpt;
    item.append(quote);
    excerpts.append(item);
  }
  excerpts.hidden = !excerpts.childElementCount;
}
