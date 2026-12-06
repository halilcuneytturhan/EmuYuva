-- İş akışları için RPC'ler. Hepsi auth.uid() üzerinden yetki kontrol eder.

create or replace function public._require_uid() returns uuid
language plpgsql stable as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated' using errcode = '28000'; end if;
  return auth.uid();
end $$;

create or replace function public._log(h uuid, k text, s text, g uuid default null, o uuid default null)
returns void language sql security definer set search_path = public, extensions as $$
  insert into activity(household_id, actor_id, kind, summary, guide_id, occurrence_id)
  values (h, auth.uid(), k, s, g, o)
$$;

create or replace function public._notify(u uuid, h uuid, k text, r text, t text, b text)
returns void language plpgsql security definer set search_path = public, extensions as $$
begin
  if u is null or u = auth.uid() then return; end if;
  insert into notification_outbox(user_id, household_id, kind, route, title, body)
  values (u, h, k, r, t, b);
end $$;

-- ---------------------------------------------------------------------------
-- Yuva
-- ---------------------------------------------------------------------------
create or replace function public.create_household(p_name text, p_timezone text)
returns uuid language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); h uuid; owned int; lim int;
begin
  select count(*) into owned from households where owner_id = uid and deleting_at is null;
  select coalesce(max(pl.max_owned_households), 1) into lim
    from entitlements e join plan_limits pl on pl.plan = e.plan
    where e.user_id = uid and e.status in ('active','grace','billing_issue');
  if owned >= coalesce(lim, 1) then raise exception 'limit_households'; end if;
  insert into households(name, timezone, owner_id) values (trim(p_name), coalesce(nullif(p_timezone,''), 'Europe/Istanbul'), uid)
    returning id into h;
  insert into household_members(household_id, user_id, role) values (h, uid, 'owner');
  update profiles set active_household_id = h where id = uid;
  perform public._log(h, 'household_created', 'Yuva oluşturuldu');
  return h;
end $$;

-- Davet kodu üretir; düz kod yalnız bir kez döner.
create or replace function public.create_invite(p_household uuid, p_role public.member_role, p_max_uses int, p_days int)
returns text language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); code text; my_role public.member_role;
begin
  my_role := public.member_role_of(p_household, uid);
  if my_role is null or my_role = 'member' then raise exception 'forbidden'; end if;
  if p_role = 'owner' or (my_role = 'admin' and p_role = 'admin') then raise exception 'forbidden_role'; end if;
  -- 10 karakter, karışması kolay harfler hariç alfabe, ~50 bit
  select string_agg(substr('ABCDEFGHJKLMNPQRSTUVWXYZ23456789', 1 + (get_byte(b, i) % 32), 1), '')
    into code from (select gen_random_bytes(10) b) x, generate_series(0, 9) i;
  insert into invites(household_id, code_hash, code_hint, role, max_uses, expires_at, created_by)
  values (p_household, encode(digest(code, 'sha256'), 'hex'), right(code, 2), p_role,
          greatest(1, least(coalesce(p_max_uses, 1), 20)), now() + make_interval(days => greatest(1, least(coalesce(p_days, 7), 30))), uid);
  return code;
end $$;

create or replace function public.revoke_invite(p_invite uuid) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  update invites set revoked_at = now()
  where id = p_invite and public.is_manager(household_id, public._require_uid());
  if not found then raise exception 'forbidden'; end if;
end $$;

-- Kabul öncesi önizleme: yuva adı ve üye sayısı
create or replace function public.preview_invite(p_code text)
returns table(household_name text, member_count int, role public.member_role, already_member boolean)
language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); inv invites;
begin
  select * into inv from invites where code_hash = encode(digest(upper(trim(p_code)), 'sha256'), 'hex');
  if inv.id is null or inv.revoked_at is not null or inv.expires_at < now() or inv.use_count >= inv.max_uses then
    raise exception 'invite_invalid';
  end if;
  return query select h.name, (select count(*)::int from household_members m where m.household_id = h.id),
    inv.role, public.is_member(h.id, uid)
    from households h where h.id = inv.household_id and h.deleting_at is null;
end $$;

