-- 1.1: yuvaya özel renk (Aile planı). Yalnız ekleme yapar; 1.0 etkilenmez.
-- Plan biterse kayıtlı renk durur, uygulama varsayılan rengi gösterir.
alter table public.households add column if not exists color text
  check (color in ('gece', 'orman', 'mor', 'kiremit', 'petrol'));

create or replace function public._household_color_guard() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
begin
  if new.color is not null and new.color is distinct from old.color and public.household_plan(new.id) <> 'family' then
    raise exception 'plan_required';
  end if;
  return new;
end $$;
revoke execute on function public._household_color_guard() from public, anon, authenticated;

drop trigger if exists households_color_guard on public.households;
create trigger households_color_guard before update of color on public.households
  for each row execute function public._household_color_guard();

-- Kimin değiştirebileceğini mevcut households_update kuralı belirler (sahip ve yönetici).
grant update (color) on public.households to authenticated;
