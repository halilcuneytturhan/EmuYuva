// notification_outbox kuyruğunu FCM HTTP v1 ile gönderir (iOS'ta APNs, Firebase üzerinden).
// Zamanlayıcıyla (pg_cron / Supabase Scheduled) her dakika çağrılır.
// Sırlar: FCM_SERVICE_ACCOUNT_JSON, CRON_SECRET
import { admin, json, logEvent, safeEqual } from "../_shared/common.ts";

const PREF_KEY: Record<string, string> = {
  assigned: "assignments", handover_request: "handovers", handover_result: "handovers",
  trial: "trials", feedback: "feedback", reminder: "task_reminders",
};

async function accessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const enc = (o: unknown) => btoa(JSON.stringify(o)).replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_");
  const unsigned = `${enc({ alg: "RS256", typ: "JWT" })}.${enc({
    iss: sa.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 3600,
  })}`;
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s/g, "");
  const key = await crypto.subtle.importKey("pkcs8", Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned)));
  const jwt = `${unsigned}.${btoa(String.fromCharCode(...sig)).replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_")}`;
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
  });
  return (await res.json()).access_token;
}

function inQuietHours(start: string | null, end: string | null, tz: string): boolean {
  if (!start || !end) return false;
  const hm = new Intl.DateTimeFormat("en-GB", { timeZone: tz, hour: "2-digit", minute: "2-digit", hour12: false }).format(new Date());
  return start <= end ? hm >= start.slice(0, 5) && hm < end.slice(0, 5) : hm >= start.slice(0, 5) || hm < end.slice(0, 5);
}

Deno.serve(async (req) => {
  if (!safeEqual(req.headers.get("x-cron-secret") ?? "", Deno.env.get("CRON_SECRET") ?? "\u0000")) return json({ error: "unauthorized" }, 401);
  const saRaw = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON");
  if (!saRaw) return json({ error: "fcm_not_configured" }, 503);
  const sa = JSON.parse(saRaw);
  const db = admin();
  const { data: items } = await db.from("notification_outbox").select("*").is("sent_at", null).lt("attempts", 5).order("id").limit(200);
  if (!items?.length) return json({ sent: 0 });
  const token = await accessToken(sa);
  let sent = 0;
  for (const n of items) {
    const { data: prefs } = await db.from("notification_prefs").select("*").eq("user_id", n.user_id).maybeSingle();
    const key = PREF_KEY[n.kind];
    if (prefs && key && prefs[key] === false) { await db.from("notification_outbox").update({ sent_at: new Date().toISOString() }).eq("id", n.id); continue; }
    if (prefs && inQuietHours(prefs.quiet_start, prefs.quiet_end, prefs.timezone)) continue; // sessiz saat bitince gider
    // Kullanıcı hâlâ yuvada mı? Değilse gönderme.
    if (n.household_id) {
      const { count } = await db.from("household_members").select("*", { count: "exact", head: true }).eq("household_id", n.household_id).eq("user_id", n.user_id);
      if (!count) { await db.from("notification_outbox").update({ sent_at: new Date().toISOString() }).eq("id", n.id); continue; }
    }
    const { data: devices } = await db.from("devices").select("push_token").eq("user_id", n.user_id);
    let retry = false;
    for (const d of devices ?? []) {
      // Kilit ekranında hassas içerik yok: gövdeye rehber metni konmaz, yalnız genel başlık.
      const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: "POST", headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
        body: JSON.stringify({ message: {
          token: d.push_token,
          notification: { title: n.title, body: "Ayrıntılar için EmuYuva'yı aç" },
          data: { route: n.route, household_id: n.household_id ?? "", kind: n.kind },
          apns: { payload: { aps: { "mutable-content": 1 } } },
        } }),
      });
      if (res.status === 404 || res.status === 400) await db.from("devices").delete().eq("push_token", d.push_token);
      else if (res.status === 429 || res.status >= 500) retry = true; // geçici hata: sonraki çalışmada tekrar
    }
    if (retry) {
      // sent_at boş kalır; attempts 5'e ulaşınca kuyruk bırakır.
      await db.from("notification_outbox").update({ attempts: n.attempts + 1 }).eq("id", n.id);
      continue;
    }
    await db.from("notification_outbox").update({ sent_at: new Date().toISOString(), attempts: n.attempts + 1 }).eq("id", n.id);
    sent++;
  }
  logEvent("push_dispatch", { sent });
  return json({ sent });
});