create or replace function public.accept_invite(p_code text) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); inv invites; cnt int; lim int;
begin
  select * into inv from invites where code_hash = encode(digest(upper(trim(p_code)), 'sha256'), 'hex') for update;
  if inv.id is not null and inv.revoked_at is null and public.is_member(inv.household_id, uid) then
    update profiles set active_household_id = inv.household_id where id = uid;
    return inv.household_id;           -- tekrar katılım: kullanım tüketilmez, rol değişmez
  end if;
  if inv.id is null or inv.revoked_at is not null or inv.expires_at < now() or inv.use_count >= inv.max_uses then
    raise exception 'invite_invalid';
  end if;
  perform 1 from households where id = inv.household_id for update;
  select count(*) into cnt from household_members where household_id = inv.household_id;
  lim := (public.household_limits(inv.household_id)).max_members;
  if cnt >= lim then raise exception 'limit_members'; end if;
  insert into household_members(household_id, user_id, role) values (inv.household_id, uid, inv.role);
  update invites set use_count = use_count + 1 where id = inv.id;
  update profiles set active_household_id = inv.household_id where id = uid;
  perform public._log(inv.household_id, 'member_joined', 'Yeni üye katıldı');
  return inv.household_id;
end $$;

create or replace function public.set_member_role(p_household uuid, p_user uuid, p_role public.member_role)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid();
begin
  if public.member_role_of(p_household, uid) is distinct from 'owner' then raise exception 'forbidden'; end if;
  if p_role = 'owner' or p_user = uid then raise exception 'use_transfer_ownership'; end if;
  update household_members set role = p_role where household_id = p_household and user_id = p_user;
end $$;

create or replace function public.transfer_ownership(p_household uuid, p_new_owner uuid)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid();
begin
  if public.member_role_of(p_household, uid) is distinct from 'owner' then raise exception 'forbidden'; end if;
  if not public.is_member(p_household, p_new_owner) then raise exception 'not_member'; end if;
  update household_members set role = 'admin' where household_id = p_household and user_id = uid;
  update household_members set role = 'owner' where household_id = p_household and user_id = p_new_owner;
  update households set owner_id = p_new_owner where id = p_household;
  perform public._log(p_household, 'ownership_transferred', 'Yuva sahipliği devredildi');
end $$;

-- Ayrılma / çıkarma sonuçları önizlemesi
create or replace function public.member_exit_preview(p_household uuid, p_user uuid)
returns table(open_tasks int, private_guides int, shared_guides int)
language sql stable security definer set search_path = public, extensions as $$
  select
    (select count(*)::int from task_occurrences o where o.household_id = p_household and o.assignee_id = p_user and o.status in ('open','in_progress')),
    (select count(*)::int from guides g where g.household_id = p_household and g.created_by = p_user and g.visibility <> 'household' and g.deleted_at is null),
    (select count(*)::int from guides g where g.household_id = p_household and g.created_by = p_user and g.visibility = 'household' and g.deleted_at is null)
  where public.is_member(p_household)
$$;

-- Yaşam döngüsü kuralı:
--  * Ortak ("household") rehberler yuvada kalır, sahibi null olur.
--  * "Sadece ben" ve "Seçtiğim üyeler" rehberleri yumuşak silinir (30 gün sonra temizlenir).
--  * Açık işler sorumlusuz kalır ve Yuvam'da yeniden atama için gösterilir.
create or replace function public.remove_member(p_household uuid, p_user uuid)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); target_role public.member_role; my_role public.member_role;
begin
  my_role := public.member_role_of(p_household, uid);
  target_role := public.member_role_of(p_household, p_user);
  if target_role is null then return; end if;
  if target_role = 'owner' then raise exception 'owner_must_transfer'; end if;
  if p_user <> uid and not coalesce(my_role = 'owner' or (my_role = 'admin' and target_role = 'member'), false) then
    raise exception 'forbidden';
  end if;
  delete from household_members where household_id = p_household and user_id = p_user;
  update guides set deleted_at = now() where household_id = p_household and created_by = p_user and visibility <> 'household' and deleted_at is null;
  update guides set created_by = null where household_id = p_household and created_by = p_user and visibility = 'household';
  delete from guide_shares s using guides g where s.guide_id = g.id and g.household_id = p_household and s.user_id = p_user;
  update task_occurrences set assignee_id = null where household_id = p_household and assignee_id = p_user and status in ('open','in_progress');
  update task_series set assignee_id = null where household_id = p_household and assignee_id = p_user;
  update task_series set backup_id = null where household_id = p_household and backup_id = p_user;
  update handovers set status = 'cancelled', resolved_at = now() where household_id = p_household and status = 'pending' and (to_user = p_user or from_user = p_user);
  update profiles set active_household_id = null where id = p_user and active_household_id = p_household;
  perform public._log(p_household, 'member_left', case when p_user = uid then 'Bir üye ayrıldı' else 'Bir üye çıkarıldı' end);
