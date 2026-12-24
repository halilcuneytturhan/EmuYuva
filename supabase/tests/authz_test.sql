-- Kritik yetki ve iş akışı testleri. Her ASSERT başarısız olursa betik durur.
\set ON_ERROR_STOP 1
\set QUIET 1
\pset tuples_only on

insert into auth.users(id, email) values
  ('00000000-0000-0000-0000-00000000000a', 'ayse@test'),
  ('00000000-0000-0000-0000-00000000000b', 'mehmet@test'),
  ('00000000-0000-0000-0000-00000000000c', 'zeynep@test'),
  ('00000000-0000-0000-0000-00000000000d', 'yabanci@test');

create or replace function pg_temp.as_user(u text) returns void language plpgsql as $$
begin
  execute 'set role authenticated';
  perform set_config('request.jwt.claim.sub', u, false);
end $$;
create or replace function pg_temp.expect_error(sql text, needle text) returns void language plpgsql as $$
declare failed boolean := false; msg text;
begin
  begin
    execute sql;
  exception when others then
    failed := true; msg := sqlerrm;
  end;
  if not failed then raise exception 'BEKLENEN HATA OLUŞMADI: % (%)', needle, sql; end if;
  if position(needle in msg) = 0 then raise exception 'Yanlış hata: % beklenen % (%)', msg, needle, sql; end if;
end $$;

\echo '1) Kayıt, yuva oluşturma, davet ve katılım'
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select set_config('t.h', public.create_household('Bizim Ev', 'Europe/Istanbul')::text, false);
select set_config('t.code', public.create_invite(current_setting('t.h')::uuid, 'admin', 1, 7), false);
select set_config('t.code2', public.create_invite(current_setting('t.h')::uuid, 'member', 2, 7), false);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
do $$ declare r record; begin
  select * into r from public.preview_invite(current_setting('t.code'));
  assert r.household_name = 'Bizim Ev', 'önizleme yuva adını göstermeli';
  assert r.member_count = 1;
end $$;
select public.accept_invite(current_setting('t.code'));
-- tekrar katılım kullanım tüketmez
select public.accept_invite(current_setting('t.code'));
reset role;
do $$ begin
  assert (select use_count from invites where role = 'admin') = 1, 'tekrar katılım kullanımı tüketmemeli';
  assert (select role from household_members where user_id = '00000000-0000-0000-0000-00000000000b') = 'admin';
end $$;

\echo '2) Ücretsiz plan üye limiti aşılamaz'
-- Gerçek ücretsiz sınır 8 kişi; mekanizmayı az kişiyle sınamak için testte 2'ye indirilir.
update plan_limits set max_members = 2 where plan = 'free';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select pg_temp.expect_error($$select public.accept_invite('$$ || current_setting('t.code2') || $$')$$, 'limit_members');
reset role;
-- Test için yuvayı Aile planına yükselt (service_role yolu)
insert into entitlements(user_id, plan, status, expires_at) values ('00000000-0000-0000-0000-00000000000a', 'family', 'active', now() + interval '30 days');
insert into household_subscriptions(household_id, purchaser_id) values (current_setting('t.h')::uuid, '00000000-0000-0000-0000-00000000000a');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select public.accept_invite(current_setting('t.code2'));
-- kullanım sınırı doldu
reset role;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select pg_temp.expect_error($$select public.accept_invite('$$ || current_setting('t.code') || $$')$$, 'invite_invalid');

\echo '3) Yönetici daveti ile sahip rolü verilemez; üye yetki yükseltemez'
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select pg_temp.expect_error($$select public.create_invite('$$ || current_setting('t.h') || $$', 'admin', 1, 1)$$, 'forbidden_role');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select pg_temp.expect_error($$select public.create_invite('$$ || current_setting('t.h') || $$', 'member', 1, 1)$$, 'forbidden');
update household_members set role = 'owner' where user_id = auth.uid();  -- RLS: politika yok => 0 satır
update entitlements set plan = 'family' where user_id = auth.uid();
reset role;
do $$ begin
  assert (select role from household_members where user_id = '00000000-0000-0000-0000-00000000000c') = 'member', 'üye rolünü yükseltememeli';
end $$;

\echo '4) Görünürlük: özel rehber yöneticiye/sahibe görünmez'
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select set_config('t.gp', (public.save_guide(jsonb_build_object('household_id', current_setting('t.h'), 'title', 'Zeynepin özel notu',
  'visibility', 'private', 'steps', jsonb_build_array('adım bir')))->>'id'), false);
select set_config('t.gs', (public.save_guide(jsonb_build_object('household_id', current_setting('t.h'), 'title', 'Çamaşır makinesi',
  'visibility', 'selected', 'shared_with', jsonb_build_array('00000000-0000-0000-0000-00000000000b'), 'steps', jsonb_build_array('Kapağı aç', 'Programı seç')))->>'id'), false);
