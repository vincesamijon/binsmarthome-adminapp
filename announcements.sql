create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  message text not null,
  type text not null check (type in ('general', 'sale', 'product_update')),
  created_by uuid not null references auth.users(id),
  published_at timestamptz not null default now()
);

create table if not exists public.user_notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  notification_type text not null,
  type text not null,
  title text not null,
  body text not null,
  message text not null,
  data jsonb not null default '{}'::jsonb,
  announcement_id uuid references public.announcements(id) on delete set null,
  is_read boolean not null default false,
  read_at timestamptz,
  created_at timestamptz not null default now()
);

alter table public.user_notifications
  add column if not exists id uuid default gen_random_uuid(),
  add column if not exists user_id uuid references auth.users(id) on delete cascade,
  add column if not exists notification_type text,
  add column if not exists type text,
  add column if not exists title text,
  add column if not exists body text,
  add column if not exists message text,
  add column if not exists data jsonb not null default '{}'::jsonb,
  add column if not exists announcement_id uuid
    references public.announcements(id) on delete set null,
  add column if not exists is_read boolean not null default false,
  add column if not exists read_at timestamptz,
  add column if not exists created_at timestamptz not null default now();

alter table public.announcements enable row level security;
alter table public.user_notifications enable row level security;

drop policy if exists "Admins can view announcements"
  on public.announcements;
create policy "Admins can view announcements"
on public.announcements
for select to authenticated
using (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and auth.jwt() -> 'app_metadata' ->> 'role' = 'admin'
);

drop policy if exists "Customers can view their notifications"
  on public.user_notifications;
create policy "Customers can view their notifications"
on public.user_notifications
for select to authenticated
using (auth.uid() = user_id);

drop policy if exists "Customers can mark their notifications read"
  on public.user_notifications;
create policy "Customers can mark their notifications read"
on public.user_notifications
for update to authenticated
using (auth.uid() = user_id)
with check (auth.uid() = user_id);

grant select on public.announcements to authenticated;
grant select on public.user_notifications to authenticated;
revoke update on public.user_notifications from authenticated;
grant update (is_read, read_at) on public.user_notifications to authenticated;

create or replace function public.publish_announcement(
  p_title text,
  p_message text,
  p_type text
)
returns integer
language plpgsql
security definer
set search_path = public, auth
as $$
declare
  new_announcement_id uuid;
  recipient_count integer;
begin
  if auth.uid() is distinct from
       '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
     or (auth.jwt() -> 'app_metadata' ->> 'role') is distinct from 'admin' then
    raise exception 'Only the authorized admin can publish announcements';
  end if;

  if nullif(btrim(p_title), '') is null
     or length(btrim(p_title)) > 100 then
    raise exception 'Announcement title must be between 1 and 100 characters';
  end if;

  if nullif(btrim(p_message), '') is null
     or length(btrim(p_message)) > 1000 then
    raise exception 'Announcement message must be between 1 and 1000 characters';
  end if;

  if p_type is null
     or p_type not in ('general', 'sale', 'product_update') then
    raise exception 'Unsupported announcement type';
  end if;

  insert into public.announcements (title, message, type, created_by)
  values (btrim(p_title), btrim(p_message), p_type, auth.uid())
  returning id into new_announcement_id;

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
    btrim(p_title),
    btrim(p_message),
    btrim(p_message),
    jsonb_build_object(
      'announcement_id', new_announcement_id,
      'announcement_type', p_type
    ),
    new_announcement_id,
    false,
    null
  from auth.users as users
  where users.id <> auth.uid()
    and coalesce(users.raw_app_meta_data ->> 'role', '') <> 'admin';

  get diagnostics recipient_count = row_count;
  return recipient_count;
end;
$$;

revoke all on function public.publish_announcement(text, text, text)
  from public;
grant execute on function public.publish_announcement(text, text, text)
  to authenticated;