end $$;

-- ---------------------------------------------------------------------------
-- Rehber kaydetme: sürüm kontrolü + geçmiş + kota
-- p_guide JSON: {id?, household_id, title, summary, category, location_hint,
--   contact_name, contact_phone, tags[], visibility, shared_with[], steps[]}
-- p_expected_version: düzenlemede istemcinin gördüğü sürüm. Uyuşmazsa
-- 'version_conflict' fırlatılır, istemci çakışma ekranını gösterir.
-- ---------------------------------------------------------------------------
create or replace function public.save_guide(p_guide jsonb, p_expected_version int default null)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); g guides; gid uuid; h uuid; active_cnt int; lim public.plan_limits;
  vis public.visibility; s text; i int := 0; snap jsonb; keep int;
begin
  gid := nullif(p_guide->>'id', '')::uuid;
  vis := coalesce(p_guide->>'visibility', 'household')::public.visibility;
  if gid is not null then
    select * into g from guides where id = gid for update;
  end if;

  if g.id is null then
    h := (p_guide->>'household_id')::uuid;
    if not public.is_member(h, uid) then raise exception 'forbidden'; end if;
    lim := public.household_limits(h);
    select count(*) into active_cnt from guides where household_id = h and deleted_at is null and archived_at is null;
    if active_cnt >= lim.max_active_guides then raise exception 'limit_guides'; end if;
    insert into guides(id, household_id, title, visibility, created_by, updated_by, version)
    values (coalesce(gid, gen_random_uuid()), h, coalesce(nullif(trim(p_guide->>'title'), ''), 'Adsız rehber'), vis, uid, uid, 0)
    returning * into g;
  else
    if not public.can_edit_guide(g.id, uid) then raise exception 'forbidden'; end if;
    if p_expected_version is not null and p_expected_version <> g.version then
      raise exception 'version_conflict' using detail = g.version::text;
    end if;
    if vis <> g.visibility and not public.can_manage_guide(g.id, uid) then raise exception 'forbidden_visibility'; end if;
  end if;

  update guides set
    title = coalesce(nullif(trim(p_guide->>'title'), ''), title),
    summary = coalesce(p_guide->>'summary', ''),
    category = coalesce(nullif(p_guide->>'category', ''), 'genel'),
    location_hint = coalesce(p_guide->>'location_hint', ''),
    contact_name = coalesce(p_guide->>'contact_name', ''),
    contact_phone = coalesce(p_guide->>'contact_phone', ''),
    tags = coalesce(array(select jsonb_array_elements_text(p_guide->'tags')), '{}'),
    visibility = vis,
    updated_by = uid,
    version = g.version + 1
  where id = g.id returning * into g;

  delete from guide_steps where guide_id = g.id;
  for s in select jsonb_array_elements_text(coalesce(p_guide->'steps', '[]')) loop
    if length(trim(s)) > 0 then
      i := i + 1;
      insert into guide_steps(guide_id, position, body) values (g.id, i, trim(s));
    end if;
  end loop;

  if vis = 'selected' then
    delete from guide_shares where guide_id = g.id;
    insert into guide_shares(guide_id, user_id)
      select g.id, x::uuid from jsonb_array_elements_text(coalesce(p_guide->'shared_with', '[]')) x
      where public.is_member(g.household_id, x::uuid)
      on conflict do nothing;
  elsif vis <> 'selected' then
    delete from guide_shares where guide_id = g.id;
  end if;

  update guides set search_text = public.tr_fold(title || ' ' || summary || ' ' || array_to_string(tags, ' ') || ' ' || category || ' ' ||
    coalesce((select string_agg(body, ' ') from guide_steps where guide_id = g.id), ''))
  where id = g.id;

  snap := jsonb_build_object('title', g.title, 'summary', g.summary, 'category', g.category,
    'location_hint', g.location_hint, 'contact_name', g.contact_name, 'contact_phone', g.contact_phone,
    'tags', to_jsonb(g.tags), 'steps', coalesce((select jsonb_agg(body order by position) from guide_steps where guide_id = g.id), '[]'));
  insert into guide_versions(guide_id, version, snapshot, edited_by) values (g.id, g.version, snap, uid);
  keep := (public.household_limits(g.household_id)).history_versions;
  delete from guide_versions where guide_id = g.id and version <= g.version - keep;

  if g.visibility = 'household' then
    perform public._log(g.household_id, case when g.version = 1 then 'guide_created' else 'guide_updated' end,
      case when g.version = 1 then 'Yeni rehber eklendi' else 'Rehber güncellendi' end, g.id);
  end if;
  return jsonb_build_object('id', g.id, 'version', g.version);
