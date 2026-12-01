// Hesap silme. Kullanıcı sahibi olduğu yuvalar için önce sahipliği devretmeli
// veya yuvayı silmeyi seçmelidir. İşlem tekrar denenebilir.
// Not: Mağaza aboneliği otomatik iptal EDİLMEZ; istemci kullanıcıyı uyarır.
import { admin, cors, json, logEvent, requireUser } from "../_shared/common.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  const user = await requireUser(req);
  if (!user) return json({ error: "unauthorized" }, 401);
  const db = admin();
  const { delete_households = [] } = await req.json().catch(() => ({}));

  const { data: owned } = await db.from("households").select("id").eq("owner_id", user.id).is("deleting_at", null);
  const toDelete = new Set<string>(delete_households);
  const blockers = (owned ?? []).filter((h) => !toDelete.has(h.id));
  if (blockers.length) return json({ error: "owner_must_transfer", households: blockers.map((h) => h.id) }, 409);

  await db.from("deletion_jobs").upsert({ kind: "account", target_id: user.id, requested_by: user.id, step: "started" }, { onConflict: "kind,target_id" });
  for (const h of owned ?? []) {
    await db.from("households").update({ deleting_at: new Date().toISOString() }).eq("id", h.id);
    await db.from("deletion_jobs").upsert({ kind: "household", target_id: h.id, requested_by: user.id }, { onConflict: "kind,target_id" });
    await db.from("household_members").delete().eq("household_id", h.id).neq("user_id", user.id);
  }
  // Diğer yuvalardaki üyelikler: özel içerik silinir, ortak içerik yuvada kalır
  const { data: memberships } = await db.from("household_members").select("household_id").eq("user_id", user.id);
  for (const m of memberships ?? []) {
    if ((owned ?? []).some((h) => h.id === m.household_id)) continue;
    await db.from("guides").update({ deleted_at: new Date().toISOString() }).eq("household_id", m.household_id).eq("created_by", user.id).neq("visibility", "household");
    await db.from("task_occurrences").update({ assignee_id: null }).eq("household_id", m.household_id).eq("assignee_id", user.id).in("status", ["open", "in_progress"]);
  }
  const { data: voice } = await db.storage.from("voice").list(user.id);
  if (voice?.length) await db.storage.from("voice").remove(voice.map((v) => `${user.id}/${v.name}`));

  // Sahip olduğu yuvalar bekleyen silme işindeyken households.owner_id RESTRICT olduğu için
  // auth kullanıcısı silinemez; o yuvalar hemen burada silinir.
  for (const h of owned ?? []) await db.from("households").delete().eq("id", h.id);
  const { error } = await db.auth.admin.deleteUser(user.id);
  if (error) { logEvent("account_delete_failed", { code: error.message.slice(0, 60) }); return json({ error: "retry" }, 500); }
  await db.from("deletion_jobs").update({ step: "done", done_at: new Date().toISOString() }).eq("kind", "account").eq("target_id", user.id);
  logEvent("account_deleted");
  return json({ ok: true });
});
