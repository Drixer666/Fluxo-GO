-- ============================================================================
-- Fluxo GO — Fase 2: medios de pago configurables + egresos de caja
-- Migración: 002_metodos_pago_y_gastos.sql
--
-- Acompaña al esquema Drift v4 (app_database.dart):
-- * Nueva tabla metodos_pago (configurable por el dueño, sincronizable).
-- * pagos_venta.metodo_pago_id → metodos_pago(id) (nullable: pagos
--   históricos y métodos POS especiales 'fiado'/'mixto' sin fila).
-- * Nueva tabla gastos_caja (egresos del turno).
-- Convenciones sync: id uuid, user_id -> auth.users, updated_at +
-- trigger set_updated_at, deleted_at, índice (user_id, updated_at), RLS.
-- ============================================================================

create table if not exists public.metodos_pago (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  codigo text not null,
  nombre text not null,
  grupo text not null default 'otro', -- efectivo|digital|tarjeta|transferencia|otro
  requiere_referencia boolean not null default false,
  afecta_caja_fisica boolean not null default true,
  activo boolean not null default true,
  orden integer not null default 0,
  es_predeterminado boolean not null default false,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (user_id, codigo)
);
create index if not exists idx_metodos_pago_user_updated
  on public.metodos_pago (user_id, updated_at);
drop trigger if exists trg_metodos_pago_set_updated_at on public.metodos_pago;
create trigger trg_metodos_pago_set_updated_at
  before update on public.metodos_pago
  for each row execute function public.set_updated_at();

alter table public.pagos_venta
  add column if not exists metodo_pago_id uuid references public.metodos_pago(id);

create table if not exists public.gastos_caja (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  turno_caja_id uuid not null references public.cajas(id),
  monto double precision not null default 0,
  concepto text not null,
  categoria text not null default 'otro', -- proveedor|pasaje|servicio|retiro_dueno|otro
  metodo_pago_id uuid references public.metodos_pago(id),
  fecha timestamptz,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_gastos_caja_user_updated
  on public.gastos_caja (user_id, updated_at);
drop trigger if exists trg_gastos_caja_set_updated_at on public.gastos_caja;
create trigger trg_gastos_caja_set_updated_at
  before update on public.gastos_caja
  for each row execute function public.set_updated_at();

-- RLS: ambas mutables (FOR ALL por dueño)
alter table public.metodos_pago enable row level security;
drop policy if exists metodos_pago_dueno on public.metodos_pago;
create policy metodos_pago_dueno on public.metodos_pago
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

alter table public.gastos_caja enable row level security;
drop policy if exists gastos_caja_dueno on public.gastos_caja;
create policy gastos_caja_dueno on public.gastos_caja
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);
