-- Tablo izinleri. Yeni Supabase projeleri public şemadaki tablolara otomatik
-- SELECT/INSERT/UPDATE/DELETE vermez; izin yoksa RLS'e hiç sıra gelmez ve
-- hem uygulama hem Edge Function'lar "permission denied" alır.
-- Kim hangi satırı görür/yazar sorusunu RLS politikaları belirler; burada yalnız
-- tablo ve sütun düzeyinde kapı açılır. Yazmaların çoğu SECURITY DEFINER RPC'ler
-- üzerinden olduğundan istemciye yalnız uygulamanın doğrudan yazdığı yerler açılır.

grant usage on schema public to anon, authenticated, service_role;

-- Edge Function'lar (service_role) her şeye erişir; RLS'i zaten atlar.
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;

-- Giriş yapmış kullanıcı: okuma her tabloda RLS ile sınırlı.
-- Yalnız service_role'e ait tablolar hariç tutulur.
grant select on
  public.profiles, public.households, public.household_members, public.invites,
  public.guides, public.guide_steps, public.guide_shares, public.guide_versions,
  public.attachments, public.task_series, public.task_occurrences, public.handovers,
  public.rehearsals, public.trial_requests, public.guide_feedback,
  public.notification_prefs, public.devices, public.activity, public.plan_limits,
  public.entitlements, public.household_subscriptions, public.usage_counters, public.ai_jobs
to authenticated;

-- Doğrudan yazmalar (RLS politikası olan yerler). Sütun bazlı: sahiplik, silme
-- işareti, yükleyen gibi alanlar istemciden değiştirilemez.
grant update (display_name, avatar_path, active_household_id) on public.profiles to authenticated;
grant update (name, avatar_path, timezone) on public.households to authenticated;
grant insert on public.attachments to authenticated;
grant update (status, guide_id) on public.attachments to authenticated;
grant delete on public.attachments to authenticated;
grant insert, update, delete on public.rehearsals to authenticated;
grant insert, update, delete on public.notification_prefs to authenticated;
grant insert, update, delete on public.devices to authenticated;

-- Oturum açmamış ziyaretçi yalnız plan sınırlarını okuyabilir (fiyat ekranı).
grant select on public.plan_limits to anon;