end $$;

create or replace function public.set_guide_flags(p_guide uuid, p_pinned boolean default null,
  p_archived boolean default null, p_deleted boolean default null)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); g guides; lim public.plan_limits; active_cnt int;
begin
  select * into g from guides where id = p_guide for update;
  if g.id is null then raise exception 'not_found'; end if;
  if p_pinned is not null and not public.can_view_guide(g.id, uid) then raise exception 'forbidden'; end if;
  if (p_archived is not null or p_deleted is not null) and not public.can_manage_guide(g.id, uid) then raise exception 'forbidden'; end if;
  -- geri yükleme limit kontrolüne tabi
  if (p_archived = false and g.archived_at is not null) or (p_deleted = false and g.deleted_at is not null) then
    lim := public.household_limits(g.household_id);
    select count(*) into active_cnt from guides where household_id = g.household_id and deleted_at is null and archived_at is null;
    if active_cnt >= lim.max_active_guides then raise exception 'limit_guides'; end if;
  end if;
  update guides set
    pinned = coalesce(p_pinned, pinned),
    archived_at = case when p_archived is null then archived_at when p_archived then now() else null end,
    deleted_at = case when p_deleted is null then deleted_at when p_deleted then now() else null end
  where id = g.id;
end $$;

create or replace function public.verify_guide(p_guide uuid) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not public.can_view_guide(p_guide, public._require_uid()) then raise exception 'forbidden'; end if;
  update guides set verified_at = now(), verified_by = auth.uid() where id = p_guide;
end $$;

-- Arama: Türkçe katlama, erişim kuralları RLS ile aynı
create or replace function public.search_guides(p_household uuid, p_query text)
returns setof public.guides language sql stable security invoker set search_path = public, extensions as $$
  select * from guides
  where household_id = p_household and deleted_at is null
    and (p_query is null or p_query = '' or search_text like '%' || public.tr_fold(p_query) || '%')
  order by pinned desc, updated_at desc
  limit 200
$$;

