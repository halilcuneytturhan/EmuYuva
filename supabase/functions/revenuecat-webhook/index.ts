// RevenueCat webhook. RevenueCat, panelde tanımlanan Authorization başlığını gönderir;
// bunu sabit zamanlı karşılaştırırız (REVENUECAT_WEBHOOK_AUTH). Olaylar event.id ile
// tekilleştirilir, event_timestamp_ms ile eski olaylar yeni durumu ezmez.
// Hak, RevenueCat REST API'den (REVENUECAT_SECRET_API_KEY) tekrar okunarak doğrulanır.
import { admin, json, logEvent, safeEqual } from "../_shared/common.ts";

const ENTITLEMENT = Deno.env.get("REVENUECAT_ENTITLEMENT_ID") ?? "family";

type Status = "active" | "grace" | "billing_issue" | "expired" | "cancelled" | "refunded";

async function fetchSubscriber(appUserId: string) {
  const key = Deno.env.get("REVENUECAT_SECRET_API_KEY");
  if (!key) return null;
  const res = await fetch(`https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(appUserId)}`, {
    headers: { Authorization: `Bearer ${key}` },
  });
  if (!res.ok) throw new Error(`rc_${res.status}`);
  return (await res.json()).subscriber;
}

function statusFromEvent(type: string): Status | null {
  switch (type) {
    case "INITIAL_PURCHASE": case "RENEWAL": case "UNCANCELLATION": case "PRODUCT_CHANGE":
    case "SUBSCRIPTION_EXTENDED": case "TEMPORARY_ENTITLEMENT_GRANT": return "active";
    case "CANCELLATION": return "cancelled";       // süre sonuna kadar erişim sürer
    case "BILLING_ISSUE": return "billing_issue";
    case "EXPIRATION": return "expired";
    case "REFUND": return "refunded";
    default: return null;
  }
}

const UUID = /^[0-9a-f-]{36}$/;
const live = (d?: string | null) => !d || new Date(d) > new Date();

/**
 * Satın alma başka hesaba taşındı (ör. uygulama silinip hesapsız yeniden başlandı, sonra
 * "geri yükle" dendi). Bu olayda app_user_id yoktur; hak eski kullanıcıdan yenisine geçer.
 */
async function transfer(from: string[], to: string[], eventAt: string) {
  const db = admin();
  const { data: old, error: readErr } = from.length
    ? await db.from("entitlements").select("plan, status, product_id, expires_at").in("user_id", from).eq("plan", "family")
      .order("expires_at", { ascending: false }).limit(1)
    : { data: [], error: null };
  if (readErr) throw readErr;
  for (const userId of to) {
    const sub = await fetchSubscriber(userId);
    const ent = sub?.entitlements?.[ENTITLEMENT];
    // Anahtar varsa RevenueCat kaydı esas alınır; yoksa eski kullanıcının hakkı taşınır.
    const row = sub
      ? (ent && live(ent.expires_date) ? { plan: "family", status: "active", product_id: ent.product_identifier, expires_at: ent.expires_date } : null)
      : old?.[0];
    if (!row) continue;
    const { error } = await db.from("entitlements").upsert({ ...row, user_id: userId, last_event_at: eventAt, updated_at: new Date().toISOString() });
    if (error) throw error;
  }
  if (!from.length) return;
  const { error: offErr } = await db.from("entitlements")
    .update({ plan: "free", status: "expired", last_event_at: eventAt, updated_at: new Date().toISOString() }).in("user_id", from);
  if (offErr) throw offErr;
  // Eski bağ kalırsa yeni sahip aynı yuvaya bağlanamaz (household_has_subscription).
  const { error: linkErr } = await db.from("household_subscriptions").delete().in("purchaser_id", from);
  if (linkErr) throw linkErr;
}