select set_config('t.gh', (public.save_guide(jsonb_build_object('household_id', current_setting('t.h'), 'title', 'Şofben nerede?',
  'visibility', 'household', 'steps', jsonb_build_array('Mutfak dolabının arkası')))->>'id'), false);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');  -- sahip
do $$ begin
  assert (select count(*) from guides where id = current_setting('t.gp')::uuid) = 0, 'sahip özel rehberi görmemeli';
  assert (select count(*) from guides where id = current_setting('t.gs')::uuid) = 0, 'seçilmemiş üye görmemeli';
  assert (select count(*) from guide_steps where guide_id = current_setting('t.gp')::uuid) = 0, 'adımlar da gizli olmalı';
  assert (select count(*) from guide_versions where guide_id = current_setting('t.gp')::uuid) = 0, 'eski sürümler de gizli olmalı';
  assert (select count(*) from guides where id = current_setting('t.gh')::uuid) = 1;
  assert (select count(*) from public.search_guides(current_setting('t.h')::uuid, 'SOFBEN')) = 1, 'Türkçe katlamalı arama';
  assert (select count(*) from public.search_guides(current_setting('t.h')::uuid, 'özel')) = 0, 'arama erişilemeyeni göstermemeli';
  assert (select count(*) from activity where guide_id = current_setting('t.gp')::uuid) = 0;
end $$;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');  -- seçilen üye
do $$ begin
  assert (select count(*) from guides where id = current_setting('t.gs')::uuid) = 1, 'seçilen üye görmeli';
  assert (select count(*) from guide_steps where guide_id = current_setting('t.gs')::uuid) = 2;
end $$;
select pg_temp.expect_error($$select public.save_guide(jsonb_build_object('id','$$ || current_setting('t.gs') || $$','title','x','visibility','household'), 1)$$, 'forbidden_visibility');

\echo '5) Sürüm çakışması sessizce ezilmez'
select public.save_guide(jsonb_build_object('id', current_setting('t.gs'), 'title', 'Çamaşır makinesi', 'visibility', 'selected',
  'shared_with', jsonb_build_array('00000000-0000-0000-0000-00000000000b'), 'steps', jsonb_build_array('Kapağı aç', 'Deterjanı koy', 'Programı seç')), 1);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select pg_temp.expect_error($$select public.save_guide(jsonb_build_object('id','$$ || current_setting('t.gs') || $$','title','eski','visibility','selected'), 1)$$, 'version_conflict');

\echo '6) Başka yuvanın verisine doğrudan erişilemez'
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select public.create_household('Yabancı Ev', 'Europe/Istanbul');
do $$ begin
  assert (select count(*) from guides where household_id = current_setting('t.h')::uuid) = 0;
  assert (select count(*) from households where id = current_setting('t.h')::uuid) = 0;
  assert (select count(*) from task_occurrences where household_id = current_setting('t.h')::uuid) = 0;
  assert (select count(*) from household_members where household_id = current_setting('t.h')::uuid) = 0;
end $$;
select pg_temp.expect_error($$select public.save_guide(jsonb_build_object('household_id','$$ || current_setting('t.h') || $$','title','sızma'))$$, 'forbidden');
select pg_temp.expect_error($$select public.create_task(jsonb_build_object('household_id','$$ || current_setting('t.h') || $$','title','x','starts_on','2026-12-01'))$$, 'forbidden');

\echo '7) Dosya yetkisi rehber yetkisini izler'
reset role;
insert into attachments(household_id, guide_id, storage_path, mime_type, size_bytes, status, uploaded_by)
values (current_setting('t.h')::uuid, current_setting('t.gp')::uuid, current_setting('t.h') || '/a1/foto.jpg', 'image/jpeg', 100, 'ready', '00000000-0000-0000-0000-00000000000c');
insert into storage.objects(bucket_id, name) values ('attachments', current_setting('t.h') || '/a1/foto.jpg');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
do $$ begin
  assert (select count(*) from storage.objects where bucket_id = 'attachments') = 0, 'sahip özel rehber dosyasını görmemeli';
end $$;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
do $$ begin assert (select count(*) from storage.objects where bucket_id = 'attachments') = 1; end $$;

\echo '8) Tekrarlayan iş: tamamlama idempotent, ay sonu kuralı'
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select set_config('t.o1', public.create_task(jsonb_build_object('household_id', current_setting('t.h'), 'title', 'Faturayı öde',
  'recurrence', 'monthly', 'month_day', 31, 'starts_on', '2027-01-31', 'assignee_id', '00000000-0000-0000-0000-00000000000a'))::text, false);
