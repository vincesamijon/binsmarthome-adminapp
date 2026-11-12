create table if not exists public.product_discounts (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null unique
    references public.products(id) on delete cascade,
  discount_type text not null
    check (discount_type in ('percentage', 'fixed')),
  discount_value numeric(12, 2) not null
    check (discount_value > 0),
  starts_at date not null,
  ends_at date not null,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint product_discounts_valid_dates check (ends_at >= starts_at),
  constraint product_discounts_percentage_max check (
    discount_type <> 'percentage' or discount_value <= 100
  )
);

alter table public.product_discounts enable row level security;

drop policy if exists "Customers can view current product discounts"
  on public.product_discounts;
create policy "Customers can view current product discounts"
on public.product_discounts
for select to anon, authenticated
using (
  is_active
  and starts_at <= current_date
  and ends_at >= current_date
);

drop policy if exists "Authorized admin can view all product discounts"
  on public.product_discounts;
create policy "Authorized admin can view all product discounts"
on public.product_discounts
for select to authenticated
using (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
);

drop policy if exists "Authorized admin can add product discounts"
  on public.product_discounts;
create policy "Authorized admin can add product discounts"
on public.product_discounts
for insert to authenticated
with check (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
);

drop policy if exists "Authorized admin can update product discounts"
  on public.product_discounts;
create policy "Authorized admin can update product discounts"
on public.product_discounts
for update to authenticated
using (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
)
with check (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
);

drop policy if exists "Authorized admin can remove product discounts"
  on public.product_discounts;
create policy "Authorized admin can remove product discounts"
on public.product_discounts
for delete to authenticated
using (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
);

grant select on public.product_discounts to anon, authenticated;
grant insert, update, delete on public.product_discounts to authenticated;

create table if not exists public.product_discount_announcement_events (
  discount_id uuid not null
    references public.product_discounts(id) on delete cascade,
  event_type text not null
    check (event_type in ('new_discount', 'discount_ended')),
  announcement_id uuid references public.announcements(id) on delete set null,
  created_at timestamptz not null default now(),
  primary key (discount_id, event_type)
);

alter table public.product_discount_announcement_events
  enable row level security;

revoke all on public.product_discount_announcement_events
  from public, anon, authenticated;

create or replace function public.create_product_discount_announcement(
  p_discount_id uuid,
  p_event_type text
)
returns void
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  discount_row record;
  new_announcement_id uuid;
  announcement_title text;
  announcement_message text;
begin
  if p_event_type not in ('new_discount', 'discount_ended') then
    raise exception 'Unsupported product discount event';
  end if;

  select
    d.id as discount_id,
    d.product_id,
    d.discount_type,
    d.discount_value,
    d.starts_at,
    d.ends_at,
    p.model as product_name
  into discount_row
  from public.product_discounts as d
  join public.products as p on p.id = d.product_id
  where d.id = p_discount_id;

  if not found then
    return;
  end if;

  insert into public.product_discount_announcement_events (
    discount_id,
    event_type
  )
  values (discount_row.discount_id, p_event_type)
  on conflict (discount_id, event_type) do nothing;

  if not found then
    return;
  end if;

  if p_event_type = 'new_discount' then
    announcement_title := 'New product discount';
    if discount_row.discount_type = 'percentage' then
      announcement_message := format(
        'A %s%% discount is available on %s from %s through %s.',
        discount_row.discount_value,
        discount_row.product_name,
        discount_row.starts_at,
        discount_row.ends_at
      );
    else
      announcement_message := format(
        'A fixed discount of %s is available on %s from %s through %s.',
        discount_row.discount_value,
        discount_row.product_name,
        discount_row.starts_at,
        discount_row.ends_at
      );
    end if;
  else
    announcement_title := 'Product discount ended';
    announcement_message := format(
      'The discount on %s has ended.',
      discount_row.product_name
    );
  end if;

  insert into public.announcements (
    title,
    message,
    type,
    created_by
  )
  values (
    announcement_title,
    announcement_message,
    'sale',
    '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  )
  returning id into new_announcement_id;

  update public.product_discount_announcement_events
  set announcement_id = new_announcement_id
  where discount_id = discount_row.discount_id
    and event_type = p_event_type;

  insert into public.user_notifications (
    user_id,
    notification_type,
    type,
    title,
    body,
    message,
    data,
    announcement_id,
    is_read,
    read_at
  )
  select
    users.id,
    'announcement',
    'announcement',
    announcement_title,
    announcement_message,
    announcement_message,
    jsonb_build_object(
      'announcement_id', new_announcement_id,
      'announcement_type', 'sale',
      'discount_id', discount_row.discount_id,
      'product_id', discount_row.product_id,
      'event_type', p_event_type
    ),
    new_announcement_id,
    false,
    null
  from auth.users as users
  where coalesce(users.raw_app_meta_data ->> 'role', '') <> 'admin';
end;
$$;

revoke all on function public.create_product_discount_announcement(uuid, text)
  from public, anon, authenticated;

create or replace function public.notify_new_product_discount()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.create_product_discount_announcement(new.id, 'new_discount');
  return new;
end;
$$;

create or replace function public.notify_ended_product_discount()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if not old.is_active and new.is_active and new.ends_at >= current_date then
    perform public.create_product_discount_announcement(new.id, 'new_discount');
  elsif old.is_active and (
    not new.is_active
    or (new.ends_at < current_date and old.ends_at >= current_date)
  ) then
    perform public.create_product_discount_announcement(new.id, 'discount_ended');
  end if;
  return new;
end;
$$;

drop trigger if exists "Announce new product discounts"
  on public.product_discounts;
create trigger "Announce new product discounts"
after insert on public.product_discounts
for each row
when (new.is_active and new.ends_at >= current_date)
execute function public.notify_new_product_discount();

drop trigger if exists "Announce ended product discounts"
  on public.product_discounts;
create trigger "Announce ended product discounts"
after update of is_active, ends_at on public.product_discounts
for each row
execute function public.notify_ended_product_discount();

create or replace function public.notify_expired_product_discounts()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  expired_discount record;
begin
  for expired_discount in
    select d.id
    from public.product_discounts as d
    where d.is_active
      and d.ends_at < current_date
      and not exists (
        select 1
        from public.product_discount_announcement_events as event
        where event.discount_id = d.id
          and event.event_type = 'discount_ended'
      )
  loop
    perform public.create_product_discount_announcement(
      expired_discount.id,
      'discount_ended'
    );
  end loop;
end;
$$;

revoke all on function public.notify_expired_product_discounts()
  from public, anon, authenticated;

create extension if not exists pg_cron;

select cron.unschedule(jobid)
from cron.job
where jobname = 'notify-expired-product-discounts';

select cron.schedule(
  'notify-expired-product-discounts',
  '5 0 * * *',
  'select public.notify_expired_product_discounts();'
);

create or replace view public.active_product_discounts
with (security_invoker = true)
as
select
  p.id as product_id,
  p.model,
  p.category,
  p.price as original_price,
  p.stock,
  p.image_url,
  d.discount_type,
  d.discount_value,
  d.starts_at,
  d.ends_at,
  case
    when d.discount_type = 'percentage'
      then round((p.price * (1 - d.discount_value / 100))::numeric, 2)
    else greatest(p.price - d.discount_value, 0)
  end as sale_price
from public.product_discounts d
join public.products p on p.id = d.product_id
where d.is_active
  and d.starts_at <= current_date
  and d.ends_at >= current_date;

grant select on public.active_product_discounts to anon, authenticated;