-- ---------------------------------------------------------------------------
-- İşler
-- ---------------------------------------------------------------------------
create or replace function public.create_task(p jsonb) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); s task_series; h uuid; occ uuid;
begin
  h := (p->>'household_id')::uuid;
  if not public.is_member(h, uid) then raise exception 'forbidden'; end if;
  if nullif(p->>'assignee_id','') is not null and not public.is_member(h, (p->>'assignee_id')::uuid) then raise exception 'not_member'; end if;
  if nullif(p->>'guide_id','') is not null and not public.can_view_guide((p->>'guide_id')::uuid, uid) then raise exception 'forbidden'; end if;
  insert into task_series(household_id, title, description, recurrence, weekdays, month_day, due_time, priority,
    assignee_id, backup_id, guide_id, remind_minutes_before, starts_on, created_by)
  values (h, trim(p->>'title'), coalesce(p->>'description', ''), coalesce(p->>'recurrence', 'once')::public.recurrence,
    coalesce(array(select jsonb_array_elements_text(p->'weekdays')::int), '{}'),
    nullif(p->>'month_day', '')::int, nullif(p->>'due_time', '')::time, coalesce((p->>'priority')::int, 1),
    nullif(p->>'assignee_id', '')::uuid, nullif(p->>'backup_id', '')::uuid, nullif(p->>'guide_id', '')::uuid,
    nullif(p->>'remind_minutes_before', '')::int, (p->>'starts_on')::date, uid)
  returning * into s;
  insert into task_occurrences(series_id, household_id, due_on, assignee_id)
  values (s.id, h, s.starts_on, s.assignee_id) returning id into occ;
  perform public._log(h, 'task_created', 'Yeni iş eklendi', null, occ);
  perform public._notify(s.assignee_id, h, 'assigned', '/tasks/' || occ, 'Sana yeni bir iş atandı', s.title);
  return occ;
end $$;

-- Tamamlama idempotenttir: tekrar çağrılırsa ikinci gerçekleşme oluşmaz.
create or replace function public.complete_occurrence(p_occurrence uuid) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); o task_occurrences; s task_series; nd date; nxt uuid;
begin
  select * into o from task_occurrences where id = p_occurrence for update;
  if o.id is null or not public.is_member(o.household_id, uid) then raise exception 'forbidden'; end if;
  select * into s from task_series where id = o.series_id;
  if o.status = 'cancelled' then raise exception 'cancelled'; end if;
  if o.status <> 'done' then
    update task_occurrences set status = 'done', completed_at = now(), completed_by = uid, version = version + 1 where id = o.id;
    update handovers set status = 'cancelled', resolved_at = now() where occurrence_id = o.id and status = 'pending';
    perform public._log(o.household_id, 'task_done', 'Bir iş tamamlandı', null, o.id);
  end if;
  if s.active then
    nd := public.next_due(s, o.due_on);
    if nd is not null then
      insert into task_occurrences(series_id, household_id, due_on, assignee_id)
      values (s.id, s.household_id, nd, s.assignee_id)
      on conflict (series_id, due_on) do nothing;
      select id into nxt from task_occurrences where series_id = s.id and due_on = nd;
    end if;
  end if;
  return nxt;
end $$;

create or replace function public.set_occurrence_status(p_occurrence uuid, p_status public.task_status)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare o task_occurrences;
begin
  select * into o from task_occurrences where id = p_occurrence for update;
  if o.id is null or not public.is_member(o.household_id, public._require_uid()) then raise exception 'forbidden'; end if;
  if p_status = 'done' then perform public.complete_occurrence(p_occurrence); return; end if;
  update task_occurrences set status = p_status, version = version + 1,
    completed_at = null, completed_by = null where id = o.id;
  if p_status = 'cancelled' then
    update handovers set status = 'cancelled', resolved_at = now() where occurrence_id = o.id and status = 'pending';
  end if;
end $$;

