// Uçtan uca akış testi — yerel Supabase yığınına (supabase start) karşı çalışır.
// Gerçek Auth, PostgREST, Storage ve Edge Functions kullanılır.
//   SUPABASE_URL=... SUPABASE_ANON_KEY=... SUPABASE_SERVICE_ROLE_KEY=... WEBHOOK_AUTH=... deno run -A supabase/tests/e2e.ts
// Canlı projeye karşı ÇALIŞTIRMAYIN: test kullanıcıları oluşturur ve siler.
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";

const url = Deno.env.get("SUPABASE_URL")!;
const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const admin = createClient(url, service, { auth: { persistSession: false } });

let passed = 0;
function ok(cond: unknown, name: string) {
  if (!cond) throw new Error(`BAŞARISIZ: ${name}`);
  passed++;
  console.log(`  ✓ ${name}`);
}
async function expectErr(p: PromiseLike<{ error: unknown }>, needle: string, name: string) {
  const { error } = await p;
  ok(error && JSON.stringify(error).includes(needle), name);
}

async function user(email: string, name: string): Promise<{ id: string; c: SupabaseClient }> {
  const { data, error } = await admin.auth.admin.createUser({ email, password: "Parola-12345", email_confirm: true, user_metadata: { display_name: name } });
  if (error) throw error;
  const c = createClient(url, anon, { auth: { persistSession: false } });
  const { error: e2 } = await c.auth.signInWithPassword({ email, password: "Parola-12345" });
  if (e2) throw e2;
  return { id: data.user.id, c };
}

const stamp = Date.now();
const A = await user(`ayse+${stamp}@example.com`, "Ayşe");
const B = await user(`mehmet+${stamp}@example.com`, "Mehmet");
const C = await user(`yabanci+${stamp}@example.com`, "Yabancı");

console.log("1) Yuva, davet, katılım");
const { data: h } = await A.c.rpc("create_household", { p_name: "Test Evi", p_timezone: "Europe/Istanbul" });
ok(h, "yuva oluşturuldu");
const { data: code } = await A.c.rpc("create_invite", { p_household: h, p_role: "member", p_max_uses: 1, p_days: 7 });
const { data: prev } = await B.c.rpc("preview_invite", { p_code: code });
ok(prev?.[0]?.household_name === "Test Evi", "davet önizlemesi yuva adını gösteriyor");
const { data: joined } = await B.c.rpc("accept_invite", { p_code: code });
ok(joined === h, "B davetle katıldı");
await expectErr(C.c.rpc("accept_invite", { p_code: code }), "invite_invalid", "kullanılmış davet tekrar kullanılamaz");
const { data: names } = await B.c.from("household_members").select("user_id, profiles(display_name)").eq("household_id", h);
ok(names?.length === 2, "üye listesi ve profiller görünüyor");

