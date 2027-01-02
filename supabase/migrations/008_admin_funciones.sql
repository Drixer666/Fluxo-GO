-- 008_admin_funciones.sql — Panel de administrador (instrucciones §8).
-- Todas las funciones son SECURITY DEFINER y verifican es_admin().
-- La app las llama por RPC con la sesión del dueño del software.

-- 8.1 Listar todas las licencias (ordenadas por vencimiento).
create or replace function public.admin_listar_licencias()
returns setof public.licencias
language sql stable security definer set search_path = public as $$
  select * from public.licencias where public.es_admin() order by pagado_hasta;
$$;

-- 8.2 Crear licencia para un usuario ya registrado (por correo).
create or replace function public.admin_crear_licencia(
  p_email text,
  p_negocio text,
  p_plan text,
  p_meses int default 1
)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_user uuid;
  v_id uuid;
begin
  if not public.es_admin() then
    raise exception 'no autorizado';
  end if;
  if p_plan not in ('basico','pro','negocio') then
    raise exception 'plan inválido: %', p_plan;
  end if;
  select id into v_user from auth.users where lower(email) = lower(p_email);
  if v_user is null then
    raise exception 'usuario no registrado';
  end if;
  if exists (select 1 from public.licencias where user_id = v_user) then
    raise exception 'el usuario ya tiene licencia';
  end if;
  insert into public.licencias (user_id, negocio, plan, pagado_hasta)
  values (
    v_user,
    p_negocio,
    p_plan,
    (current_date + make_interval(months => greatest(p_meses, 1)))::date
  )
  returning id into v_id;
  return v_id;
end;
$$;

-- 8.3 Renovar N meses (extiende desde el mayor entre hoy y el vencimiento).
create or replace function public.admin_renovar(
  p_licencia uuid,
  p_meses int default 1,
  p_monto numeric default null,
  p_metodo text default null
)
returns date
language plpgsql security definer set search_path = public as $$
declare
  v_fecha date;
begin
  if not public.es_admin() then
    raise exception 'no autorizado';
  end if;
  update public.licencias
     set pagado_hasta = (greatest(pagado_hasta, current_date)
                         + make_interval(months => greatest(p_meses, 1)))::date,
         actualizado_en = now()
   where id = p_licencia
  returning pagado_hasta into v_fecha;

  if v_fecha is null then
    raise exception 'licencia no encontrada';
  end if;

  insert into public.pagos_licencia
    (licencia_id, monto, metodo, meses, registrado_por)
  values
    (p_licencia, p_monto, p_metodo, greatest(p_meses, 1), auth.uid());

  return v_fecha;
end;
$$;

-- 8.4 Suspender (vence ayer dentro del periodo de gracia ya agotado).
create or replace function public.admin_suspender(p_licencia uuid)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.es_admin() then
    raise exception 'no autorizado';
  end if;
  update public.licencias
     set pagado_hasta = current_date - dias_gracia - 1,
         actualizado_en = now()
   where id = p_licencia;
end;
$$;

-- 8.5 Cambiar plan y límite de dispositivos.
create or replace function public.admin_cambiar_plan(
  p_licencia uuid,
  p_plan text,
  p_max_dispositivos int
)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.es_admin() then
    raise exception 'no autorizado';
  end if;
  if p_plan not in ('basico','pro','negocio') then
    raise exception 'plan inválido: %', p_plan;
  end if;
  update public.licencias
     set plan = p_plan,
         max_dispositivos = greatest(p_max_dispositivos, 1),
         actualizado_en = now()
   where id = p_licencia;
end;
$$;

-- 8.6 Resumen para el encabezado del panel.
create or replace function public.admin_resumen()
returns table (
  activos bigint,
  en_gracia bigint,
  vencidos bigint,
  ingresos_mes numeric
)
language sql stable security definer set search_path = public as $$
  select
    count(*) filter (where l.pagado_hasta >= current_date),
    count(*) filter (
      where l.pagado_hasta < current_date
        and l.pagado_hasta + l.dias_gracia >= current_date
    ),
    count(*) filter (
      where l.pagado_hasta + l.dias_gracia < current_date
    ),
    coalesce((
      select sum(p.monto)
      from public.pagos_licencia p
      where date_trunc('month', p.creado_en) = date_trunc('month', now())
    ), 0)
  from public.licencias l
  where public.es_admin();
$$;

-- Permisos: solo usuarios autenticados; la función misma exige admin.
revoke execute on function
  public.admin_listar_licencias(),
  public.admin_crear_licencia(text, text, text, int),
  public.admin_renovar(uuid, int, numeric, text),
  public.admin_suspender(uuid),
  public.admin_cambiar_plan(uuid, text, int),
  public.admin_resumen()
from anon, public;

grant execute on function
  public.admin_listar_licencias(),
  public.admin_crear_licencia(text, text, text, int),
  public.admin_renovar(uuid, int, numeric, text),
  public.admin_suspender(uuid),
  public.admin_cambiar_plan(uuid, text, int),
  public.admin_resumen()
to authenticated;
