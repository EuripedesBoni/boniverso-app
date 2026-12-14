const emailStates = {
  queued: "Na fila",
  awaiting_confirmation: "Aguardando confirmação do e-mail",
  sending: "Envio em andamento",
  accepted: "Aceito pelo Brevo",
  failed: "Falha no envio",
  unknown: "Envio sem confirmação do Brevo",
  skipped: "Envio dispensado",
};

const formatDate = new Intl.DateTimeFormat("pt-BR", {
  dateStyle: "short",
  timeStyle: "short",
  timeZone: "America/Sao_Paulo",
});

export function attachEnrollmentEmailHistory(db) {
  const details = document.getElementById("enrollmentEmailHistory");
  const refresh = document.getElementById("refreshEnrollmentEmails");
  const more = document.getElementById("moreEnrollmentEmails");
  const status = document.getElementById("enrollmentEmailStatus");
  const history = document.getElementById("enrollmentEmailList");
  let last;
  let loaded = false;

  const line = (tag, value) => {
    const element = document.createElement(tag);
    element.textContent = value;
    return element;
  };

  async function load(append = false) {
    refresh.disabled = more.disabled = true;
    status.textContent = "Consultando envios…";
    try {
      const cursor = append && last ? { p_before: last.created_at, p_before_id: last.id } : {};
      const { data, error } = await db.rpc("bv_enrollment_email_history", cursor);
      if (error) throw error;
      if (!append) history.replaceChildren();
      for (const row of data) {
        const entry = document.createElement("article");
        const attempts = row.attempts === 1 ? "1 tentativa" : row.attempts + " tentativas";
        entry.append(
          line("h3", row.student),
          line("p", row.destinations.join(" / ")),
          line("p", (emailStates[row.state] || row.state) + " · " + attempts),
          line("small", "Matrícula em " + formatDate.format(new Date(row.created_at)) +
            " · Última atualização em " + formatDate.format(new Date(row.updated_at))),
        );
        if (row.provider_status) {
          entry.append(line("p", "Resposta do Brevo: HTTP " + row.provider_status));
        }
        if (row.state === "accepted" || row.state === "unknown" || row.state === "failed") {
          entry.append(line("small", "Referência no Brevo: " + (row.provider_id || "bv-enrollment-" + row.id)));
        }
        history.append(entry);
      }
      last = data.at(-1) || last;
      loaded = true;
      more.hidden = data.length < 25;
      status.textContent = history.childElementCount
        ? history.childElementCount + " registro(s). O status “Aceito pelo Brevo” indica que o provedor recebeu a solicitação de envio."
        : "Ainda não há e-mails de matrícula registrados.";
    } catch {
      status.textContent = "Não foi possível consultar o histórico de e-mails de matrícula.";
    } finally {
      refresh.disabled = more.disabled = false;
    }
  }

  details.addEventListener("toggle", () => {
    if (details.open && !loaded && !refresh.disabled) void load();
  });
  refresh.addEventListener("click", () => void load());
  more.addEventListener("click", () => void load(true));
}
