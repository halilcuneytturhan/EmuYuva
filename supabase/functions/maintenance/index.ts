// Günlük temizlik: sahipsiz dosyalar, yarım ses kayıtları, 30 günlük çöp kutusu,
// yuva silme işleri. Tekrar çalıştırılabilir (idempotent). Sır: CRON_SECRET
import { admin, json, logEvent, safeEqual } from "../_shared/common.ts";

const DAY = 86400_000;

Deno.serve(async (req) => {
  if (!safeEqual(req.headers.get("x-cron-secret") ?? "", Deno.env.get("CRON_SECRET") ?? "\u0000")) return json({ error: "unauthorized" }, 401);
  const db = admin();
  const iso = (ms: number) => new Date(Date.now() - ms).toISOString();
  const report: Record<string, number> = {};

  // 1) Sahipsiz veya başarısız ekler (24 saat)
  const { data: orphans } = await db.from("attachments").select("id, storage_path")
    .or(`guide_id.is.null,status.neq.ready`).lt("created_at", iso(DAY)).limit(500);
  if (orphans?.length) {
    await db.storage.from("attachments").remove(orphans.map((o) => o.storage_path));
    await db.from("attachments").delete().in("id", orphans.map((o) => o.id));
  }
  report.orphans = orphans?.length ?? 0;

  // 2) Yarım kalmış ses kayıtları (24 saat). voice/<user>/<dosya>
  let voice = 0;
  const { data: folders } = await db.storage.from("voice").list("", { limit: 1000 });
  for (const f of folders ?? []) {
    const { data: files } = await db.storage.from("voice").list(f.name, { limit: 1000 });
    const old = (files ?? []).filter((x) => x.created_at && new Date(x.created_at).getTime() < Date.now() - DAY).map((x) => `${f.name}/${x.name}`);
    if (old.length) { await db.storage.from("voice").remove(old); voice += old.length; }
  }
  report.voice = voice;

  // 3) 30 gündür silinmiş rehberler kalıcı silinir (ekleri dahil)
  const { data: trash } = await db.from("guides").select("id").lt("deleted_at", iso(30 * DAY)).limit(500);
  for (const g of trash ?? []) {
    const { data: att } = await db.from("attachments").select("storage_path").eq("guide_id", g.id);
    if (att?.length) await db.storage.from("attachments").remove(att.map((a) => a.storage_path));
    await db.from("guides").delete().eq("id", g.id);
  }
  report.trash = trash?.length ?? 0;

  // 4) Yuva silme işleri: önce dosyalar, sonra satırlar (cascade). Yarıda kalırsa sonraki çalışmada devam eder.
  const { data: jobs } = await db.from("deletion_jobs").select("*").is("done_at", null).eq("kind", "household").limit(20);
  for (const j of jobs ?? []) {
    const { data: files } = await db.storage.from("attachments").list(j.target_id, { limit: 1000 });
    for (const dir of files ?? []) {
      const { data: inner } = await db.storage.from("attachments").list(`${j.target_id}/${dir.name}`);
      if (inner?.length) await db.storage.from("attachments").remove(inner.map((x) => `${j.target_id}/${dir.name}/${x.name}`));
    }
    await db.from("deletion_jobs").update({ step: "files_removed" }).eq("id", j.id);
    await db.from("households").delete().eq("id", j.target_id);
    await db.from("deletion_jobs").update({ step: "done", done_at: new Date().toISOString() }).eq("id", j.id);
  }
  report.households = jobs?.length ?? 0;

  // 5) Gönderilmiş eski bildirimler ve süresi geçmiş devirler
  await db.from("notification_outbox").delete().lt("created_at", iso(14 * DAY));
  await db.from("handovers").update({ status: "expired", resolved_at: new Date().toISOString() })
    .eq("status", "pending").lt("created_at", iso(14 * DAY));

  logEvent("maintenance", report);
  return json(report);
});
