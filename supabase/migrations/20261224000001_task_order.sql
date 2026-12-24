-- 1.1: aile işlerinin ortak sırası. Yalnız ekleme yapar; 1.0 bu sütunu okumaz, etkilenmez.
alter table public.task_series add column if not exists sort_order int;

create or replace function public.set_task_order(p_household uuid, p_series uuid[]) returns void
language plpgsql security definer set search_path = public, extensions as $$
begin
  if not public.is_member(p_household, public._require_uid()) then raise exception 'forbidden'; end if;
  if coalesce(cardinality(p_series), 0) > 1000 then raise exception 'too_many'; end if;
  update task_series s set sort_order = o.ord
    from unnest(p_series) with ordinality as o(id, ord)
   where s.id = o.id and s.household_id = p_household and s.sort_order is distinct from o.ord;
end $$;

revoke execute on function public.set_task_order(uuid, uuid[]) from public, anon;
grant execute on function public.set_task_order(uuid, uuid[]) to authenticated;
