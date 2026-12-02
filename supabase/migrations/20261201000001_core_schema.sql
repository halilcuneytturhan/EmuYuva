-- EmuYuva çekirdek şeması
-- Tüm kullanıcı verisi tablolarında RLS açıktır. Çok adımlı / yetki gerektiren
-- yazmalar SECURITY DEFINER RPC'ler üzerinden yapılır; istemci rol, plan veya
-- kota alanlarını doğrudan değiştiremez.

-- Supabase eklentileri 'extensions' şemasında tutar.
create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

-- ---------------------------------------------------------------------------
-- Yardımcılar
-- ---------------------------------------------------------------------------
create or replace function public.tr_fold(t text) returns text
language sql immutable parallel safe as $$
  -- Türkçe büyük/küçük harf + aksan katlama (İ/ı/I/i, ş, ğ, ü, ö, ç)
  select lower(translate(coalesce(t, ''),
    'İIıŞşĞğÜüÖöÇçÂâÎîÛû',
    'iiissgguuooccaaiiuu'))
$$;

create or replace function public.touch_updated_at() returns trigger
language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

-- ---------------------------------------------------------------------------
-- Profiller
-- ---------------------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default '' check (char_length(display_name) <= 60),
  avatar_path text,
  active_household_id uuid,
  deletion_requested_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger profiles_touch before update on public.profiles
  for each row execute function public.touch_updated_at();

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
begin
  insert into public.profiles(id, display_name)
  values (new.id, coalesce(new.raw_user_meta_data->>'display_name', split_part(new.email, '@', 1)))
  on conflict do nothing;
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Yuvalar ve üyelikler
-- ---------------------------------------------------------------------------
create type public.member_role as enum ('owner', 'admin', 'member');

create table public.households (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 60),
  avatar_path text,
  timezone text not null default 'Europe/Istanbul',
  owner_id uuid not null references auth.users(id) on delete restrict,
  deleting_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger households_touch before update on public.households
  for each row execute function public.touch_updated_at();

alter table public.profiles
  add constraint profiles_active_household_fk foreign key (active_household_id)
  references public.households(id) on delete set null;

create table public.household_members (
  household_id uuid not null references public.households(id) on delete cascade,
  -- profiles üzerinden bağlı: PostgREST üye adlarını aynı sorguda getirebilir.
  user_id uuid not null references public.profiles(id) on delete cascade,
  role public.member_role not null default 'member',
  joined_at timestamptz not null default now(),
  primary key (household_id, user_id)
);
create index household_members_user_idx on public.household_members(user_id);
-- Yuva başına tek sahip
create unique index household_single_owner on public.household_members(household_id)
  where role = 'owner';

