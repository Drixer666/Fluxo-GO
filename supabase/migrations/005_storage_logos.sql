-- Fase 6.2 — Logo del negocio en Supabase Storage.
--
-- Bucket PRIVADO `logos` (public = false) con políticas por `auth.uid()`:
-- cada dueño sube/baja SOLO bajo su carpeta `{uid}/`. Convención de ruta
-- que usa la app (supabase_flutter): `{auth.uid()}/logo{ext}` —
-- `storage.foldername(name))[1]` valida esa carpeta.
--
-- Tamaño máximo 2 MB y solo imágenes (png/jpeg/webp): el formulario del
-- negocio copia imágenes elegidas con file_picker.
--
-- Idempotente: `on conflict do nothing` en el bucket y `drop policy if
-- exists` antes de cada política (se puede re-aplicar sin daño).

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'logos',
  'logos',
  false,
  2097152,
  array['image/png', 'image/jpeg', 'image/webp']
)
on conflict (id) do nothing;

-- Lectura: solo el dueño de la carpeta.
drop policy if exists "logos_select_own" on storage.objects;
create policy "logos_select_own" on storage.objects
  for select to authenticated
  using (
    bucket_id = 'logos'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- Subida (upsert de la app): solo su carpeta.
drop policy if exists "logos_insert_own" on storage.objects;
create policy "logos_insert_own" on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'logos'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- Reemplazo (upsert): solo su carpeta.
drop policy if exists "logos_update_own" on storage.objects;
create policy "logos_update_own" on storage.objects
  for update to authenticated
  using (
    bucket_id = 'logos'
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'logos'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- Borrado: solo su carpeta.
drop policy if exists "logos_delete_own" on storage.objects;
create policy "logos_delete_own" on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'logos'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