console.log("1b) Hesapsız başla");
const G = createClient(url, anon, { auth: { persistSession: false } });
const { data: gs, error: gErr } = await G.auth.signInAnonymously({ options: { data: { display_name: "Zeynep" } } });
ok(!gErr && gs.user?.is_anonymous, "hesapsız oturum açılıyor");
const { data: gh, error: ghErr } = await G.rpc("create_household", { p_name: "Bizim Ev", p_timezone: "Europe/Istanbul" });
ok(!ghErr && gh, "hesapsız kullanıcı yuva açabiliyor");
const { data: gp } = await G.from("profiles").select("display_name").eq("id", gs.user!.id).single();
ok(gp?.display_name === "Zeynep", "adı profile yazılıyor");
const { data: gt, error: gtErr } = await G.rpc("create_task", { p: { household_id: gh, title: "Bulaşık", recurrence: "once", starts_on: "2027-01-01", assignee_id: gs.user!.id } });
ok(!gtErr && gt, "hesapsız kullanıcı iş ekleyebiliyor");
ok(!(await G.from("guides").select("id").eq("household_id", h)).data?.length, "hesapsız kullanıcı başka yuvayı göremiyor");
const gAi = await G.functions.invoke("ai-guide", { body: { action: "draft", household_id: gh, idempotency_key: crypto.randomUUID(), transcript: "x" } });
ok(gAi.error?.context?.status === 403, "hesapsız kullanıcı yapay zekâ kullanamıyor");
// Hesabı kaydet: e-posta → bağlantı → şifre → başka cihazdan giriş
const gMail = `zeynep+${stamp}@example.com`;
const { error: gUpErr } = await G.auth.updateUser({ email: gMail, data: { needs_password: true } }, { emailRedirectTo: "emuyuva://auth-callback" });
if (gUpErr) console.log(`  e-posta ekleme hatası: ${gUpErr.code} ${gUpErr.message}`);
ok(!gUpErr, "hesapsız kullanıcı e-posta ekleyebiliyor");
const mailpit = Deno.env.get("MAILPIT_URL") ?? "http://127.0.0.1:54324";
let link: string | undefined;
for (let i = 0; i < 20 && !link; i++) {
  const list = await (await fetch(`${mailpit}/api/v1/messages`)).json();
  const m = list.messages?.find((x: { To: { Address: string }[] }) => x.To.some((t) => t.Address === gMail));
  if (m) link = (await (await fetch(`${mailpit}/api/v1/message/${m.ID}`)).json()).HTML.match(/href="([^"]*\/verify[^"]*)"/)?.[1].replaceAll("&amp;", "&");
  else await new Promise((r) => setTimeout(r, 500));
}
ok(link, "doğrulama bağlantısı e-postayla geldi");
await (await fetch(link!, { redirect: "manual" })).body?.cancel();
const { data: gRef } = await G.auth.refreshSession();
ok(gRef.user?.email === gMail && !gRef.user?.is_anonymous, "bağlantıdan sonra hesap kalıcı oldu");
ok(gRef.user?.user_metadata.needs_password === true, "şifre adımı bekliyor");
ok(!(await G.auth.updateUser({ password: "Parola-12345", data: { needs_password: false } })).error, "şifre belirlenebiliyor");
const G2 = createClient(url, anon, { auth: { persistSession: false } });
ok(!(await G2.auth.signInWithPassword({ email: gMail, password: "Parola-12345" })).error, "başka cihazdan girilebiliyor");
ok((await G2.from("task_occurrences").select("id").eq("household_id", gh)).data?.length === 1, "yuva ve işler yerinde duruyor");

console.log("2) Görünürlük");
const save = (c: SupabaseClient, g: Record<string, unknown>) => c.rpc("save_guide", { p_guide: { household_id: h, ...g } });
const priv = (await save(A.c, { title: "Ayşe özel", visibility: "private", steps: ["gizli"] })).data.id;
const pub = (await save(A.c, { title: "Şofben nerede", visibility: "household", steps: ["Mutfak"] })).data.id;
ok(!(await B.c.from("guides").select("id").eq("id", priv)).data?.length, "B özel rehberi göremiyor");
ok((await B.c.from("guides").select("id").eq("id", pub)).data?.length === 1, "B ortak rehberi görüyor");
ok(!(await C.c.from("guides").select("id").eq("household_id", h)).data?.length, "başka yuva kullanıcısı hiçbir rehber göremiyor");
await expectErr(save(C.c, { title: "sızma" }), "forbidden", "başka yuvaya yazılamaz");
const { data: hits } = await B.c.rpc("search_guides", { p_household: h, p_query: "SOFBEN" });
ok(hits?.length === 1, "Türkçe katlamalı arama");

console.log("3) Dosya yetkileri (private Storage + kısa süreli imzalı bağlantı)");
const png = Uint8Array.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0, 0, 0, 0]);
async function upload(gid: string, name: string) {
  const id = crypto.randomUUID();
  const path = `${h}/${id}/${name}`;
  await A.c.from("attachments").insert({ id, household_id: h, guide_id: gid, storage_path: path, mime_type: "image/png", size_bytes: png.length, uploaded_by: A.id });
  const { error } = await A.c.storage.from("attachments").upload(path, png, { contentType: "image/png" });
  if (error) throw error;
  await A.c.from("attachments").update({ status: "ready" }).eq("id", id);
  return path;
}
const pubPath = await upload(pub, "ortak.png");
const privPath = await upload(priv, "ozel.png");
const signed = await B.c.storage.from("attachments").createSignedUrl(pubPath, 300);
ok(signed.data?.signedUrl && (await fetch(signed.data.signedUrl)).ok, "B ortak rehberin dosyasını açabiliyor");
const denied = await B.c.storage.from("attachments").createSignedUrl(privPath, 300);
ok(denied.error, "B özel rehberin dosyasına imzalı bağlantı alamıyor");
const raw = await B.c.storage.from("attachments").download(privPath);
ok(raw.error, "B özel dosyayı doğrudan indiremiyor");
const forged = await B.c.storage.from("attachments").upload(`${h}/sahte/x.png`, png);
ok(forged.error, "kayıtsız yola dosya yüklenemiyor");

