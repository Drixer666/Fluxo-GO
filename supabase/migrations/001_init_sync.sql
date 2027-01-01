-- ============================================================================
-- Fluxo GO — Esquema de sincronización offline-first (Supabase/PostgreSQL)
-- Migración: 001_init_sync.sql
--
-- Espejo en PostgreSQL de las tablas sincronizables de Drift (app_database.dart).
-- Convenciones:
--   * id uuid PK  — lo genera el cliente (uuid v4) para upserts deterministas.
--   * user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE —
--     aislamiento por dueño (RLS).
--   * updated_at timestamptz NOT NULL DEFAULT now() + trigger set_updated_at.
--   * deleted_at timestamptz NULL — borrado lógico (tombstones).
--   * Índice (user_id, updated_at) — pulls incrementales.
--   * RLS activada en TODAS las tablas.
--
-- Tablas replicadas (11): configuracion, categorias, productos, clientes,
--   cajas, ventas, items_venta, pagos_venta, fiados_creditos,
--   movimientos_stock, cortes_caja.
-- NO replicadas (decisión documentada):
--   * usuarios     — contiene pinHash (secreto local); el dueño se
--                    autentica vía email OTP de Supabase; los usuarios PIN son
--                    locales y no viajan a la nube.
--   * metodos_pago — catálogo estático idéntico en toda instalación.
--   * backups      — registros de archivos locales del dispositivo.
--
-- Inmutables (sin borrado físico): ventas, items_venta, pagos_venta,
--   movimientos_stock, fiados_creditos ("abonos"). Su política RLS cubre
--   SELECT/INSERT/UPDATE pero NO DELETE: el borrado físico es imposible a
--   nivel de BD; las eliminaciones lógicas llegan como UPDATE de deleted_at.
--   Las demás tablas son mutables (política FOR ALL).
--
-- usuario_id / anulada_por_id se conservan como integer SIN FK: referencian
--   al usuario PIN local (no replicado); son solo trazabilidad.
-- ============================================================================

-- ---------------------------------------------------------------------------
-- Función + trigger de updated_at
-- ---------------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------------
-- 1. configuracion (ajustes/negocio; PK natural user_id+clave)
-- ---------------------------------------------------------------------------
create table if not exists public.configuracion (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  clave text not null,
  valor text not null,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (user_id, clave)
);
create index if not exists idx_configuracion_user_updated
  on public.configuracion (user_id, updated_at);
drop trigger if exists trg_configuracion_set_updated_at on public.configuracion;
create trigger trg_configuracion_set_updated_at
  before update on public.configuracion
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 2. categorias (prerrequisito FK de productos)
-- ---------------------------------------------------------------------------
create table if not exists public.categorias (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  nombre text not null,
  color_hex text,
  activo boolean not null default true,
  created_at timestamptz,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_categorias_user_updated
  on public.categorias (user_id, updated_at);
drop trigger if exists trg_categorias_set_updated_at on public.categorias;
create trigger trg_categorias_set_updated_at
  before update on public.categorias
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 3. productos
-- ---------------------------------------------------------------------------
create table if not exists public.productos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  codigo_barras text not null,
  nombre text not null,
  descripcion text,
  precio_costo double precision not null default 0,
  precio_venta double precision not null default 0,
  stock_actual integer not null default 0,
  stock_minimo integer not null default 0,
  categoria_id uuid references public.categorias(id),
  unidad text not null default 'und',
  activo boolean not null default true,
  version integer not null default 1,
  created_at timestamptz,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (user_id, codigo_barras)
);
create index if not exists idx_productos_user_updated
  on public.productos (user_id, updated_at);
drop trigger if exists trg_productos_set_updated_at on public.productos;
create trigger trg_productos_set_updated_at
  before update on public.productos
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 4. clientes
-- ---------------------------------------------------------------------------
create table if not exists public.clientes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  nombre text not null,
  telefono text,
  direccion text,
  credito_disponible double precision not null default 0,
  deuda_total double precision not null default 0,
  activo boolean not null default true,
  created_at timestamptz,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_clientes_user_updated
  on public.clientes (user_id, updated_at);
