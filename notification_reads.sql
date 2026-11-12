create table if not exists public.notification_reads (
  user_id uuid not null references auth.users(id) on delete cascade,
  order_id text not null,
  read_at timestamptz not null default now(),
  primary key (user_id, order_id)
);

alter table public.notification_reads enable row level security;

drop policy if exists "Users can view their notification reads"
  on public.notification_reads;
create policy "Users can view their notification reads"
on public.notification_reads
for select to authenticated
using (auth.uid() = user_id);

drop policy if exists "Users can save their notification reads"
  on public.notification_reads;
create policy "Users can save their notification reads"
on public.notification_reads
for insert to authenticated
with check (auth.uid() = user_id);

drop policy if exists "Users can update their notification reads"
  on public.notification_reads;
create policy "Users can update their notification reads"
on public.notification_reads
for update to authenticated
using (auth.uid() = user_id)
with check (auth.uid() = user_id);