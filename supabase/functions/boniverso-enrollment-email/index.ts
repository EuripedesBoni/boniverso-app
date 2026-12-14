import { createClient } from "npm:@supabase/supabase-js@2.57.2";
import { enrollmentMessage, type EnrollmentEmail } from "./message.ts";

const domain = "boniverso.com.br";
const reply = (body: object, status = 200) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store" } });

async function send(
  payload: ReturnType<typeof enrollmentMessage>,
  key: string,
): Promise<{ status: number | null; messageId: string | null }> {
  try {
    const response = await fetch("https://api.brevo.com/v3/smtp/email", {
      method: "POST",
      headers: { "api-key": key, Accept: "application/json", "Content-Type": "application/json" },
      body: JSON.stringify(payload),
      signal: AbortSignal.timeout(12000),
      redirect: "error",
    });
    const result = await response.json().catch(() => null);
    // A duplicate idempotency key can indicate a previous successful submission.
    if (!response.ok && result?.code === "duplicate_parameter") {
      return { status: null, messageId: null };
    }
    return {
      status: response.status,
      messageId: response.ok && typeof result?.messageId === "string" ? result.messageId : null,
    };
  } catch {
    return { status: null, messageId: null };
  }
}

type ClaimedEmail = EnrollmentEmail & { attempt: number };

Deno.serve(async (req) => {
  if (req.method !== "POST") return reply({ error: "Método inválido." }, 405);
  const secret = req.headers.get("x-bv-cron");
  if (!secret || !/^[a-f0-9]{64}$/.test(secret)) return reply({ error: "Acesso negado." }, 403);

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: authorized } = await db.rpc("bv_external_cron_authorized", { candidate: secret });
  if (authorized !== true) return reply({ error: "Acesso negado." }, 403);

  const body = await req.json().catch(() => null);
  if (body?.action !== "dispatch" && body?.action !== "sandbox") {
    return reply({ error: "Ação inválida." }, 400);
  }

  const key = Deno.env.get("BREVO_API_KEY")?.trim();
  const { data: sender, error: senderError } = await db.rpc("bv_essay_email_verified_sender", { p_domain: domain });
  if (!key || senderError || !sender?.verified_at || typeof sender?.email !== "string" ||
      !sender.email.toLowerCase().endsWith("@" + domain)) {
    return reply({ error: "Remetente verificado indisponível." }, 503);
  }

  if (body.action === "sandbox") {
    const probe = enrollmentMessage({
      delivery_id: crypto.randomUUID(),
      recipient: "welcome-test@example.com",
      student_name: "Estudante de teste",
      targets: [{ kind: "course", label: "Curso de teste" }, { kind: "classroom", label: "Turma de teste" }],
    }, sender.email, true);
    const result = await send(probe, key);
    const accepted = result.status === 201 && !!result.messageId;
    return reply({ sandbox: true, accepted, provider_status: result.status }, accepted ? 200 : 502);
  }

  const { data, error } = await db.rpc("bv_claim_enrollment_emails");
  if (error || !Array.isArray(data)) return reply({ error: "Fila indisponível." }, 503);
  const rows = data as ClaimedEmail[];

  const results = await Promise.all(rows.map(async (row) => {
    const result = await send(enrollmentMessage(row, sender.email), key);
    const finish = await db.rpc("bv_finish_enrollment_email", {
      p_delivery: row.delivery_id, p_attempt: row.attempt,
      p_status: result.status, p_provider_id: result.messageId,
    });
    return { status: result.status, recorded: !finish.error && finish.data === true };
  }));

  const recorded = results.filter((result) => result.recorded).length;
  const accepted = results.filter(({ status, recorded }) =>
    recorded && status !== null && status >= 200 && status < 300
  ).length;
  return reply({ claimed: rows.length, recorded, accepted }, recorded === rows.length ? 200 : 503);
});