drop trigger if exists trg_clientes_set_updated_at on public.clientes;
create trigger trg_clientes_set_updated_at
  before update on public.clientes
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 5. cajas (turnos de caja)
-- ---------------------------------------------------------------------------
create table if not exists public.cajas (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  nombre text not null,
  estado text not null default 'abierta',
  saldo_inicial double precision not null default 0,
  saldo_actual double precision not null default 0,
  usuario_id integer,           -- usuario PIN local (trazabilidad, sin FK)
  fecha_apertura timestamptz,
  fecha_cierre timestamptz,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_cajas_user_updated
  on public.cajas (user_id, updated_at);
drop trigger if exists trg_cajas_set_updated_at on public.cajas;
create trigger trg_cajas_set_updated_at
  before update on public.cajas
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 6. ventas  [INMUTABLE — sin DELETE]
-- ---------------------------------------------------------------------------
create table if not exists public.ventas (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  folio text not null,
  tipo text not null,                      -- venta | fiado
  cliente_id uuid references public.clientes(id),
  caja_id uuid not null references public.cajas(id),
  usuario_id integer,                      -- usuario PIN local (trazabilidad)
  subtotal double precision not null default 0,
  descuento double precision not null default 0,
  impuesto double precision not null default 0,
  total double precision not null default 0,
  metodo_pago text not null,
  monto_pagado double precision not null default 0,
  saldo_pendiente double precision not null default 0,
  vuelto double precision not null default 0,
  estado text not null default 'completada',
  fecha timestamptz,
  motivo_anulacion text,
  fecha_anulacion timestamptz,
  anulada_por_id integer,                  -- usuario PIN local (trazabilidad)
  updated_at timestamptz not null default now(),
  deleted_at timestamptz,
  unique (user_id, folio)
);
create index if not exists idx_ventas_user_updated
  on public.ventas (user_id, updated_at);
drop trigger if exists trg_ventas_set_updated_at on public.ventas;
create trigger trg_ventas_set_updated_at
  before update on public.ventas
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 7. items_venta  [INMUTABLE — sin DELETE]
-- ---------------------------------------------------------------------------
create table if not exists public.items_venta (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  venta_id uuid not null references public.ventas(id),
  producto_id uuid not null references public.productos(id),
  codigo_barras_snapshot text not null,
  nombre_snapshot text not null,
  precio_unitario double precision not null default 0,
  cantidad integer not null default 1,
  subtotal double precision not null default 0,
  descuento_linea double precision not null default 0,
  stock_negativo boolean not null default false,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_items_venta_user_updated
  on public.items_venta (user_id, updated_at);
drop trigger if exists trg_items_venta_set_updated_at on public.items_venta;
create trigger trg_items_venta_set_updated_at
  before update on public.items_venta
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 8. pagos_venta  [INMUTABLE — sin DELETE]
-- ---------------------------------------------------------------------------
create table if not exists public.pagos_venta (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  venta_id uuid not null references public.ventas(id),
  metodo_codigo text not null,
  monto double precision not null default 0,
  monto_recibido double precision not null default 0,
  vuelto double precision not null default 0,
  referencia text,
  comprobante_ruta text,
  estado_verificacion text not null default 'pendiente',
  fecha timestamptz,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_pagos_venta_user_updated
  on public.pagos_venta (user_id, updated_at);
drop trigger if exists trg_pagos_venta_set_updated_at on public.pagos_venta;
create trigger trg_pagos_venta_set_updated_at
  before update on public.pagos_venta
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 9. fiados_creditos (abonos/fiados)  [INMUTABLE — sin DELETE]
-- ---------------------------------------------------------------------------
create table if not exists public.fiados_creditos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  cliente_id uuid not null references public.clientes(id),
  venta_id uuid references public.ventas(id),
  monto double precision not null default 0,
  monto_pagado double precision not null default 0,
  saldo double precision not null default 0,
  estado text not null default 'pendiente',
  fecha_vencimiento timestamptz,
  notas text,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_fiados_user_updated
  on public.fiados_creditos (user_id, updated_at);
drop trigger if exists trg_fiados_set_updated_at on public.fiados_creditos;
create trigger trg_fiados_set_updated_at
  before update on public.fiados_creditos
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 10. movimientos_stock  [INMUTABLE — sin DELETE]
-- ---------------------------------------------------------------------------
create table if not exists public.movimientos_stock (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  producto_id uuid not null references public.productos(id),
  tipo text not null,                      -- entrada|salida|ajuste|venta|devolucion
  cantidad integer not null,
  stock_anterior integer not null,
  stock_nuevo integer not null,
  motivo text not null,
  referencia_id integer,
  usuario_id integer,                      -- usuario PIN local (trazabilidad)
  fecha timestamptz,
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_movimientos_user_updated
  on public.movimientos_stock (user_id, updated_at);
drop trigger if exists trg_movimientos_set_updated_at on public.movimientos_stock;
create trigger trg_movimientos_set_updated_at
  before update on public.movimientos_stock
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- 11. cortes_caja
-- ---------------------------------------------------------------------------
create table if not exists public.cortes_caja (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  caja_id uuid not null references public.cajas(id),
  fecha timestamptz,
  total_efectivo double precision not null default 0,
  total_yape double precision not null default 0,
  total_plin double precision not null default 0,
  total_tarjeta double precision not null default 0,
  total_transferencia double precision not null default 0,
  total_fiado double precision not null default 0,
  total_mixto double precision not null default 0,
  saldo_esperado double precision not null default 0,
  saldo_real double precision not null default 0,
  diferencia double precision not null default 0,
  estado text not null default 'pendiente',
  usuario_id integer,                      -- usuario PIN local (trazabilidad)
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);
create index if not exists idx_cortes_user_updated
  on public.cortes_caja (user_id, updated_at);
drop trigger if exists trg_cortes_set_updated_at on public.cortes_caja;
create trigger trg_cortes_set_updated_at
  before update on public.cortes_caja
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- RLS: activar en todas + políticas
-- Mutables: FOR ALL (auth.uid() = user_id en using y with check).
-- Inmutables (ventas, items_venta, pagos_venta, movimientos_stock,
-- fiados_creditos): SELECT + INSERT + UPDATE separados; SIN política de
-- DELETE → el borrado físico es imposible; lo lógico es UPDATE deleted_at.
-- ---------------------------------------------------------------------------

-- Mutables
alter table public.configuracion enable row level security;
drop policy if exists configuracion_dueno on public.configuracion;
create policy configuracion_dueno on public.configuracion
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

alter table public.categorias enable row level security;
drop policy if exists categorias_dueno on public.categorias;
create policy categorias_dueno on public.categorias
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

alter table public.productos enable row level security;
drop policy if exists productos_dueno on public.productos;
create policy productos_dueno on public.productos
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

alter table public.clientes enable row level security;
drop policy if exists clientes_dueno on public.clientes;
create policy clientes_dueno on public.clientes
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

alter table public.cajas enable row level security;
drop policy if exists cajas_dueno on public.cajas;
create policy cajas_dueno on public.cajas
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

alter table public.cortes_caja enable row level security;
drop policy if exists cortes_caja_dueno on public.cortes_caja;
create policy cortes_caja_dueno on public.cortes_caja
  for all
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- Inmutables: SELECT/INSERT/UPDATE (sin DELETE)
alter table public.ventas enable row level security;
drop policy if exists ventas_lectura on public.ventas;
create policy ventas_lectura on public.ventas
  for select using (auth.uid() = user_id);
drop policy if exists ventas_alta on public.ventas;
create policy ventas_alta on public.ventas
  for insert with check (auth.uid() = user_id);
drop policy if exists ventas_actualizacion on public.ventas;
create policy ventas_actualizacion on public.ventas
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.items_venta enable row level security;
drop policy if exists items_venta_lectura on public.items_venta;
create policy items_venta_lectura on public.items_venta
  for select using (auth.uid() = user_id);
drop policy if exists items_venta_alta on public.items_venta;
create policy items_venta_alta on public.items_venta
  for insert with check (auth.uid() = user_id);
drop policy if exists items_venta_actualizacion on public.items_venta;
create policy items_venta_actualizacion on public.items_venta
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.pagos_venta enable row level security;
drop policy if exists pagos_venta_lectura on public.pagos_venta;
create policy pagos_venta_lectura on public.pagos_venta
  for select using (auth.uid() = user_id);
drop policy if exists pagos_venta_alta on public.pagos_venta;
create policy pagos_venta_alta on public.pagos_venta
  for insert with check (auth.uid() = user_id);
drop policy if exists pagos_venta_actualizacion on public.pagos_venta;
create policy pagos_venta_actualizacion on public.pagos_venta
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.fiados_creditos enable row level security;
drop policy if exists fiados_lectura on public.fiados_creditos;
create policy fiados_lectura on public.fiados_creditos
  for select using (auth.uid() = user_id);
drop policy if exists fiados_alta on public.fiados_creditos;
create policy fiados_alta on public.fiados_creditos
  for insert with check (auth.uid() = user_id);
drop policy if exists fiados_actualizacion on public.fiados_creditos;
create policy fiados_actualizacion on public.fiados_creditos
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

alter table public.movimientos_stock enable row level security;
drop policy if exists movimientos_lectura on public.movimientos_stock;
create policy movimientos_lectura on public.movimientos_stock
  for select using (auth.uid() = user_id);
drop policy if exists movimientos_alta on public.movimientos_stock;
create policy movimientos_alta on public.movimientos_stock
  for insert with check (auth.uid() = user_id);
drop policy if exists movimientos_actualizacion on public.movimientos_stock;
create policy movimientos_actualizacion on public.movimientos_stock
  for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
