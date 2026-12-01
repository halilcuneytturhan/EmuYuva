-- RLS: erişim yalnız istemci filtrelerine bırakılmaz.
alter table public.profiles enable row level security;
alter table public.households enable row level security;
alter table public.household_members enable row level security;
alter table public.invites enable row level security;
alter table public.guides enable row level security;
alter table public.guide_steps enable row level security;
alter table public.guide_shares enable row level security;
alter table public.guide_versions enable row level security;
alter table public.attachments enable row level security;
alter table public.task_series enable row level security;
alter table public.task_occurrences enable row level security;
alter table public.handovers enable row level security;
alter table public.rehearsals enable row level security;
alter table public.trial_requests enable row level security;
alter table public.guide_feedback enable row level security;
alter table public.notification_prefs enable row level security;
alter table public.devices enable row level security;
alter table public.activity enable row level security;
alter table public.notification_outbox enable row level security;
alter table public.plan_limits enable row level security;
alter table public.entitlements enable row level security;
alter table public.household_subscriptions enable row level security;
alter table public.webhook_events enable row level security;
alter table public.usage_counters enable row level security;
alter table public.ai_jobs enable row level security;
alter table public.deletion_jobs enable row level security;

-- Profiller: kendin + aynı yuvadaki üyelerin adını görebilirsin
create policy profiles_select on public.profiles for select using (
  id = auth.uid() or exists (
    select 1 from household_members a join household_members b on a.household_id = b.household_id
    where a.user_id = auth.uid() and b.user_id = profiles.id));
create policy profiles_update on public.profiles for update using (id = auth.uid())
  with check (id = auth.uid() and (active_household_id is null or public.is_member(active_household_id)));

-- Yuvalar
create policy households_select on public.households for select using (public.is_member(id));
create policy households_update on public.households for update using (public.is_manager(id))
  with check (public.is_manager(id) and owner_id = (select owner_id from households h where h.id = households.id));
-- insert/delete yalnız RPC

create policy members_select on public.household_members for select using (public.is_member(household_id));
-- üyelik yazmaları yalnız RPC

create policy invites_select on public.invites for select using (public.is_manager(household_id));

-- Rehberler
create policy guides_select on public.guides for select using (
  public.is_member(household_id) and (
    created_by = auth.uid()
    or (deleted_at is null and (visibility = 'household'
      or (visibility = 'selected' and exists (select 1 from guide_shares s where s.guide_id = id and s.user_id = auth.uid()))))));
-- yazmalar save_guide RPC'si üzerinden (sürüm kontrolü, kota, geçmiş)

create policy steps_select on public.guide_steps for select using (public.can_view_guide(guide_id));
create policy shares_select on public.guide_shares for select using (public.can_view_guide(guide_id));
create policy versions_select on public.guide_versions for select using (public.can_view_guide(guide_id));
create policy attachments_select on public.attachments for select using (
  (guide_id is not null and public.can_view_guide(guide_id)) or (guide_id is null and uploaded_by = auth.uid()));
create policy attachments_insert on public.attachments for insert with check (
  uploaded_by = auth.uid() and public.is_member(household_id)
  and (guide_id is null or public.can_edit_guide(guide_id)));
create policy attachments_update on public.attachments for update using (uploaded_by = auth.uid())
  with check (uploaded_by = auth.uid() and (guide_id is null or public.can_edit_guide(guide_id)));
create policy attachments_delete on public.attachments for delete using (
  uploaded_by = auth.uid() or (guide_id is not null and public.can_manage_guide(guide_id)));

-- İşler: yuva üyeleri görür. Bağlı rehberin adı istemcide ayrıca guides RLS'iyle çözülür.
create policy series_select on public.task_series for select using (public.is_member(household_id));
create policy occ_select on public.task_occurrences for select using (public.is_member(household_id));
create policy handovers_select on public.handovers for select using (
  public.is_member(household_id) and (from_user = auth.uid() or to_user = auth.uid() or public.is_manager(household_id)));

create policy rehearsals_all on public.rehearsals for all using (created_by = auth.uid() and public.is_member(household_id))
  with check (created_by = auth.uid() and public.is_member(household_id));
create policy trials_select on public.trial_requests for select using (
  public.is_member(household_id) and (tester_id = auth.uid() or requested_by = auth.uid()));
create policy feedback_select on public.guide_feedback for select using (public.can_view_guide(guide_id));

create policy prefs_all on public.notification_prefs for all using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy devices_all on public.devices for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Aktivite: erişilemeyen rehbere ait kayıt görünmez
create policy activity_select on public.activity for select using (
  public.is_member(household_id) and (guide_id is null or public.can_view_guide(guide_id)));

create policy limits_select on public.plan_limits for select using (true);
create policy ent_select on public.entitlements for select using (user_id = auth.uid());
create policy hs_select on public.household_subscriptions for select using (public.is_member(household_id) or purchaser_id = auth.uid());
create policy usage_select on public.usage_counters for select using (public.is_member(household_id));
create policy ai_jobs_select on public.ai_jobs for select using (user_id = auth.uid());
-- webhook_events, notification_outbox, deletion_jobs: yalnız service_role

-- ---------------------------------------------------------------------------
-- Storage: private bucket; yol = <household_id>/<attachment_id>/<dosya>
-- ---------------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('attachments', 'attachments', false, 15728640,
        array['image/jpeg','image/png','image/webp','image/heic','application/pdf']),
       ('voice', 'voice', false, 26214400,
        array['audio/m4a','audio/mp4','audio/aac','audio/mpeg','audio/wav','audio/x-m4a'])
on conflict (id) do nothing;

create policy att_read on storage.objects for select using (
  bucket_id = 'attachments' and exists (
    select 1 from public.attachments a where a.storage_path = storage.objects.name
      and ((a.guide_id is not null and public.can_view_guide(a.guide_id)) or (a.guide_id is null and a.uploaded_by = auth.uid()))));
create policy att_write on storage.objects for insert with check (
  bucket_id = 'attachments' and exists (
    select 1 from public.attachments a where a.storage_path = storage.objects.name
      and a.uploaded_by = auth.uid() and a.status = 'pending'));
create policy att_delete on storage.objects for delete using (
  bucket_id = 'attachments' and exists (
    select 1 from public.attachments a where a.storage_path = storage.objects.name and a.uploaded_by = auth.uid()));

-- Ses: yalnız kendi klasörü <user_id>/...
create policy voice_rw on storage.objects for all using (
  bucket_id = 'voice' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'voice' and (storage.foldername(name))[1] = auth.uid()::text);