console.log("4) İşler, tekrar, devir yarışı");
const { data: occ } = await A.c.rpc("create_task", { p: { household_id: h, title: "Fatura", recurrence: "monthly", month_day: 31, starts_on: "2027-01-31", assignee_id: A.id } });
const [r1, r2] = await Promise.all([A.c.rpc("complete_occurrence", { p_occurrence: occ }), B.c.rpc("complete_occurrence", { p_occurrence: occ })]);
ok(!r1.error && !r2.error && r1.data === r2.data, "eşzamanlı iki tamamlama aynı sonraki gerçekleşmeyi döndürüyor");
const { data: series } = await A.c.from("task_occurrences").select("due_on").eq("id", r1.data).single();
ok(series?.due_on === "2027-02-28", "31 → şubatın son günü");
const { count } = await A.c.from("task_occurrences").select("id", { count: "exact", head: true }).eq("household_id", h);
ok(count === 2, "mükerrer gerçekleşme yok");
const { data: hv } = await A.c.rpc("request_handover", { p_occurrence: r1.data, p_to: B.id, p_note: "Seyahatteyim", p_share_guide: false });
const { data: after } = await A.c.from("task_occurrences").select("assignee_id").eq("id", r1.data).single();
const { data: hvRow } = await A.c.from("handovers").select("status").eq("id", hv).single();
ok(hvRow?.status === "accepted" && after?.assignee_id === B.id, "devir onay beklemeden hemen geçiyor");
await expectErr(B.c.rpc("respond_handover", { p_handover: hv, p_accept: false }), "handover_resolved", "tamamlanmış devir sonradan reddedilemiyor");

console.log("5) Özel rehbere bağlı iş devri bilgi sızdırmıyor");
const { data: occP } = await A.c.rpc("create_task", { p: { household_id: h, title: "Özel iş", guide_id: priv, starts_on: "2026-12-10", assignee_id: A.id } });
const { data: chk } = await A.c.rpc("handover_access_check", { p_occurrence: occP, p_to: B.id });
ok(chk?.[0]?.recipient_can_view === false, "alıcının erişimi olmadığı gösteriliyor");
ok(!(await A.c.rpc("request_handover", { p_occurrence: occP, p_to: B.id, p_note: "", p_share_guide: false })).error, "özel rehbere bağlı iş devredildi");
ok(!(await B.c.from("guides").select("id").eq("id", priv)).data?.length, "devir sonrası özel rehber hâlâ kapalı");

console.log("6) Prova geri bildirimi");
const { data: tr } = await A.c.rpc("invite_trial", { p_guide: pub, p_tester: B.id });
const { data: fb } = await B.c.rpc("submit_feedback", { p_guide: pub, p_kind: "unclear", p_note: "Hangi dolap?", p_step: null, p_trial: tr });
await A.c.rpc("resolve_feedback", { p_feedback: fb });
const { data: fbRow } = await A.c.from("guide_feedback").select("resolved_at").eq("id", fb).single();
ok(fbRow?.resolved_at, "geri bildirim çözüldü");

console.log("7) Abonelik ve kota istemciden aşılamıyor");
await expectErr(B.c.rpc("consume_quota", { p_household: h, p_user: B.id, p_metric: "ai_ops", p_amount: -100, p_key: "x", p_kind: "draft" }), "", "istemci kota RPC'sini çağıramıyor");
await B.c.from("entitlements").upsert({ user_id: B.id, plan: "family", status: "active" });
const { data: plan } = await B.c.rpc("household_plan", { h });
ok(plan === "free", "istemci kendine abonelik yazamıyor");
await expectErr(B.c.rpc("create_invite", { p_household: h, p_role: "member", p_max_uses: 1, p_days: 1 }), "forbidden", "üye davet oluşturamıyor (rol yükseltme yok)");
const ai = await B.c.functions.invoke("ai-guide", { body: { action: "draft", household_id: h, transcript: "kombinin altındaki musluğu aç", idempotency_key: "k1" } });
const aiStatus = (ai.error as { context?: Response })?.context?.status;
ok(aiStatus === 503, "yapay zekâ anahtarı yokken açıkça 'yapılandırılmadı' dönüyor (sahte taslak yok)");
const { data: usage } = await admin.from("usage_counters").select("used").eq("household_id", h);
ok(!usage?.some((u) => u.used > 0), "yapılandırılmamış serviste kota tüketilmedi");

console.log("8) RevenueCat webhook: yetkisiz, yinelenen ve sırası bozuk olaylar");
const hook = (body: unknown, auth = Deno.env.get("WEBHOOK_AUTH") ?? "") =>
  fetch(`${url}/functions/v1/revenuecat-webhook`, { method: "POST", headers: { Authorization: auth, "Content-Type": "application/json" }, body: JSON.stringify(body) });
