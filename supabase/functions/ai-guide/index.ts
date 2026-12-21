// Ses -> metin ve metin -> rehber taslağı. Anahtar yalnız burada.
// Gerekli sır: GEMINI_API_KEY. (ops.) GEMINI_MODEL
import { z } from "npm:zod@4";
import { admin, cors, json, logEvent, requireUser } from "../_shared/common.ts";

const GEMINI_URL = "https://generativelanguage.googleapis.com/v1beta/models";
const MODEL = () => Deno.env.get("GEMINI_MODEL") ?? "gemini-3.5-flash-lite";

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
Uzunluk (kesin):
- title: en fazla 5 kelime.
- summary: tek cümle, en fazla 15 kelime.
- steps: en fazla 8 adım; her adım tek kısa cümle, en fazla 12 kelime, emir kipiyle ("Kapağı aç.", "Suyu doldur.").
- Açıklama, gerekçe, giriş cümlesi, nezaket ifadesi yazma; yalnız ne yapılacağını yaz.
- open_questions: en fazla 3 kısa soru.
Kurallar:
- Metinde geçmeyen tarih, kişi adı, telefon numarası, ilaç dozu, güvenlik talimatı veya teknik ayrıntı EKLEME.
- Belirsiz ya da eksik noktaları adımlara uydurma; "open_questions" alanına kullanıcıya sorulacak soru olarak yaz.
- Parola, banka veya kart bilgisi geçiyorsa adımlara koyma; open_questions'a "Bu bilgiyi uygulamaya yazmak yerine güvenli bir yerde saklamayı düşünün" notunu ekle.
- Tıbbi karar verme; yalnız anlatılan düzeni aktar.
- suggested_tasks yalnız metinde tekrar eden ya da yapılması gereken bir iş açıkça geçiyorsa doldurulur; when_phrase metindeki ifadeyi aynen taşır.`;

const AUDIO_MIME: Record<string, string> = {
  m4a: "audio/mp4", mp4: "audio/mp4", aac: "audio/aac", mp3: "audio/mpeg", wav: "audio/wav",
};

async function gemini(body: unknown): Promise<string> {
  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) throw new Error("ai_not_configured");
  const res = await fetch(`${GEMINI_URL}/${MODEL()}:generateContent`, {
    method: "POST",
    signal: AbortSignal.timeout(60_000),
    headers: { "Content-Type": "application/json", "x-goog-api-key": key },
    body: JSON.stringify(body),
  });
  if (!res.ok) throw new Error(`ai_upstream_${res.status}`);
  const data = await res.json();
  const cand = data.candidates?.[0];
  if (!cand || cand.finishReason === "SAFETY" || cand.finishReason === "PROHIBITED_CONTENT") throw new Error("ai_refused");
  return (cand.content?.parts ?? []).map((p: { text?: string }) => p.text ?? "").join("").trim();
}

async function transcribe(audio: Blob, filename: string): Promise<string> {
  const ext = filename.split(".").pop()?.toLowerCase() ?? "m4a";
  const bytes = new Uint8Array(await audio.arrayBuffer());
  let bin = "";
  for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return await gemini({
    contents: [{ role: "user", parts: [
      { inline_data: { mime_type: AUDIO_MIME[ext] ?? "audio/mp4", data: btoa(bin) } },
      { text: "Bu ses kaydını Türkçe olarak, söylendiği gibi yazıya dök. Yalnız konuşulan metni ver; yorum, başlık veya açıklama ekleme." },
    ] }],
    generationConfig: { temperature: 0 },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const user = await requireUser(req);
  if (!user) return json({ error: "unauthorized" }, 401);
  // Hesapsız kullanıcı sınırsız açılabilir; ücretli yapay zekâ kotası böyle aşılmasın.
  if (user.anonymous) return json({ error: "account_required" }, 403);

  const body = await req.json().catch(() => ({}));
  const { action, household_id, idempotency_key } = body as Record<string, string>;
  if (!household_id || !idempotency_key || !["transcribe", "draft"].includes(action)) {
    return json({ error: "bad_request" }, 400);
  }
  const db = admin();

  // Servis yapılandırılmamışsa kota tüketmeden açıkça bildir.
  if (!Deno.env.get("GEMINI_API_KEY")) return json({ error: "ai_not_configured" }, 503);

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
      const text = await gemini({
        system_instruction: { parts: [{ text: SYSTEM }] },
        contents: [{ role: "user", parts: [{ text: transcript }] }],
        generationConfig: {
          temperature: 0.2,
          responseMimeType: "application/json",
          responseJsonSchema: z.toJSONSchema(DraftSchema),
        },
      });
      let parsed: unknown;
      try { parsed = JSON.parse(text); } catch { throw new Error("ai_bad_output"); }
      const check = DraftSchema.safeParse(parsed);
      if (!check.success) throw new Error("ai_bad_output");
      // Model sınırı aşarsa yine kısa kalsın.
      const d = check.data;
      result = {
        ...d,
        steps: d.steps.filter((x) => x.trim()).slice(0, 8),
        open_questions: d.open_questions.filter((x) => x.trim()).slice(0, 3),
        suggested_tasks: d.suggested_tasks.slice(0, 5),
      };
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
