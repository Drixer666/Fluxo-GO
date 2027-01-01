-- ============================================================================
-- Fluxo GO — Fase 4: costo histórico, proveedores y vencimientos
-- Migración: 004_fase4_costos_proveedores.sql
-- Acompaña al esquema Drift v6 (app_database.dart).
-- ============================================================================

-- Proveedores (antes de referenciarlos desde productos)
create table if not exists public.proveedores (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  nombre text not null,
  telefono text,
  nota text,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_proveedores_user_updated
  on public.proveedores (user_id, updated_at);
drop trigger if exists trg_proveedores_set_updated_at on public.proveedores;
create trigger trg_proveedores_set_updated_at
  before update on public.proveedores
  for each row execute function public.set_updated_at();

alter table public.proveedores enable row level security;
drop policy if exists proveedores_dueno on public.proveedores;
create policy proveedores_dueno on public.proveedores
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Costo histórico capturado al vender (ítems viejos: costo actual del
-- producto como valor seguro; 0 si el producto ya no existe)
alter table public.items_venta
  add column if not exists costo_unitario double precision not null default 0;
update public.items_venta i
  set costo_unitario = coalesce(p.precio_costo, 0)
  from public.productos p
  where p.id = i.producto_id and i.costo_unitario = 0;

-- Proveedor y vencimiento por producto
alter table public.productos
  add column if not exists proveedor_id uuid references public.proveedores(id),
  add column if not exists controla_vencimiento boolean not null default false,
  add column if not exists fecha_vencimiento timestamptz;
