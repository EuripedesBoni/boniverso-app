import { createClient } from "npm:@supabase/supabase-js@2.57.2";

const domain = "boniverso.com.br";
const app = "https://app.boniverso.com.br/";
const brevo = "https://api.brevo.com/v3/";
const escapeHtml = (value: string) => value.replace(/[&<>"\']/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;","\"":"&quot;","\'":"&#39;"}[c] || c));
const uuid = /^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/i;
const reply = (body: object, status = 200) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store" } });

Deno.serve(async (req) => {
  if (req.method !== "POST") return reply({ error: "Método inválido." }, 405);
  const secret = req.headers.get("x-bv-cron");
  if (!secret || !/^[a-f0-9]{64}$/.test(secret)) return reply({ error: "Acesso negado." }, 403);
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
  const { data: authorized } = await db.rpc("bv_external_cron_authorized", { candidate: secret });
  if (authorized !== true) return reply({ error: "Acesso negado." }, 403);
  const request = await req.json().catch(() => null);
  if (!request || !["domain", "dispatch", "events"].includes(request.action) ||
      (request.notice_id && !uuid.test(request.notice_id))) {
    return reply({ error: "Ação inválida." }, 400);
  }

  const key = Deno.env.get("BREVO_API_KEY");
  const domainKey = Deno.env.get("BREVO_DOMAIN_API_KEY")?.trim();
  const previousSender = Deno.env.get("BREVO_SENDER_EMAIL")?.trim();
  const { data: savedSender, error: senderError } = await db.rpc("bv_essay_email_verified_sender", { p_domain: domain });
  if (senderError) return reply({ error: "Configuração do remetente indisponível." }, 503);
  const email = Deno.env.get("BREVO_NOTICES_SENDER_EMAIL")?.trim() || savedSender?.email || previousSender;
  const name = "BoniVerso";
  const verifiedInDashboard = !!email && email.toLowerCase() === savedSender?.email && !!savedSender?.verified_at;
  // Do not disclose personal mailboxes in institutional notices.
  const replyTo = verifiedInDashboard && previousSender && previousSender.toLowerCase().endsWith("@"+domain) && previousSender.toLowerCase() !== email.toLowerCase()
    ? { email: previousSender, name: "BoniVerso" } : undefined;
  if (!key || !email || !name) return reply({ configured: false }, 503);
  const headers = { "api-key": key, Accept: "application/json", "Content-Type": "application/json" };
  const fetchBrevo = (path: string, init?: RequestInit) =>
    fetch(brevo + path, { headers, signal: AbortSignal.timeout(12000), ...init });

  try {
    if (request.action === "events") {
      if (!uuid.test(request.notice_id || "")) return reply({ error: "Aviso obrigatório." }, 400);
      const query = new URLSearchParams({ days: "7", limit: "100" });
      if (typeof request.message_id === "string" && request.message_id.length > 0 && request.message_id.length <= 512) query.set("messageId", request.message_id);
      else query.set("tags", JSON.stringify(["bv-" + request.notice_id]));
      const response = await fetchBrevo("smtp/statistics/events?" + query);
      if (!response.ok) return reply({ provider_status: response.status }, 502);
      const data = await response.json();
      const counts: Record<string, number> = {};
      for (const event of data.events || []) counts[event.event] = (counts[event.event] || 0) + 1;
      return reply({ provider_status: response.status, events: counts });
    }

    const domainResponse = await fetchBrevo("senders/domains/" + domain, {
      headers: { ...headers, "api-key": domainKey || key },
    });
    const configuration = await domainResponse.json().catch(() => ({}));
    const ipDenied = typeof configuration.message === "string" &&
      /unauthori[sz]ed.*\bip\b|\bip\b.*(?:not authori[sz]ed|whitelist|allowlist|not recogni[sz]ed)/i.test(configuration.message);
    const senderMatches = email.toLowerCase().split("@").at(-1) === domain;
    // The send-only key cannot read Domains. Honor the existing, explicitly verified sender in that case.
    const useDashboardVerification = !domainKey && domainResponse.status === 403 &&
      configuration.code === "permission_denied" && verifiedInDashboard;
    const status = {
      domain, sender: email, sender_matches_domain: senderMatches, provider_status: domainResponse.status,
      verified: domainResponse.ok ? configuration.verified === true : useDashboardVerification ? true : null,
      authenticated: domainResponse.ok ? configuration.authenticated === true : useDashboardVerification ? true : null,
      verification_source: domainResponse.ok ? "brevo_api" : useDashboardVerification ? "brevo_dashboard" : null,
      provider_error: domainResponse.ok ? null : ipDenied ? "unauthorized_ip" :
        configuration.code === "permission_denied" ? "domain_read_permission_denied" : "domain_lookup_denied",
      dns: Object.fromEntries(Object.entries(configuration.dns_records || {}).map(
        ([record, value]) => [record, (value as { status?: boolean })?.status === true])),
    };
    if (request.action === "domain") return reply(status);
    if (!status.verified || !status.authenticated || !senderMatches) return reply(status, 409);

    const { data: rows, error } = await db.rpc("bv_essay_email_claim", { p_notice_id: request.notice_id || null });
    if (error) return reply({ error: "Fila indisponível." }, 503);
    const results = await Promise.all(rows.map(async (row: {
      delivery_id: string; notice_id: string; recipient: string; event_type: string;
      assignment_title: string; due_at: string | null; has_pdf: boolean;
    }) => {
      let providerStatus: number | null = null;
      let messageId: string | null = null;
      try {
        const feedback = row.event_type === "feedback_published";
        const updated = row.event_type === "proposal_updated";
        const retry = row.event_type === "essay_retry_opened";
        const questionBank = row.event_type === "question_bank_available";
        const destination = questionBank ? app + "questoes-v2.html" : retry ? app + "?pagina=redacoes" : app;
        const courseNotice = ["lesson_new", "repertoire_new", "question_bank_available"].includes(row.event_type);
        const subject = courseNotice ? row.assignment_title + " · BoniVerso" : row.assignment_title + (retry ? " · novo envio autorizado" : feedback ? " · correção disponível" : updated ? " · proposta atualizada" : " disponível no BoniVerso");
        const lines = ["Olá!", "", courseNotice
          ? "O professor disponibilizou ou atualizou conteúdo do seu curso ou turma. Confira na plataforma."
          : retry
          ? "Você recebeu uma nova tentativa para " + row.assignment_title + ". Acesse Minhas redações com sua conta para enviar."
          : feedback
          ? "O professor liberou sua devolutiva de " + row.assignment_title + "."
          : "A proposta " + row.assignment_title + (updated ? " foi atualizada." : " já está disponível no BoniVerso.")];
        if (questionBank) {
          const { data: notice, error: noticeError } = await db.from("boniverso_notices")
            .select("body, event_type, audience, course_id").eq("id", row.notice_id).maybeSingle();
          if (noticeError || notice?.event_type !== "question_bank_available" ||
              notice?.audience !== "course" || !notice?.course_id ||
              typeof notice?.body !== "string" || !notice.body.trim()) {
            throw new Error("Comunicado de curso indisponível.");
          }
          lines.splice(2, 1, ...notice.body.split(/\r?\n/).filter(line => line.trim()));
        }
        if (!feedback && !retry && row.has_pdf) lines.push("Na plataforma, você pode consultar o PDF da proposta e enviar a redação.");
        if (!feedback && !retry && row.due_at) {
          lines.push("Prazo (horário de Brasília): " + new Intl.DateTimeFormat("pt-BR", {
            timeZone: "America/Sao_Paulo", dateStyle: "short", timeStyle: "short",
          }).format(new Date(row.due_at)));
        }
        lines.push("", "Acesse com a sua conta: " + destination, "", "BoniVerso · Prof. Rafa Boni");
        const response = await fetchBrevo("smtp/email", {
          method: "POST", body: JSON.stringify({
            sender: { email, name }, to: [{ email: row.recipient }], subject, replyTo,
            textContent: lines.join("\n"),
            htmlContent: `<html lang="pt-BR"><body style="margin:0;background:#f4f6fa;font-family:Arial,sans-serif;color:#101d38"><div style="max-width:600px;margin:24px auto;background:#fff;border:1px solid #dce2eb;border-radius:12px;padding:28px"><img src="${app}icon-192.png" width="64" height="64" alt="BoniVerso" style="display:block;border-radius:12px;margin-bottom:16px"><h2>${escapeHtml(subject)}</h2>${lines.slice(0,-4).filter(Boolean).map(line=>`<p>${escapeHtml(line)}</p>`).join("")}<p><a href="${destination}" style="display:inline-block;background:#101d38;color:white;text-decoration:none;padding:12px 20px;border-radius:8px">Acessar BoniVerso</a></p><p style="color:#57647a;font-size:13px">BoniVerso · Prof. Rafa Boni</p></div></body></html>`,
            tags: [courseNotice ? "boniverso-cursos" : "boniverso-redacoes", "bv-" + row.notice_id],
          }),
        });
        providerStatus = response.status;
        if (response.ok) messageId = (await response.json().catch(() => ({}))).messageId || null;
      } catch {
        // An ambiguous provider response requires reconciliation before any resend.
      }
      const { data, error } = await db.rpc("bv_essay_email_finish", {
        p_delivery_id: row.delivery_id, p_status: providerStatus, p_message_id: messageId,
      });
      return { provider_status: providerStatus, recorded: !error && data === true };
    }));
    return reply({ claimed: rows.length, results });
  } catch {
    return reply({ error: "A Brevo não respondeu à consulta." }, 502);
  }
});