Deno.serve(async (req) => {
  const expected = Deno.env.get("REVENUECAT_WEBHOOK_AUTH");
  if (!expected) return json({ error: "not_configured" }, 503);
  if (!safeEqual(req.headers.get("Authorization") ?? "", expected)) return json({ error: "unauthorized" }, 401);

  const payload = await req.json();
  const ev = payload.event ?? {};
  const db = admin();
  const eventId = String(ev.id);
  // Olay yalnız başarıyla işlendikten sonra kaydedilir; aksi halde RevenueCat'in yeniden
  // denemesi "tekrar" sanılıp atlanır ve ödeme kaybolurdu.
  const { data: seen, error: seenErr } = await db.from("webhook_events").select("event_id").eq("event_id", eventId).maybeSingle();
  if (seenErr) return json({ error: "db" }, 500);
  if (seen) return json({ ok: true, duplicate: true });
  const markDone = async () => {
    const { error } = await db.from("webhook_events").insert({ event_id: eventId, payload });
    if (error && error.code !== "23505") throw error;
  };

  const eventAt = new Date(Number(ev.event_timestamp_ms) || Date.now()).toISOString();

  // Paneldeki "Send test event": uydurma kullanıcıyla gelir, hak yazılmaz.
  if (ev.type === "TEST") { await markDone(); return json({ ok: true, test: true }); }

  if (ev.type === "TRANSFER") {
    const ids = (v: unknown) => (Array.isArray(v) ? v : []).filter((x): x is string => typeof x === "string" && UUID.test(x));
    const to = ids(ev.transferred_to);
    try {
      await transfer(ids(ev.transferred_from).filter((x) => !to.includes(x)), to, eventAt);
      await markDone();
    } catch (e) {
      logEvent("rc_transfer_failed", { code: String((e as { code?: string }).code ?? e).slice(0, 60) });
      return json({ error: "transfer_failed" }, 500); // RevenueCat yeniden dener
    }
    logEvent("rc_event", { type: ev.type });
    return json({ ok: true });
  }

  const userId: string = ev.app_user_id;
  if (!UUID.test(userId ?? "")) { await markDone(); return json({ ok: true, ignored: "anonymous_user" }); }

  let status = statusFromEvent(ev.type);
  let expiresAt: string | null = ev.expiration_at_ms ? new Date(Number(ev.expiration_at_ms)).toISOString() : null;
  let productId: string | null = ev.product_id ?? null;

  // Kaynağı doğrula: RevenueCat'in güncel abone kaydı esas alınır.
  try {
    const sub = await fetchSubscriber(userId);
    const ent = sub?.entitlements?.[ENTITLEMENT];
    if (ent) {
      expiresAt = ent.expires_date;
      productId = ent.product_identifier;
      const grace = ent.grace_period_expires_date && new Date(ent.grace_period_expires_date) > new Date();
      status = live(ent.expires_date) ? (status === "billing_issue" ? "billing_issue" : (status === "cancelled" ? "cancelled" : "active"))
        : grace ? "grace" : (status === "refunded" ? "refunded" : "expired");
    } else if (sub) {
      status = status === "refunded" ? "refunded" : "expired";
    }
  } catch (e) {
    logEvent("rc_verify_failed", { code: String(e) });
    return json({ error: "verify_failed" }, 500); // RevenueCat yeniden dener
  }
  if (!status) { await markDone(); return json({ ok: true, ignored: ev.type }); }

  const { data: existing } = await db.from("entitlements").select("last_event_at").eq("user_id", userId).maybeSingle();
  if (existing?.last_event_at && existing.last_event_at > eventAt) { await markDone(); return json({ ok: true, stale: true }); }

  // "cancelled" erişimi süre sonuna kadar korur; plan family kalır, household_plan expires_at'e bakar.
  const plan = ["active", "grace", "billing_issue", "cancelled"].includes(status) ? "family" : "free";
  const { error: upErr } = await db.from("entitlements").upsert({
    user_id: userId, plan, status: status === "cancelled" ? "active" : status, product_id: productId,
    expires_at: expiresAt, last_event_at: eventAt, updated_at: new Date().toISOString(),
  });
  // Hesap silinmiş: yazılacak kullanıcı yok, yeniden denemek de sonucu değiştirmez.
  if (upErr?.code === "23503") { await markDone(); return json({ ok: true, ignored: "unknown_user" }); }
  if (upErr) {
    logEvent("rc_upsert_failed", { code: upErr.code });
    return json({ error: "db" }, 500); // RevenueCat yeniden dener
  }
  try { await markDone(); } catch { /* hak yazıldı; tekrar işlemek zararsız */ }
  logEvent("rc_event", { type: ev.type, status });
  return json({ ok: true });
});