-- Tekrar düzeni güncelleme: scope 'this' => yalnız bu gerçekleşme;
-- 'future' => seri güncellenir ve bu tarihten sonraki AÇIK gerçekleşmeler silinip yeniden üretilir.
create or replace function public.update_task(p_occurrence uuid, p jsonb, p_scope text)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); o task_occurrences; s task_series; new_assignee uuid;
begin
  select * into o from task_occurrences where id = p_occurrence for update;
  if o.id is null or not public.is_member(o.household_id, uid) then raise exception 'forbidden'; end if;
  select * into s from task_series where id = o.series_id for update;
  new_assignee := nullif(p->>'assignee_id', '')::uuid;
  if new_assignee is not null and not public.is_member(o.household_id, new_assignee) then raise exception 'not_member'; end if;
  if p_scope = 'this' then
    update task_occurrences set due_on = coalesce((p->>'due_on')::date, due_on), assignee_id = new_assignee, version = version + 1
      where id = o.id;
  else
    update task_series set
      title = coalesce(nullif(trim(p->>'title'), ''), title),
      description = coalesce(p->>'description', description),
      recurrence = coalesce((p->>'recurrence')::public.recurrence, recurrence),
      weekdays = coalesce(array(select jsonb_array_elements_text(p->'weekdays')::int), weekdays),
      month_day = coalesce(nullif(p->>'month_day', '')::int, month_day),
      due_time = case when p ? 'due_time' then nullif(p->>'due_time', '')::time else due_time end,
      priority = coalesce((p->>'priority')::int, priority),
      assignee_id = new_assignee,
      backup_id = nullif(p->>'backup_id', '')::uuid,
      guide_id = case when p ? 'guide_id' then nullif(p->>'guide_id', '')::uuid else guide_id end,
      remind_minutes_before = case when p ? 'remind_minutes_before' then nullif(p->>'remind_minutes_before', '')::int else remind_minutes_before end
    where id = s.id;
    delete from task_occurrences where series_id = s.id and due_on > o.due_on and status = 'open';
    update task_occurrences set assignee_id = new_assignee, due_on = coalesce((p->>'due_on')::date, due_on), version = version + 1
      where id = o.id and status in ('open', 'in_progress');
  end if;
  if new_assignee is distinct from o.assignee_id then
    perform public._notify(new_assignee, o.household_id, 'assigned', '/tasks/' || o.id, 'Sana yeni bir iş atandı', s.title);
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- Devir
-- ---------------------------------------------------------------------------
-- Özel rehber erişim kontrolü: bağlı rehber alıcıya kapalıysa istemci uyarı gösterir.
create or replace function public.handover_access_check(p_occurrence uuid, p_to uuid)
returns table(guide_id uuid, recipient_can_view boolean, caller_can_share boolean)
language sql stable security definer set search_path = public, extensions as $$
  select s.guide_id, public.can_view_guide(s.guide_id, p_to), public.can_manage_guide(s.guide_id, auth.uid())
  from task_occurrences o join task_series s on s.id = o.series_id
  where o.id = p_occurrence and s.guide_id is not null and public.is_member(o.household_id)
$$;

create or replace function public.request_handover(p_occurrence uuid, p_to uuid, p_note text, p_share_guide boolean default false)
returns uuid language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); o task_occurrences; s task_series; hid uuid;
begin
  select * into o from task_occurrences where id = p_occurrence for update;
  if o.id is null or not public.is_member(o.household_id, uid) then raise exception 'forbidden'; end if;
  if o.status in ('done', 'cancelled') then raise exception 'task_closed'; end if;
  if not public.is_member(o.household_id, p_to) or p_to = uid then raise exception 'invalid_recipient'; end if;
  if o.assignee_id is not null and o.assignee_id <> uid and not public.is_manager(o.household_id, uid) then raise exception 'forbidden'; end if;
  select * into s from task_series where id = o.series_id;
  if p_share_guide and s.guide_id is not null and not public.can_manage_guide(s.guide_id, uid) then raise exception 'forbidden_share'; end if;
  insert into handovers(household_id, occurrence_id, from_user, to_user, note, share_guide)
  values (o.household_id, o.id, coalesce(o.assignee_id, uid), p_to, coalesce(p_note, ''), coalesce(p_share_guide, false))
  returning id into hid;
  perform public._notify(p_to, o.household_id, 'handover_request', '/handovers/' || hid, 'Devir isteği', s.title);
  return hid;
exception when unique_violation then
  raise exception 'handover_pending';
end $$;

