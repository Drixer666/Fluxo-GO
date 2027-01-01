-- ============================================================================
-- Fluxo GO — Fase 3: decimales, unidad de medida, favoritos, carritos
-- Migración: 003_fase3_decimales_carritos.sql
--
-- Acompaña al esquema Drift v5 (app_database.dart):
-- * stock/cantidades pasan a numeric(14,4) PRESERVANDO los valores
--   enteros existentes (cast explícito, sin truncar).
-- * productos.unidad_medida (+ backfill desde unidad) y permite_decimales.
-- * productos.es_favorito y categorias.orden (chips del POS).
-- * Nueva tabla carritos_pausados (PK uuid generada en la app).
-- ============================================================================

-- Stock decimal en productos
alter table public.productos
  alter column stock_actual type numeric(14,4) using stock_actual::numeric,
  alter column stock_minimo type numeric(14,4) using stock_minimo::numeric;

-- Unidad de medida + decimales + favorito
alter table public.productos
  add column if not exists unidad_medida text not null default 'und',
  add column if not exists permite_decimales boolean not null default false,
  add column if not exists es_favorito boolean not null default false;
update public.productos
  set unidad_medida = unidad
  where unidad is not null and unidad <> '';

-- Cantidades decimales en ítems y movimientos
alter table public.items_venta
  alter column cantidad type numeric(14,4) using cantidad::numeric;

alter table public.movimientos_stock
  alter column cantidad type numeric(14,4) using cantidad::numeric,
  alter column stock_anterior type numeric(14,4) using stock_anterior::numeric,
  alter column stock_nuevo type numeric(14,4) using stock_nuevo::numeric;

-- Orden de categorías (chips del POS)
alter table public.categorias
  add column if not exists orden integer not null default 0;

-- Carritos pausados (sincronizable; id uuid lo genera el cliente)
create table if not exists public.carritos_pausados (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  etiqueta text,
  fecha timestamptz,
  items_json text not null default '[]',
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_carritos_user_updated
  on public.carritos_pausados (user_id, updated_at);
drop trigger if exists trg_carritos_set_updated_at on public.carritos_pausados;
create trigger trg_carritos_set_updated_at
  before update on public.carritos_pausados
  for each row execute function public.set_updated_at();

alter table public.carritos_pausados enable row level security;
drop policy if exists carritos_pausados_dueno on public.carritos_pausados;
create policy carritos_pausados_dueno on public.carritos_pausados
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);
