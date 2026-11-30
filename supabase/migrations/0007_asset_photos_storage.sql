-- ============================================================================
-- PSG-CMMS — Nameplate / equipment photo storage
-- Run this once in the Supabase SQL Editor, after 0001-0006.
--
-- Photos uploaded from the browser ("Edit Asset" / asset detail) need to
-- live somewhere everyone can reach, not on whoever's PC happened to pick
-- the file — this creates a public Supabase Storage bucket for them, so
-- the URL stored in assets.photo_urls works for any user on any machine
-- once the app is deployed, not just locally.
-- ============================================================================

insert into storage.buckets (id, name, public)
values ('asset-photos', 'asset-photos', true)
on conflict (id) do nothing;

-- Anyone (even unauthenticated, since the bucket is public) can view/download
-- a photo by URL — this just lets PostgREST/storage list/read the object.
create policy "asset_photos_public_read" on storage.objects
  for select using (bucket_id = 'asset-photos');

-- Only managers and above can upload, replace, or delete nameplate photos.
create policy "asset_photos_insert_managers" on storage.objects
  for insert with check (bucket_id = 'asset-photos' and public.is_manager_or_above());

create policy "asset_photos_update_managers" on storage.objects
  for update using (bucket_id = 'asset-photos' and public.is_manager_or_above());

create policy "asset_photos_delete_managers" on storage.objects
  for delete using (bucket_id = 'asset-photos' and public.is_manager_or_above());