-- Eşzamanlı yanıtlar satır kilidiyle sıralanır; ikinci yanıt 'handover_resolved' alır.
create or replace function public.respond_handover(p_handover uuid, p_accept boolean)
returns void language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); hv handovers; o task_occurrences; s task_series;
begin
  select * into hv from handovers where id = p_handover for update;
  if hv.id is null or hv.to_user <> uid then raise exception 'forbidden'; end if;
  if hv.status <> 'pending' then raise exception 'handover_resolved'; end if;
  select * into o from task_occurrences where id = hv.occurrence_id for update;
  if o.status in ('done', 'cancelled') then
    update handovers set status = 'expired', resolved_at = now() where id = hv.id;
    raise exception 'task_closed';
  end if;
  if not public.is_member(hv.household_id, uid) then raise exception 'forbidden'; end if;
  if p_accept then
    update task_occurrences set assignee_id = uid, version = version + 1 where id = o.id;
    select * into s from task_series where id = o.series_id;
    if hv.share_guide and s.guide_id is not null then
      insert into guide_shares(guide_id, user_id)
      select s.guide_id, uid from guides g where g.id = s.guide_id and g.visibility = 'selected'
      on conflict do nothing;
    end if;
    update handovers set status = 'accepted', resolved_at = now() where id = hv.id;
    perform public._log(hv.household_id, 'handover_accepted', 'Bir iş devralındı', null, o.id);
  else
    update handovers set status = 'rejected', resolved_at = now() where id = hv.id;
    perform public._log(hv.household_id, 'handover_rejected', 'Bir devir isteği reddedildi', null, o.id);
  end if;
  perform public._notify(hv.from_user, hv.household_id, 'handover_result', '/tasks/' || o.id,
    case when p_accept then 'Devir kabul edildi' else 'Devir reddedildi' end, '');
end $$;

create or replace function public.cancel_handover(p_handover uuid) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  update handovers set status = 'cancelled', resolved_at = now()
  where id = p_handover and status = 'pending' and (from_user = public._require_uid() or public.is_manager(household_id));
end $$;

-- ---------------------------------------------------------------------------
-- Prova
-- ---------------------------------------------------------------------------
create or replace function public.invite_trial(p_guide uuid, p_tester uuid) returns uuid
language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); g guides; tid uuid;
begin
  select * into g from guides where id = p_guide;
  if not public.can_view_guide(p_guide, uid) then raise exception 'forbidden'; end if;
  if not public.can_view_guide(p_guide, p_tester) then raise exception 'tester_no_access'; end if;
  insert into trial_requests(household_id, guide_id, requested_by, tester_id) values (g.household_id, g.id, uid, p_tester)
    returning id into tid;
  perform public._notify(p_tester, g.household_id, 'trial', '/guides/' || g.id || '?trial=' || tid, 'Bir rehberi dener misin?', 'Prova daveti');
  return tid;
end $$;

create or replace function public.submit_feedback(p_guide uuid, p_kind text, p_note text, p_step uuid default null, p_trial uuid default null)
returns uuid language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid(); g guides; fid uuid;
begin
  select * into g from guides where id = p_guide;
  if not public.can_view_guide(p_guide, uid) then raise exception 'forbidden'; end if;
  insert into guide_feedback(household_id, guide_id, trial_id, step_id, kind, note, author_id, resolved_at)
  values (g.household_id, g.id, p_trial, p_step, p_kind, coalesce(p_note, ''), uid, case when p_kind = 'completed' then now() end)
  returning id into fid;
  if p_trial is not null then
    update trial_requests set status = 'done' where id = p_trial and tester_id = uid;
  end if;
  if p_kind <> 'completed' then
    perform public._notify(g.created_by, g.household_id, 'feedback', '/guides/' || g.id, 'Rehberine geri bildirim geldi', g.title);
  end if;
  return fid;
end $$;

create or replace function public.resolve_feedback(p_feedback uuid) returns void
language plpgsql security definer set search_path = public, extensions as $$
declare f guide_feedback;
begin
  select * into f from guide_feedback where id = p_feedback;
  if f.id is null or not public.can_edit_guide(f.guide_id, public._require_uid()) then raise exception 'forbidden'; end if;
  update guide_feedback set resolved_at = now(), resolved_by = auth.uid() where id = f.id and resolved_at is null;
end $$;

