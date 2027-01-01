-- 007_prueba_gratis.sql — Prueba gratuita única de 3 días (Fase 3).
--
-- El dueño pidió: al iniciar sesión por primera vez, cada negocio recibe
-- UNA prueba de 3 días con acceso completo (equivalente a plan Pro,
-- porque las políticas RLS de escritura exigen plan in ('pro','negocio')
-- vía plan_permite('nube')). Al vencer (dias_gracia = 0) la app queda en
-- modo solo lectura: SELECT sigue permitido y las escrituras a la nube
-- las rechaza RLS. El dueño/agente puede extender o cambiar el plan
-- desde Supabase (tabla public.licencias).
--
-- Idempotente: or replace + on conflict do nothing.

-- 1) Estado de licencia ampliado para la app (incluye negocio, teléfono
--    y el indicador de prueba). La hora del servidor viaja en cada fila:
--    la vigencia se decide con reloj de servidor, nunca solo el del celular.
create or replace function public.estado_licencia_app()
returns table (
  plan text,
  pagado_hasta date,
  dias_gracia integer,
  max_dispositivos integer,
  activa boolean,
  hora_servidor timestamptz,
  negocio text,
  telefono text,
  prueba boolean
)
language sql
stable
security definer
set search_path = public
as $$
  select
    l.plan,
    l.pagado_hasta,
    l.dias_gracia,
    l.max_dispositivos,
    (l.pagado_hasta + l.dias_gracia >= current_date),
    now(),
    l.negocio,
    l.telefono_contacto,
    (coalesce(l.notas, '') = 'prueba_gratis_3d')
  from public.licencias l
  where l.user_id = public.dueno_del_negocio();
$$;

-- 2) Alta automática de la prueba gratuita (una sola vez por usuario).
--    La llama la app justo después de verificar el OTP, con el nombre del
--    negocio capturado en el onboarding. SECURITY DEFINER para poder
--    insertar aunque el cliente no tenga política de INSERT en licencias.
create or replace function public.registrar_prueba_gratis(
  p_negocio text default 'Mi negocio',
  p_telefono text default null
)
returns table (
  plan text,
  pagado_hasta date,
  dias_gracia integer,
  max_dispositivos integer,
  activa boolean,
  hora_servidor timestamptz,
  negocio text,
  telefono text,
  prueba boolean
)
language plpgsql
security definer
set search_path = public
as $$
declare
  uid uuid := auth.uid();
  nombre text := nullif(btrim(coalesce(p_negocio, '')), '');
  tel text := nullif(btrim(coalesce(p_telefono, '')), '');
begin
  if uid is null then
    raise exception 'No autenticado' using errcode = '28000';
  end if;

  -- Prueba ÚNICA: si ya existe licencia (prueba previa o plan pagado),
  -- el on conflict no inserta nada y se devuelve el estado existente.
  insert into public.licencias (
    user_id, negocio, telefono_contacto, plan,
    max_dispositivos, pagado_hasta, dias_gracia, notas
  ) values (
    uid,
    coalesce(nombre, 'Mi negocio'),
    tel,
    'pro',                 -- acceso completo real durante la prueba
    3,
    current_date + 3,      -- 3 días naturales de prueba
    0,                     -- sin gracia: al vencer, solo lectura
    'prueba_gratis_3d'
  )
  on conflict (user_id) do nothing;

  return query
    select * from public.estado_licencia_app();
end;
$$;

-- 3) Permisos de ejecución (solo usuarios autenticados).
revoke execute on function public.estado_licencia_app() from anon, public;
revoke execute on function public.registrar_prueba_gratis(text, text) from anon, public;
grant execute on function public.estado_licencia_app() to authenticated;
grant execute on function public.registrar_prueba_gratis(text, text) to authenticated;
