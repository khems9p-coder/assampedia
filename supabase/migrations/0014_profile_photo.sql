-- Profile photos: each student can upload one picture of themselves.
-- Run this once in Supabase (SQL Editor > New query > paste > Run). Safe to run again.

alter table public.profiles add column if not exists avatar_url text
  check (avatar_url is null or char_length(avatar_url) <= 500);

-- Public 'avatars' bucket: photos are small (max 2 MB) and only JPEG, PNG or WebP.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('avatars', 'avatars', true, 2097152, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

-- A student may only add, replace or delete files in their own folder: avatars/<their user id>/...
drop policy if exists "students upload own photo" on storage.objects;
create policy "students upload own photo" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "students replace own photo" on storage.objects;
create policy "students replace own photo" on storage.objects
  for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

drop policy if exists "students delete own photo" on storage.objects;
create policy "students delete own photo" on storage.objects
  for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- Upsert (replacing the photo) needs to read the old file first.
drop policy if exists "students read own photo" on storage.objects;
create policy "students read own photo" on storage.objects
  for select to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);