-- ---------------------------------------------------------------------------
-- Abonelik: hakkı yuvaya bağla (bir satın alma = bir yuva)
-- ---------------------------------------------------------------------------
create or replace function public.attach_subscription(p_household uuid) returns void
language plpgsql security definer set search_path = public, extensions as $$
declare uid uuid := public._require_uid();
begin
  if not public.is_manager(p_household, uid) then raise exception 'forbidden'; end if;
  if not exists (select 1 from entitlements where user_id = uid and status in ('active','grace','billing_issue')) then
    raise exception 'no_entitlement';
  end if;
  if exists (select 1 from household_subscriptions where household_id = p_household and purchaser_id <> uid) then
    raise exception 'household_has_subscription';
  end if;
  insert into household_subscriptions(household_id, purchaser_id) values (p_household, uid)
  on conflict (purchaser_id) do update set household_id = excluded.household_id, attached_at = now();
end $$;

-- Kota: atomik ve idempotent. Aynı anahtar ikinci kez tüketmez.
-- Edge Function service_role ile çağırır.
create or replace function public.consume_quota(p_household uuid, p_user uuid, p_metric text, p_amount int, p_key text, p_kind text)
returns jsonb language plpgsql security definer set search_path = public, extensions as $$
declare lim public.plan_limits; cap int; used_now int; v_period text := to_char(now() at time zone 'UTC', 'YYYY-MM'); existing ai_jobs;
begin
  select * into existing from ai_jobs where idempotency_key = p_key;
  if existing.id is not null then
    return jsonb_build_object('ok', true, 'job_id', existing.id, 'replay', true, 'status', existing.status, 'result', existing.result);
  end if;
  if not public.is_member(p_household, p_user) then raise exception 'forbidden'; end if;
  lim := public.household_limits(p_household);
  cap := case p_metric when 'ai_ops' then lim.ai_ops_month else lim.transcription_seconds_month end;
  insert into usage_counters(household_id, period, metric, used) values (p_household, v_period, p_metric, 0)
    on conflict do nothing;
  update usage_counters set used = used + p_amount
    where household_id = p_household and period = v_period and metric = p_metric and used + p_amount <= cap
    returning used into used_now;
  if used_now is null then
    return jsonb_build_object('ok', false, 'error', 'quota_exceeded');
  end if;
  insert into ai_jobs(idempotency_key, household_id, user_id, kind, cost)
    values (p_key, p_household, p_user, p_kind, p_amount) returning id into existing.id;
  return jsonb_build_object('ok', true, 'job_id', existing.id, 'replay', false, 'remaining', cap - used_now);
end $$;

-- Başarısız işte kota iadesi (bir kez)
create or replace function public.refund_quota(p_job uuid, p_metric text, p_error text) returns void
language plpgsql security definer set search_path = public, extensions as $$
declare j ai_jobs;
begin
  select * into j from ai_jobs where id = p_job for update;
  if j.status <> 'running' then return; end if;
  update ai_jobs set status = 'failed', error_code = p_error, finished_at = now() where id = j.id;
  update usage_counters set used = greatest(0, used - j.cost)
    where household_id = j.household_id and period = to_char(j.created_at at time zone 'UTC', 'YYYY-MM') and metric = p_metric;
end $$;

-- Yalnız service_role çağırabilsin
revoke execute on function public.consume_quota(uuid, uuid, text, int, text, text) from public, anon, authenticated;
revoke execute on function public.refund_quota(uuid, text, text) from public, anon, authenticated;
revoke execute on function public._notify(uuid, uuid, text, text, text, text) from public, anon, authenticated;
revoke execute on function public._log(uuid, text, text, uuid, uuid) from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Hesap / yuva silme (tekrar denenebilir)
-- ---------------------------------------------------------------------------
create or replace function public.account_deletion_blockers()
returns table(household_id uuid, household_name text, member_count int)
language sql stable security definer set search_path = public, extensions as $$
  select h.id, h.name, (select count(*)::int from household_members m where m.household_id = h.id)
  from households h where h.owner_id = auth.uid() and h.deleting_at is null
$$;

create or replace function public.delete_household(p_household uuid) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  if public.member_role_of(p_household, public._require_uid()) is distinct from 'owner' then raise exception 'forbidden'; end if;
  update households set deleting_at = coalesce(deleting_at, now()) where id = p_household;
  insert into deletion_jobs(kind, target_id, requested_by) values ('household', p_household, auth.uid())
    on conflict (kind, target_id) do nothing;
end $$;
