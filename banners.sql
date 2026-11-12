insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'promotional-banners',
  'promotional-banners',
  true,
  52428800,
  array['image/png', 'image/jpeg', 'image/webp']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

create table if not exists public.promotional_banners (
  id uuid primary key default gen_random_uuid(),
  title text not null default 'Untitled banner',
  image_path text not null unique,
  created_by uuid not null default auth.uid()
    references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

alter table public.promotional_banners
  add column if not exists title text;

update public.promotional_banners
set title = 'Untitled banner'
where title is null or btrim(title) = '';

alter table public.promotional_banners
  alter column title set default 'Untitled banner',
  alter column title set not null;

alter table public.promotional_banners enable row level security;

drop policy if exists "Anyone can view promotional banners"
  on public.promotional_banners;
create policy "Anyone can view promotional banners"
on public.promotional_banners
for select to anon, authenticated
using (true);

drop policy if exists "Authorized admin can add promotional banners"
  on public.promotional_banners;
create policy "Authorized admin can add promotional banners"
on public.promotional_banners
for insert to authenticated
with check (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
  and created_by = auth.uid()
);

drop policy if exists "Authorized admin can remove promotional banners"
  on public.promotional_banners;
create policy "Authorized admin can remove promotional banners"
on public.promotional_banners
for delete to authenticated
using (
  auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
);

grant select on public.promotional_banners to anon, authenticated;
grant insert, delete on public.promotional_banners to authenticated;

drop policy if exists "Anyone can view promotional banner files"
  on storage.objects;
create policy "Anyone can view promotional banner files"
on storage.objects
for select to public
using (bucket_id = 'promotional-banners');

drop policy if exists "Authorized admin can upload promotional banner files"
  on storage.objects;
create policy "Authorized admin can upload promotional banner files"
on storage.objects
for insert to authenticated
with check (
  bucket_id = 'promotional-banners'
  and auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
);

drop policy if exists "Authorized admin can remove promotional banner files"
  on storage.objects;
create policy "Authorized admin can remove promotional banner files"
on storage.objects
for delete to authenticated
using (
  bucket_id = 'promotional-banners'
  and auth.uid() = '53e9fce6-1927-4044-86b1-7a153bb6006c'::uuid
  and (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin'
);