select set_config('t.o2', public.complete_occurrence(current_setting('t.o1')::uuid)::text, false);
select public.complete_occurrence(current_setting('t.o1')::uuid);  -- tekrar
do $$ begin
  assert (select count(*) from task_occurrences where series_id = (select series_id from task_occurrences where id = current_setting('t.o1')::uuid)) = 2, 'iki kez tamamlama tek gerçekleşme üretmeli';
  assert (select due_on from task_occurrences where id = current_setting('t.o2')::uuid) = '2027-02-28', '31 -> şubatın son günü';
end $$;
select set_config('t.o3', public.complete_occurrence(current_setting('t.o2')::uuid)::text, false);
do $$ begin assert (select due_on from task_occurrences where id = current_setting('t.o3')::uuid) = '2027-03-31', 'mart 31 olmalı'; end $$;
select set_config('t.w1', public.create_task(jsonb_build_object('household_id', current_setting('t.h'), 'title', 'Çöp',
  'recurrence', 'weekdays', 'weekdays', jsonb_build_array(1, 4), 'starts_on', '2026-12-07'))::text, false); -- Pazartesi
select set_config('t.w2', public.complete_occurrence(current_setting('t.w1')::uuid)::text, false);
do $$ begin assert (select due_on from task_occurrences where id = current_setting('t.w2')::uuid) = '2026-12-10', 'Pzt -> Perşembe'; end $$;

\echo '9) Devir: onay beklemeden doğrudan yeni kişiye geçer'
select public.request_handover(current_setting('t.o3')::uuid, '00000000-0000-0000-0000-00000000000b', 'Hafta sonu yokum');
do $$ begin assert (select assignee_id from task_occurrences where id = current_setting('t.o3')::uuid) = '00000000-0000-0000-0000-00000000000b'; end $$;

\echo '10) Özel rehbere bağlı iş devri sızıntı yapmaz'
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select set_config('t.op', public.create_task(jsonb_build_object('household_id', current_setting('t.h'), 'title', 'Özel iş',
  'guide_id', current_setting('t.gp'), 'starts_on', '2026-12-05', 'assignee_id', '00000000-0000-0000-0000-00000000000c'))::text, false);
do $$ declare r record; begin
  select * into r from public.handover_access_check(current_setting('t.op')::uuid, '00000000-0000-0000-0000-00000000000a');
  assert r.recipient_can_view = false, 'alıcının erişimi yok gösterilmeli';
end $$;
select set_config('t.hv2', public.request_handover(current_setting('t.op')::uuid, '00000000-0000-0000-0000-00000000000a', '', false)::text, false);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
do $$ begin assert (select count(*) from guides where id = current_setting('t.gp')::uuid) = 0, 'devir özel rehberi açmamalı'; end $$;
-- tamamlanmış işe devir istenemez
select public.complete_occurrence(current_setting('t.op')::uuid);
select pg_temp.expect_error($$select public.request_handover('$$ || current_setting('t.op') || $$', '00000000-0000-0000-0000-00000000000b', '')$$, 'task_closed');

\echo '11) Prova geri bildirimi oluşturulur ve çözülür'
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select set_config('t.tr', public.invite_trial(current_setting('t.gh')::uuid, '00000000-0000-0000-0000-00000000000b')::text, false);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select set_config('t.fb', public.submit_feedback(current_setting('t.gh')::uuid, 'missing_step', 'Vana nerede?', null, current_setting('t.tr')::uuid)::text, false);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
select public.resolve_feedback(current_setting('t.fb')::uuid);
do $$ begin
  assert (select resolved_at is not null from guide_feedback where id = current_setting('t.fb')::uuid);
  assert (select status from trial_requests where id = current_setting('t.tr')::uuid) = 'done';
end $$;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select pg_temp.expect_error($$select public.invite_trial('$$ || current_setting('t.gp') || $$', '00000000-0000-0000-0000-00000000000b')$$, 'forbidden');

\echo '12) Kota: istemci çağıramaz; idempotent ve atomik'
select pg_temp.expect_error($$select public.consume_quota('$$ || current_setting('t.h') || $$', auth.uid(), 'ai_ops', 1, 'k1', 'draft')$$, 'permission denied');
reset role;
do $$ declare r jsonb; begin
  r := public.consume_quota(current_setting('t.h')::uuid, '00000000-0000-0000-0000-00000000000a', 'ai_ops', 1, 'k1', 'draft');
  assert (r->>'ok')::boolean;
  r := public.consume_quota(current_setting('t.h')::uuid, '00000000-0000-0000-0000-00000000000a', 'ai_ops', 1, 'k1', 'draft');
  assert (r->>'replay')::boolean, 'aynı anahtar tekrar tüketmemeli';
  assert (select used from usage_counters where metric = 'ai_ops') = 1;
  perform public.refund_quota((r->>'job_id')::uuid, 'ai_ops', 'upstream');
  perform public.refund_quota((r->>'job_id')::uuid, 'ai_ops', 'upstream');
  assert (select used from usage_counters where metric = 'ai_ops') = 0, 'iade bir kez';