create or replace function public.is_member(h uuid, u uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = public, extensions as $$
  select exists(select 1 from household_members where household_id = h and user_id = u)
$$;

create or replace function public.member_role_of(h uuid, u uuid default auth.uid())
returns public.member_role
language sql stable security definer set search_path = public, extensions as $$
  select role from household_members where household_id = h and user_id = u
$$;

create or replace function public.is_manager(h uuid, u uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = public, extensions as $$
  select coalesce(public.member_role_of(h, u) in ('owner', 'admin'), false)
$$;

-- ---------------------------------------------------------------------------
-- Davetler
-- ---------------------------------------------------------------------------
create table public.invites (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  -- Tahmin edilmesi zor kod; yalnızca hash saklanır.
  code_hash text not null unique,
  code_hint text not null,               -- son 2 karakter, listede göstermek için
  role public.member_role not null default 'member' check (role <> 'owner'),
  max_uses int not null default 1 check (max_uses between 1 and 20),
  use_count int not null default 0,
  expires_at timestamptz not null,
  revoked_at timestamptz,
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  check (use_count <= max_uses)
);
create index invites_household_idx on public.invites(household_id);

-- ---------------------------------------------------------------------------
-- Rehberler
-- ---------------------------------------------------------------------------
create type public.visibility as enum ('private', 'household', 'selected');

create table public.guides (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 120),
  summary text not null default '' check (char_length(summary) <= 600),
  category text not null default 'genel',
  location_hint text not null default '' check (char_length(location_hint) <= 400),
  contact_name text not null default '',
  contact_phone text not null default '',
  tags text[] not null default '{}',
  visibility public.visibility not null default 'household',
  pinned boolean not null default false,
  archived_at timestamptz,
  deleted_at timestamptz,                -- geri alınabilir silme
  version int not null default 1,
  verified_at timestamptz,               -- "Bu bilgi güncel"
  verified_by uuid references auth.users(id) on delete set null,
  created_by uuid references auth.users(id) on delete set null,
  updated_by uuid references auth.users(id) on delete set null,
  search_text text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index guides_household_idx on public.guides(household_id, updated_at desc);
create index guides_search_idx on public.guides using gin (to_tsvector('simple', search_text));
create trigger guides_touch before update on public.guides
  for each row execute function public.touch_updated_at();

create table public.guide_steps (
  id uuid primary key default gen_random_uuid(),
  guide_id uuid not null references public.guides(id) on delete cascade,
  position int not null,
  body text not null check (char_length(body) between 1 and 2000),
  unique (guide_id, position) deferrable initially deferred
);

create table public.guide_shares (
  guide_id uuid not null references public.guides(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  primary key (guide_id, user_id)
);
create index guide_shares_user_idx on public.guide_shares(user_id);

create table public.guide_versions (
  id uuid primary key default gen_random_uuid(),
  guide_id uuid not null references public.guides(id) on delete cascade,
  version int not null,
  snapshot jsonb not null,
  edited_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique (guide_id, version)
);

create table public.attachments (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  guide_id uuid references public.guides(id) on delete set null, -- null => sahipsiz, temizlenir
  storage_path text not null unique,
  mime_type text not null check (mime_type in ('image/jpeg','image/png','image/webp','image/heic','application/pdf')),
  size_bytes int not null check (size_bytes between 1 and 15728640),
  status text not null default 'pending' check (status in ('pending','ready','failed')),
  uploaded_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create index attachments_guide_idx on public.attachments(guide_id);

-- Bir kullanıcı rehberi görebilir mi? Sahip/yönetici olmak "Sadece ben"
-- içeriğe erişim VERMEZ.
create or replace function public.can_view_guide(g uuid, u uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = public, extensions as $$
  select exists (
    select 1 from guides x
    where x.id = g and x.deleted_at is null
      and public.is_member(x.household_id, u)
      and (
        x.created_by = u
        or x.visibility = 'household'
        or (x.visibility = 'selected' and exists (select 1 from guide_shares s where s.guide_id = x.id and s.user_id = u))
      )
  )
$$;

-- Düzenleme: oluşturan her zaman; görünürlüğü 'household' veya 'selected'
-- olan içerikleri erişimi olan üyeler adım/metin olarak düzenleyebilir;
-- görünürlük değişikliği ve silme yalnız oluşturana (veya ortak içerikte yöneticiye).
create or replace function public.can_edit_guide(g uuid, u uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = public, extensions as $$
  select public.can_view_guide(g, u)
$$;

create or replace function public.can_manage_guide(g uuid, u uuid default auth.uid()) returns boolean
language sql stable security definer set search_path = public, extensions as $$
  select exists (select 1 from guides x where x.id = g and public.is_member(x.household_id, u)
    and (x.created_by = u or (x.visibility = 'household' and public.is_manager(x.household_id, u))))
$$;

-- ---------------------------------------------------------------------------
-- İşler: seri + gerçekleşme
-- ---------------------------------------------------------------------------
create type public.task_status as enum ('open', 'in_progress', 'done', 'cancelled');
create type public.recurrence as enum ('once', 'daily', 'weekdays', 'weekly', 'monthly');

create table public.task_series (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 120),
  description text not null default '' check (char_length(description) <= 2000),
  recurrence public.recurrence not null default 'once',
  weekdays int[] not null default '{}',   -- 1=Pzt..7=Paz
  -- Aylık: ayın N. günü; ay kısa ise ayın SON günü kullanılır.
  month_day int check (month_day between 1 and 31),
  due_time time,
  priority int not null default 1 check (priority between 0 and 2),
  assignee_id uuid references auth.users(id) on delete set null,
  backup_id uuid references auth.users(id) on delete set null,
  guide_id uuid references public.guides(id) on delete set null,
  remind_minutes_before int check (remind_minutes_before between 0 and 10080),
  starts_on date not null,
  ends_on date,
  active boolean not null default true,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index task_series_household_idx on public.task_series(household_id);
create trigger task_series_touch before update on public.task_series
  for each row execute function public.touch_updated_at();

create table public.task_occurrences (
  id uuid primary key default gen_random_uuid(),
  series_id uuid not null references public.task_series(id) on delete cascade,
  household_id uuid not null references public.households(id) on delete cascade,
  due_on date not null,
  status public.task_status not null default 'open',
  -- Gerçekleşmeye özel sorumlu (devir yalnız bu gerçekleşmeyi etkileyebilir)
  assignee_id uuid references auth.users(id) on delete set null,
  completed_at timestamptz,
  completed_by uuid references auth.users(id) on delete set null,
  version int not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (series_id, due_on)   -- aynı gerçekleşmeden iki tane oluşamaz
);
create index task_occ_household_due_idx on public.task_occurrences(household_id, due_on);
create index task_occ_assignee_idx on public.task_occurrences(assignee_id, status);
create trigger task_occ_touch before update on public.task_occurrences
  for each row execute function public.touch_updated_at();

-- Sonraki gerçekleşme tarihini hesapla
create or replace function public.next_due(s public.task_series, after_date date) returns date
language plpgsql immutable as $$
declare d date; target int; last_day int; m date; i int;
begin
  case s.recurrence
    when 'once' then return null;
    when 'daily' then d := after_date + 1;
    when 'weekly' then d := after_date + 7;
    when 'weekdays' then
      if coalesce(array_length(s.weekdays, 1), 0) = 0 then return null; end if;
      d := after_date + 1;
      for i in 1..7 loop
        exit when extract(isodow from d)::int = any(s.weekdays);
        d := d + 1;
      end loop;
    when 'monthly' then
      target := coalesce(s.month_day, extract(day from s.starts_on)::int);
      m := (date_trunc('month', after_date) + interval '1 month')::date;
      last_day := extract(day from (m + interval '1 month - 1 day'))::int;
      d := m + (least(target, last_day) - 1);
  end case;
  if s.ends_on is not null and d > s.ends_on then return null; end if;
  return d;
end $$;

-- ---------------------------------------------------------------------------
-- Devir istekleri
-- ---------------------------------------------------------------------------
create type public.handover_status as enum ('pending', 'accepted', 'rejected', 'cancelled', 'expired');

create table public.handovers (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  occurrence_id uuid not null references public.task_occurrences(id) on delete cascade,
  from_user uuid references auth.users(id) on delete set null,
  to_user uuid not null references auth.users(id) on delete cascade,
  note text not null default '' check (char_length(note) <= 500),
  status public.handover_status not null default 'pending',
  share_guide boolean not null default false,
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);
-- Bir gerçekleşme için aynı anda tek bekleyen devir
create unique index handovers_one_pending on public.handovers(occurrence_id) where status = 'pending';
create index handovers_to_idx on public.handovers(to_user, status);

-- ---------------------------------------------------------------------------
-- Eksik bilgi provası
-- ---------------------------------------------------------------------------
create table public.rehearsals (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  area text not null,
  answers jsonb not null default '[]',
  created_by uuid references auth.users(id) on delete set null,
  completed_at timestamptz,
  created_at timestamptz not null default now()
);

create table public.trial_requests (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  guide_id uuid not null references public.guides(id) on delete cascade,
  requested_by uuid references auth.users(id) on delete set null,
  tester_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','done','cancelled')),
  created_at timestamptz not null default now()
);

create table public.guide_feedback (
  id uuid primary key default gen_random_uuid(),
  household_id uuid not null references public.households(id) on delete cascade,
  guide_id uuid not null references public.guides(id) on delete cascade,
  trial_id uuid references public.trial_requests(id) on delete set null,
  step_id uuid references public.guide_steps(id) on delete set null,
  kind text not null check (kind in ('completed','missing_step','unclear')),
  note text not null default '' check (char_length(note) <= 1000),
  author_id uuid references auth.users(id) on delete set null,
  resolved_at timestamptz,
  resolved_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);
create index guide_feedback_guide_idx on public.guide_feedback(guide_id) where resolved_at is null;

-- ---------------------------------------------------------------------------
-- Bildirimler, cihazlar, aktivite
-- ---------------------------------------------------------------------------
create table public.notification_prefs (
  user_id uuid primary key references auth.users(id) on delete cascade,
  task_reminders boolean not null default true,
  handovers boolean not null default true,
  assignments boolean not null default true,
  trials boolean not null default true,
  feedback boolean not null default true,
  quiet_start time default '22:00',
  quiet_end time default '08:00',
  timezone text not null default 'Europe/Istanbul',
  updated_at timestamptz not null default now()
);

create table public.devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  push_token text not null unique,
  platform text not null check (platform in ('ios','android')),
  updated_at timestamptz not null default now()
);

create table public.activity (
  id bigint generated always as identity primary key,
  household_id uuid not null references public.households(id) on delete cascade,
  actor_id uuid references auth.users(id) on delete set null,
  kind text not null,
  guide_id uuid references public.guides(id) on delete cascade,
  occurrence_id uuid references public.task_occurrences(id) on delete cascade,
  summary text not null default '',      -- içerik metni değil, olay özeti
  created_at timestamptz not null default now()
);
create index activity_household_idx on public.activity(household_id, created_at desc);

-- Push gönderim kuyruğu (Edge Function işler)
create table public.notification_outbox (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  household_id uuid references public.households(id) on delete cascade,
  kind text not null,
  route text not null,
  title text not null,
  body text not null,
  sent_at timestamptz,
  attempts int not null default 0,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Abonelik, kota, yapay zekâ
-- ---------------------------------------------------------------------------
create table public.plan_limits (
  plan text primary key,
  max_owned_households int not null,
  max_members int not null,
  max_active_guides int not null,
  transcription_seconds_month int not null,
  ai_ops_month int not null,
  history_versions int not null,
  export_enabled boolean not null
);
insert into public.plan_limits values
  ('free',   1, 2,   5,    300,  5, 5,   true),
  ('family', 3, 8, 500,   3600, 100, 100, true);

-- RevenueCat'ten doğrulanan haklar. app_user_id = satın alan kullanıcı.
create table public.entitlements (
  user_id uuid primary key references auth.users(id) on delete cascade,
  plan text not null default 'free' references public.plan_limits(plan),
  status text not null default 'none' check (status in ('none','active','grace','billing_issue','expired','cancelled','refunded')),
  product_id text,
  expires_at timestamptz,
  last_event_at timestamptz,            -- sıra dışı webhook'ları elemek için
  updated_at timestamptz not null default now()
);

-- Hak hangi yuvaya uygulanıyor: bir satın alma tek yuvaya bağlanır.
create table public.household_subscriptions (
  household_id uuid primary key references public.households(id) on delete cascade,
  purchaser_id uuid not null unique references auth.users(id) on delete cascade,
  attached_at timestamptz not null default now()
);

create table public.webhook_events (
  event_id text primary key,
  received_at timestamptz not null default now(),
  payload jsonb not null
);

create table public.usage_counters (
  household_id uuid not null references public.households(id) on delete cascade,
  period text not null,                  -- 'YYYY-MM'
  metric text not null check (metric in ('transcription_seconds','ai_ops')),
  used int not null default 0 check (used >= 0),
  primary key (household_id, period, metric)
);

create table public.ai_jobs (
  id uuid primary key default gen_random_uuid(),
  idempotency_key text not null unique,
  household_id uuid not null references public.households(id) on delete cascade,
  user_id uuid references auth.users(id) on delete set null,
  kind text not null check (kind in ('transcribe','draft','questions')),
  status text not null default 'running' check (status in ('running','succeeded','failed')),
  cost int not null default 0,
  audio_path text,
  result jsonb,
  error_code text,
  created_at timestamptz not null default now(),
  finished_at timestamptz
);

create table public.deletion_jobs (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('account','household')),
  target_id uuid not null,
  requested_by uuid,
  step text not null default 'queued',
  done_at timestamptz,
  created_at timestamptz not null default now(),
  unique (kind, target_id)
);

-- Etkin plan: yuvaya bağlı aktif abonelik varsa 'family'
create or replace function public.household_plan(h uuid) returns text
language sql stable security definer set search_path = public, extensions as $$
  select coalesce((
    select e.plan from household_subscriptions hs
    join entitlements e on e.user_id = hs.purchaser_id
    where hs.household_id = h and e.status in ('active','grace','billing_issue')
      and (e.expires_at is null or e.expires_at > now())
  ), 'free')
$$;

create or replace function public.household_limits(h uuid) returns public.plan_limits
language sql stable security definer set search_path = public, extensions as $$
  select * from plan_limits where plan = public.household_plan(h)
$$;
