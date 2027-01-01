-- 006_licencias.sql — Fase 2 del doc "licencias, antifraude, voz y panel".
--
-- Sistema de licencias mensuales por negocio (Sección 1 del doc), ADAPTADO
-- a la realidad del proyecto:
-- * `dueno_del_negocio()` = Caso A: `auth.uid()` (los cajeros son usuarios
--   locales con PIN, sin cuenta Supabase — confirmado por el dueño).
-- * Políticas restrictivas sobre las 15 tablas sincronizables REALES del
--   proyecto (nombres existentes, p. ej. `cortes_caja` en plural).
-- * SELECT NUNCA se bloquea: el cliente puede ver/exportar sus datos
--   aunque no haya pagado (doc §1.9).
-- * Idempotente: `if not exists` / `or replace` / `drop policy if exists`.

-- 1.7 Dueño del negocio: SE CREA PRIMERO (las demás funciones lo usan).
create or replace function public.dueno_del_negocio()
returns uuid language sql stable as $$ select auth.uid(); $$;

-- 1.1 Administradores del software (solo el dueño de Fluxo GO).
create table if not exists public.admins (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.admins enable row level security;
-- Sin políticas: nadie la lee desde la app directamente (solo via es_admin()).

create or replace function public.es_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from admins where user_id = auth.uid());
$$;

-- 1.2 Licencias: una por negocio (cuenta dueña del negocio).
create table if not exists public.licencias (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique references auth.users(id) on delete cascade,
  negocio text not null,
  telefono_contacto text,
  plan text not null default 'basico' check (plan in ('basico','pro','negocio')),
  max_dispositivos int not null default 1,
  pagado_hasta date not null,
  dias_gracia int not null default 5,
  notas text,
  creado_en timestamptz not null default now(),
  actualizado_en timestamptz not null default now()
);
alter table public.licencias enable row level security;

create policy "ver mi licencia" on public.licencias
  for select to authenticated using (auth.uid() = user_id);
-- SIN políticas de insert/update/delete para clientes: solo las funciones
-- admin_* (security definer) y el service role de las Edge Functions.

-- 1.3 Historial de pagos de licencia (auditoría).
create table if not exists public.pagos_licencia (
  id uuid primary key default gen_random_uuid(),
  licencia_id uuid not null references public.licencias(id) on delete cascade,
  monto numeric(10,2),
  metodo text,            -- 'yape','plin','transferencia','efectivo'
  meses int not null default 1,
  registrado_por uuid references auth.users(id),
  creado_en timestamptz not null default now()
);
alter table public.pagos_licencia enable row level security;
-- Sin políticas para clientes (auditoría; lectura vía admin_listar_*).

-- 1.5 (recomendación del doc §2) Registro de dispositivos del negocio:
-- lo gestiona la Edge Function permiso-licencia con service role para
-- respetar max_dispositivos.
create table if not exists public.dispositivos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  device_id text not null,
  primero_visto timestamptz not null default now(),
  ultimo_visto timestamptz not null default now(),
  unique (user_id, device_id)
);
alter table public.dispositivos enable row level security;

-- 1.4 ¿Licencia activa?
create or replace function public.licencia_activa()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from licencias
    where user_id = public.dueno_del_negocio()
      and pagado_hasta + dias_gracia >= current_date
  );
$$;

-- 1.5 Estado completo para la app (incluye HORA DEL SERVIDOR: la vigencia
-- se decide con hora de servidor, nunca solo la del celular).
create or replace function public.estado_licencia()
returns table (plan text, pagado_hasta date, dias_gracia int, max_dispositivos int,
               activa boolean, hora_servidor timestamptz)
language sql stable security definer set search_path = public as $$
  select l.plan, l.pagado_hasta, l.dias_gracia, l.max_dispositivos,
         l.pagado_hasta + l.dias_gracia >= current_date, now()
  from licencias l where l.user_id = public.dueno_del_negocio();
$$;

-- 1.6 ¿El plan incluye una función?
create or replace function public.plan_permite(p_funcion text)
returns boolean language sql stable security definer set search_path = public as $$
  select public.licencia_activa() and exists (
    select 1 from licencias l
    where l.user_id = public.dueno_del_negocio()
      and case p_funcion
            when 'pos' then true
            when 'nube' then l.plan in ('pro','negocio')
            when 'antifraude' then l.plan in ('pro','negocio')
            when 'ia' then l.plan in ('pro','negocio')
            when 'multilocal' then l.plan = 'negocio'
            else false end
  );
$$;

-- 1.8 Permisos de ejecución.
revoke execute on function public.licencia_activa(), public.estado_licencia(),
  public.plan_permite(text), public.es_admin() from anon, public;
grant execute on function public.licencia_activa(), public.estado_licencia(),
  public.plan_permite(text), public.es_admin() to authenticated;

-- 1.9 Bloquear la NUBE (escritura) si no hay licencia vigente: políticas
-- RESTRICTIVAS sobre las 15 tablas sincronizables reales. Las políticas
-- permisivas existentes (auth.uid() = user_id) siguen vigentes: para
-- escribir deben pasar AMBAS. SELECT nunca se bloquea.
do $$
declare t text;
BEGIN
  foreach t in array array[
    'cajas','carritos_pausados','categorias','clientes','configuracion',
    'cortes_caja','fiados_creditos','gastos_caja','items_venta','metodos_pago',
    'movimientos_stock','pagos_venta','productos','proveedores','ventas'
  ] loop
    execute format('drop policy if exists "licencia insert" on public.%I', t);
    execute format(
      'create policy "licencia insert" on public.%I '
      'as restrictive for insert to authenticated '
      'with check (public.plan_permite(''nube''))', t);
    execute format('drop policy if exists "licencia update" on public.%I', t);
    execute format(
      'create policy "licencia update" on public.%I '
      'as restrictive for update to authenticated '
      'using (public.plan_permite(''nube'')) '
      'with check (public.plan_permite(''nube''))', t);
    execute format('drop policy if exists "licencia delete" on public.%I', t);
    execute format(
      'create policy "licencia delete" on public.%I '
      'as restrictive for delete to authenticated '
      'using (public.plan_permite(''nube''))', t);
  end loop;
end $$;

-- Admin inicial (dueño del software): auth.users estaba VACÍO al aplicar
-- esta migración (el login OTP del dueño aún no se ha completado). Al
-- hacer su primer login, ejecutar una sola vez desde el SQL Editor:
--
--   insert into public.admins (user_id)
--   select id from auth.users where email = 'CORREO_DEL_DUEÑO';
--
-- (La Fase 4 añadirá el panel admin que gestiona licencias sin SQL.)