end $$;

\echo '12b) Ortak iş sırası: üye değiştirir, yabancı değiştiremez'
reset role;
select set_config('t.order', (select array_agg(id order by title desc, id)::text from task_series where household_id = current_setting('t.h')::uuid), false);
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
select public.set_task_order(current_setting('t.h')::uuid, current_setting('t.order')::uuid[]);
do $$ begin
  assert (select array_agg(id order by sort_order) from task_series where household_id = current_setting('t.h')::uuid) = current_setting('t.order')::uuid[], 'sıra verildiği gibi kaydedilmeli';
end $$;
select pg_temp.as_user('00000000-0000-0000-0000-00000000000d');
select pg_temp.expect_error($$select public.set_task_order('$$ || current_setting('t.h') || $$', '{}')$$, 'forbidden');
-- Kendi yuvasının kimliğiyle başka yuvanın işini sıralayamaz
select set_config('t.hd', coalesce((select household_id::text from household_members where user_id = auth.uid() limit 1), ''), false);
do $$ declare h uuid := nullif(current_setting('t.hd'), '')::uuid; begin
  if h is null then h := public.create_household('Yabancı Ev', 'Europe/Istanbul'); end if;
  perform public.set_task_order(h, array(select unnest(current_setting('t.order')::uuid[]) as id order by id desc));
end $$;
reset role;
do $$ begin
  assert (select array_agg(id order by sort_order) from task_series where household_id = current_setting('t.h')::uuid) = current_setting('t.order')::uuid[], 'başka yuvanın sırası değişmemeli';
end $$;

\echo '12c) Yuva rengi: yönetici ve aile planı gerekir'
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
update households set color = 'gece' where id = current_setting('t.h')::uuid;
do $$ begin assert (select color from households where id = current_setting('t.h')::uuid) = 'gece'; end $$;
select pg_temp.expect_error($$update public.households set color = 'pembe' where id = '$$ || current_setting('t.h') || $$'$$, 'color');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000c');
update households set color = 'mor' where id = current_setting('t.h')::uuid;
reset role;
do $$ begin assert (select color from households where id = current_setting('t.h')::uuid) = 'gece', 'üye rengi değiştirememeli'; end $$;
update entitlements set status = 'expired' where user_id = '00000000-0000-0000-0000-00000000000a';
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select pg_temp.expect_error($$update public.households set color = 'mor' where id = '$$ || current_setting('t.h') || $$'$$, 'plan_required');
update households set color = null where id = current_setting('t.h')::uuid;
reset role;
do $$ begin assert (select color is null from households where id = current_setting('t.h')::uuid), 'plan bitse de varsayılana dönülebilmeli'; end $$;
update entitlements set status = 'active' where user_id = '00000000-0000-0000-0000-00000000000a';

\echo '13) Üyelikten çıkarılan kullanıcı erişemez'
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
do $$ declare r record; begin
  select * into r from public.member_exit_preview(current_setting('t.h')::uuid, '00000000-0000-0000-0000-00000000000b');
  assert r.open_tasks >= 1, 'açık işler önizlemede görünmeli';
end $$;
select public.remove_member(current_setting('t.h')::uuid, '00000000-0000-0000-0000-00000000000b');
select pg_temp.as_user('00000000-0000-0000-0000-00000000000b');
do $$ begin
  assert (select count(*) from guides where household_id = current_setting('t.h')::uuid) = 0;
  assert (select count(*) from task_occurrences where household_id = current_setting('t.h')::uuid) = 0;
end $$;
select pg_temp.expect_error($$select public.save_guide(jsonb_build_object('id','$$ || current_setting('t.gs') || $$','title','x','visibility','selected'))$$, 'forbidden');
reset role;
do $$ begin
  assert (select assignee_id is null from task_occurrences where id = current_setting('t.o3')::uuid), 'açık işler sorumlusuz kalmalı';
end $$;

\echo '14) Sahip ayrılamaz, önce devretmeli'
select pg_temp.as_user('00000000-0000-0000-0000-00000000000a');
select pg_temp.expect_error($$select public.remove_member('$$ || current_setting('t.h') || $$', auth.uid())$$, 'owner_must_transfer');
select public.transfer_ownership(current_setting('t.h')::uuid, '00000000-0000-0000-0000-00000000000c');
reset role;
do $$ begin assert (select owner_id from households where id = current_setting('t.h')::uuid) = '00000000-0000-0000-0000-00000000000c'; end $$;

\echo 'TÜM TESTLER GEÇTİ'
