const app = "https://app.boniverso.com.br/";
const brand = "BoniVerso";

export type Target = { kind: "course" | "classroom"; label: string };
export type EnrollmentEmail = {
  delivery_id: string;
  recipient: string;
  student_name: string | null;
  targets: Target[];
};

const entities: Record<string, string> = {
  "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
};
const escapeHtml = (value: string) => value.replace(/[&<>"']/g, (char) => entities[char]);
const clean = (value: string) => value.replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim();

export function enrollmentMessage(row: EnrollmentEmail, senderEmail: string, sandbox = false) {
  const name = row.student_name ? clean(row.student_name) : "";
  const greeting = name ? `Olá, ${name}!` : "Olá!";
  const destinations = row.targets.map(({ kind, label }) =>
    `${kind === "course" ? "Curso" : "Turma"} · ${clean(label)}`
  );
  const heading = "Boas-vindas ao BoniVerso";
  const summary = destinations.length === 1
    ? "Sua matrícula foi confirmada e seu acesso já está liberado."
    : "Suas matrículas foram confirmadas e seus acessos já estão liberados.";
  const instructions = 'Entre com o e-mail cadastrado e abra “Meus estudos”.';
  const footer = "BoniVerso · Prof. Rafa Boni";
  const subject = "Boas-vindas ao BoniVerso | Acesso liberado";

  return {
    sender: { name: brand, email: senderEmail },
    to: [{ email: row.recipient }],
    subject,
    headers: {
      idempotencyKey: row.delivery_id,
      ...(sandbox ? { "X-Sib-Sandbox": "drop" } : {}),
    },
    tags: ["boniverso-matriculas", "bv-enrollment-" + row.delivery_id],
    textContent: [greeting, "", summary, ...destinations, "", instructions, app, "", footer].join("\n"),
    htmlContent: `<!doctype html><html lang="pt-BR"><body style="margin:0;background:#f4f6fa;color:#101d38;font-family:Arial,sans-serif"><div style="max-width:560px;margin:24px auto;padding:28px;background:#fff;border:1px solid #dce2eb;border-radius:14px"><img src="${app}icon-192.png" width="56" height="56" alt="${brand}" style="display:block;border-radius:12px"><h1 style="font-size:25px;color:#18365e">${heading}</h1><p>${escapeHtml(greeting)}</p><p>${summary}</p><ul style="padding-left:22px">${destinations.map((destination) => `<li style="margin-bottom:8px">${escapeHtml(destination)}</li>`).join("")}</ul><p>${instructions}</p><p style="margin:24px 0"><a href="${app}" style="display:inline-block;background:#18365e;color:#fff;text-decoration:none;font-weight:bold;padding:13px 22px;border-radius:8px">Acessar o BoniVerso</a></p><p style="font-size:13px;color:#53657a">${footer}</p></div></body></html>`,
  };
}
