-- Sadeleştirme: devir artık onay beklemez; iş doğrudan yeni kişiye geçer ve ona bildirim gider.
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

  -- Eski sürümden kalan bekleyen istek varsa kapat.
  update handovers set status = 'cancelled', resolved_at = now() where occurrence_id = o.id and status = 'pending';

  insert into handovers(household_id, occurrence_id, from_user, to_user, note, share_guide, status, resolved_at)
  values (o.household_id, o.id, coalesce(o.assignee_id, uid), p_to, coalesce(p_note, ''), coalesce(p_share_guide, false), 'accepted', now())
  returning id into hid;

  update task_occurrences set assignee_id = p_to, version = version + 1 where id = o.id;
  if p_share_guide and s.guide_id is not null then
    insert into guide_shares(guide_id, user_id)
    select s.guide_id, p_to from guides g where g.id = s.guide_id and g.visibility = 'selected'
    on conflict do nothing;
  end if;

  perform public._log(o.household_id, 'handover_accepted', 'Bir iş devredildi', null, o.id);
  perform public._notify(p_to, o.household_id, 'handover_request', '/tasks/' || o.id, 'Sana bir iş devredildi', s.title);
  return hid;
end $$;
