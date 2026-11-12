create table if not exists public.delivery_fee_promotions (
  municipality text primary key,
  promotion_fee numeric(12, 2) not null
    check (promotion_fee >= 0),
  promotion_type text not null default 'fixed',
  promotion_percentage numeric(5, 2),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  created_at timestamptz not null default now(),
  constraint delivery_fee_promotions_valid_dates
    check (ends_at > starts_at)
);

alter table public.delivery_fee_promotions
  add column if not exists promotion_type text not null default 'fixed',
  add column if not exists promotion_percentage numeric(5, 2);

alter table public.delivery_fee_promotions
  drop constraint if exists delivery_fee_promotions_valid_promotion;
alter table public.delivery_fee_promotions
  add constraint delivery_fee_promotions_valid_promotion
  check (
    (promotion_type = 'fixed' and promotion_percentage is null)
    or (
      promotion_type = 'free'
      and promotion_fee = 0
      and promotion_percentage is null
    )
    or (
      promotion_type = 'percentage'
      and promotion_percentage > 0
      and promotion_percentage <= 100
    )
  );

alter table public.delivery_fee_promotions enable row level security;

drop policy if exists "Customers can view current delivery fee promotions"
  on public.delivery_fee_promotions;
create policy "Customers can view current delivery fee promotions"
on public.delivery_fee_promotions
for select to anon, authenticated
using (starts_at <= now() and ends_at > now());

drop policy if exists "Authorized admin can view all delivery fee promotions"
  on public.delivery_fee_promotions;
create policy "Authorized admin can view all delivery fee promotions"
on public.delivery_fee_promotions
for select to authenticated
using (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
);

drop policy if exists "Authorized admin can add delivery fee promotions"
  on public.delivery_fee_promotions;
create policy "Authorized admin can add delivery fee promotions"
on public.delivery_fee_promotions
for insert to authenticated
with check (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
);

drop policy if exists "Authorized admin can update delivery fee promotions"
  on public.delivery_fee_promotions;
create policy "Authorized admin can update delivery fee promotions"
on public.delivery_fee_promotions
for update to authenticated
using (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
)
with check (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
);

drop policy if exists "Authorized admin can remove delivery fee promotions"
  on public.delivery_fee_promotions;
create policy "Authorized admin can remove delivery fee promotions"
on public.delivery_fee_promotions
for delete to authenticated
using (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
);

grant select on public.delivery_fee_promotions to anon, authenticated;
grant insert, update, delete on public.delivery_fee_promotions to authenticated;
grant select on public.delivery_rates to anon, authenticated;

create or replace view public.effective_delivery_rates
with (security_invoker = true)
as
with rates_and_promotions as (
  select
    rates.municipality,
    rates.delivery_fee as original_delivery_fee,
    promotions.promotion_type,
    promotions.promotion_percentage,
    promotions.starts_at,
    promotions.ends_at,
    case promotions.promotion_type
      when 'free' then 0::numeric
      when 'percentage' then round(
        rates.delivery_fee * (1 - promotions.promotion_percentage / 100),
        2
      )
      when 'fixed' then promotions.promotion_fee
      else null
    end as calculated_promotion_fee
  from public.delivery_rates as rates
  left join public.delivery_fee_promotions as promotions
    on promotions.municipality = rates.municipality
    and promotions.starts_at <= now()
    and promotions.ends_at > now()
), effective_rates as (
  select
    *,
    coalesce(calculated_promotion_fee < original_delivery_fee, false)
      as has_active_promotion
  from rates_and_promotions
)
select
  municipality,
  original_delivery_fee,
  case
    when has_active_promotion then calculated_promotion_fee
    else original_delivery_fee
  end as delivery_fee,
  has_active_promotion,
  case
    when has_active_promotion then calculated_promotion_fee
    else null
  end as promotion_fee,
  case when has_active_promotion then starts_at else null end
    as promotion_starts_at,
  case when has_active_promotion then ends_at else null end
    as promotion_ends_at,
  case when has_active_promotion then promotion_type else null end
    as promotion_type,
  case when has_active_promotion then promotion_percentage else null end
    as promotion_percentage
from effective_rates;

grant select on public.effective_delivery_rates to anon, authenticated;
