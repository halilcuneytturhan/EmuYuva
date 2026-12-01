// Ses -> metin ve metin -> rehber taslağı. Anahtarlar yalnız burada.
// Gerekli sırlar: ANTHROPIC_API_KEY, TRANSCRIBE_API_URL, TRANSCRIBE_API_KEY, (ops.) TRANSCRIBE_MODEL
import Anthropic from "npm:@anthropic-ai/sdk@0";
import { z } from "npm:zod@4";
import { zodOutputFormat } from "npm:@anthropic-ai/sdk@0/helpers/zod";
import { admin, cors, json, logEvent, requireUser } from "../_shared/common.ts";

const DraftSchema = z.object({
  title: z.string(),
  summary: z.string(),
  category: z.enum(["konum", "cihaz", "alisveris", "evcil", "rutin", "destek", "iletisim", "genel"]),
  steps: z.array(z.string()),
  open_questions: z.array(z.string()),
  suggested_tasks: z.array(z.object({
    title: z.string(),
    recurrence: z.enum(["once", "daily", "weekly", "monthly"]),
    // Kullanıcı açıkça söylemişse göreli ifade ("yarın", "her pazartesi"); söylememişse boş.
    when_phrase: z.string(),
  })),
});

const SYSTEM = `Sen EmuYuva uygulamasında ev içi bilgiyi düzenli rehbere çeviren bir yardımcısın.
Kullanıcının anlattığı metni Türkçe, kısa ve sıralı adımlara dönüştür.
Kurallar:
- Metinde geçmeyen tarih, kişi adı, telefon numarası, ilaç dozu, güvenlik talimatı veya teknik ayrıntı EKLEME.
- Belirsiz ya da eksik noktaları adımlara uydurma; "open_questions" alanına kullanıcıya sorulacak soru olarak yaz.
- Parola, banka veya kart bilgisi geçiyorsa adımlara koyma; open_questions'a "Bu bilgiyi uygulamaya yazmak yerine güvenli bir yerde saklamayı düşünün" notunu ekle.
- Tıbbi karar verme; yalnız anlatılan düzeni aktar.
- suggested_tasks yalnız metinde tekrar eden ya da yapılması gereken bir iş açıkça geçiyorsa doldurulur; when_phrase metindeki ifadeyi aynen taşır.`;

async function transcribe(audio: Blob, filename: string): Promise<string> {
  const url = Deno.env.get("TRANSCRIBE_API_URL");
  const key = Deno.env.get("TRANSCRIBE_API_KEY");
  if (!url || !key) throw new Error("transcription_not_configured");
  const form = new FormData();
  form.append("file", audio, filename);
  form.append("model", Deno.env.get("TRANSCRIBE_MODEL") ?? "whisper-1");
  form.append("language", "tr");
  const res = await fetch(url, { method: "POST", headers: { Authorization: `Bearer ${key}` }, body: form });
  if (!res.ok) throw new Error(`transcription_upstream_${res.status}`);
  const body = await res.json();
  return String(body.text ?? "").trim();
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const user = await requireUser(req);
  if (!user) return json({ error: "unauthorized" }, 401);

  const body = await req.json().catch(() => ({}));
  const { action, household_id, idempotency_key } = body as Record<string, string>;
  if (!household_id || !idempotency_key || !["transcribe", "draft"].includes(action)) {
    return json({ error: "bad_request" }, 400);
  }
  const db = admin();

  // Servis yapılandırılmamışsa kota tüketmeden açıkça bildir.
  if (action === "draft" && !Deno.env.get("ANTHROPIC_API_KEY")) return json({ error: "ai_not_configured" }, 503);
  if (action === "transcribe" && !Deno.env.get("TRANSCRIBE_API_KEY")) return json({ error: "transcription_not_configured" }, 503);

  const metric = action === "transcribe" ? "transcription_seconds" : "ai_ops";
  const amount = action === "transcribe" ? Math.max(1, Math.min(900, Math.ceil(Number(body.duration_sec) || 60))) : 1;
  const { data: q, error: qErr } = await db.rpc("consume_quota", {
    p_household: household_id, p_user: user.id, p_metric: metric, p_amount: amount,
    p_key: `${user.id}:${idempotency_key}`, p_kind: action,
  });
  if (qErr) return json({ error: qErr.message.includes("forbidden") ? "forbidden" : "server_error" }, 403);
  if (!q.ok) return json({ error: "quota_exceeded" }, 402);
  if (q.replay) {
    if (q.status === "succeeded") return json({ job_id: q.job_id, result: q.result });
    if (q.status === "running") return json({ error: "in_progress" }, 409);
    return json({ error: "failed_retry_with_new_key" }, 409);
  }

  try {
    let result: unknown;
    if (action === "transcribe") {
      const path = String(body.audio_path ?? "");
      if (!path.startsWith(`${user.id}/`)) throw new Error("forbidden_path");
      const { data: blob, error } = await db.storage.from("voice").download(path);
      if (error || !blob) throw new Error("audio_missing");
      const text = await transcribe(blob, path.split("/").pop() ?? "kayit.m4a");
      result = { transcript: text };
      // Başarılı transkripsiyondan sonra ses varsayılan olarak silinir.
      if (body.keep_audio !== true) await db.storage.from("voice").remove([path]);
    } else {
      const transcript = String(body.transcript ?? "").slice(0, 12000);
      if (transcript.trim().length < 10) throw new Error("transcript_too_short");
      const client = new Anthropic();
      const response = await client.messages.parse({
        model: "claude-opus-5-5",
        max_tokens: 16000,
        output_config: { effort: "low", format: zodOutputFormat(DraftSchema) },
        system: SYSTEM,
        messages: [{ role: "user", content: transcript }],
      });
      if (response.stop_reason === "refusal" || !response.parsed_output) throw new Error("ai_refused");
      result = response.parsed_output;
    }
    await db.from("ai_jobs").update({ status: "succeeded", result, finished_at: new Date().toISOString() }).eq("id", q.job_id);
    logEvent("ai_job_ok", { kind: action });
    return json({ job_id: q.job_id, result });
  } catch (e) {
    const code = e instanceof Error ? e.message : "unknown";
    await db.rpc("refund_quota", { p_job: q.job_id, p_metric: metric, p_error: code.slice(0, 60) });
    logEvent("ai_job_failed", { kind: action, code: code.slice(0, 60) });
    return json({ error: code.startsWith("forbidden") ? "forbidden" : "ai_failed" }, 502);
  }
});
