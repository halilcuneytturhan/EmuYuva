-- 1.0 aboneliksiz çıkıyor (RevenueCat 1.1'e kaldı). Ücretsiz plan bir aileye yetsin:
-- 8 kişi, 100 rehber, ayda 15 dakika sesle anlatma (Gemini maliyeti sınırlı kalsın).
update public.plan_limits
   set max_members = 8,
       max_active_guides = 100,
       transcription_seconds_month = 900,
       ai_ops_month = 30
 where plan = 'free';