const bad = await hook({ event: { id: "e0" } }, "yanlis");
ok(bad.status === 401, "yanlış yetki başlığı reddedildi");
await bad.body?.cancel();
if (Deno.env.get("WEBHOOK_AUTH")) {
  const ev = { event: { id: `ev-${stamp}`, type: "INITIAL_PURCHASE", app_user_id: A.id, event_timestamp_ms: Date.now(), expiration_at_ms: Date.now() + 864e5, product_id: "emuyuva_family_monthly" } };
  const first = await hook(ev);
  await first.body?.cancel();
  const dup = await (await hook(ev)).json();
  ok(dup.duplicate === true, "aynı olay ikinci kez işlenmedi");
  const old = await (await hook({ event: { ...ev.event, id: `old-${stamp}`, type: "EXPIRATION", event_timestamp_ms: Date.now() - 864e5 } })).json();
  const { data: ent } = await admin.from("entitlements").select("status, plan").eq("user_id", A.id).single();
  ok(old.stale === true && ent?.plan === "family", "eski tarihli olay yeni durumu ezmedi");
  const ghost = await hook({ event: { ...ev.event, id: `ghost-${stamp}`, app_user_id: crypto.randomUUID() } });
  await ghost.body?.cancel();
  const test = await hook({ event: { ...ev.event, id: `test-${stamp}`, type: "TEST", app_user_id: crypto.randomUUID() } });
  await test.body?.cancel();
  ok(ghost.ok && test.ok, "test olayı ve silinmiş hesap hata döndürmedi");
  await A.c.rpc("attach_subscription", { p_household: h });
  ok((await A.c.rpc("household_plan", { h })).data === "family", "abonelik tek yuvaya bağlandı");
  const { data: h2 } = await A.c.rpc("create_household", { p_name: "İkinci Ev", p_timezone: "Europe/Istanbul" });
  await A.c.rpc("attach_subscription", { p_household: h2 });
  ok((await A.c.rpc("household_plan", { h })).data === "free" && (await A.c.rpc("household_plan", { h: h2 })).data === "family", "aynı satın alma iki yuvaya birden uygulanmıyor");
  const moved = await hook({ event: { id: `tr-${stamp}`, type: "TRANSFER", transferred_from: [A.id], transferred_to: [B.id], event_timestamp_ms: Date.now() } });
  await moved.body?.cancel();
  const { data: rows } = await admin.from("entitlements").select("user_id, plan").in("user_id", [A.id, B.id]);
  const planOf = (id: string) => rows?.find((r) => r.user_id === id)?.plan;
  ok(moved.ok && planOf(B.id) === "family" && planOf(A.id) === "free", "geri yüklenen abonelik yeni hesaba geçti");
  ok((await A.c.rpc("household_plan", { h: h2 })).data === "free", "eski hesabın yuvasında abonelik kalmadı");
}

console.log("9) Üyelikten çıkarma");
await A.c.rpc("remove_member", { p_household: h, p_user: B.id });
ok(!(await B.c.from("guides").select("id").eq("household_id", h)).data?.length, "çıkarılan üye rehberleri göremiyor");
ok(!(await B.c.from("task_occurrences").select("id").eq("household_id", h)).data?.length, "çıkarılan üye işleri göremiyor");
ok((await B.c.storage.from("attachments").createSignedUrl(pubPath, 60)).error, "çıkarılan üye dosya bağlantısı alamıyor");
await expectErr(save(B.c, { id: pub, title: "x", visibility: "household" }), "forbidden", "çıkarılan üye yazamıyor");

console.log("10) Hesap silme");
const del1 = await A.c.functions.invoke("delete-account", { body: {} });
ok((del1.error as { context?: Response })?.context?.status === 409, "sahibi olduğu yuva varken seçim istenir");
const owned = (await A.c.from("households").select("id").eq("owner_id", A.id)).data!.map((x) => x.id);
const del2 = await A.c.functions.invoke("delete-account", { body: { delete_households: owned } });
ok(!del2.error, "yuvaları silmeyi seçince hesap silindi");
const { data: gone } = await admin.auth.admin.getUserById(A.id);
ok(!gone?.user, "auth kullanıcısı kalmadı");
ok(!(await admin.from("households").select("id").in("id", owned)).data?.length, "yuvalar ve içerikleri silindi");

for (const u of [B, C]) await admin.auth.admin.deleteUser(u.id);
console.log(`\nUÇTAN UCA: ${passed} kontrol geçti`);
