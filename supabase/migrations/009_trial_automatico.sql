-- 009_trial_automatico.sql
-- Regla del dueño (2027-01-02): TODA cuenta recién creada queda con el plan
-- Pro de prueba por 3 días, SIN renovación automática. Al recibir un pago,
-- el dueño decide manualmente (panel admin: admin_renovar /
-- admin_cambiar_plan) a quién extenderle el tiempo o subirle el plan.
--
-- La licencia nace en el momento exacto del INSERT en auth.users, por lo que
-- no depende de que la app abra sesión ni llame al RPC. SECURITY DEFINER
-- (lo ejecuta Postgres) omite RLS al insertar en public.licencias.

create or replace function public.crear_licencia_trial_nuevo_usuario()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_negocio text;
  v_telefono text;
begin
  v_negocio := nullif(new.raw_user_meta_data ->> 'negocio', '');
  if v_negocio is null then
    v_negocio := nullif(new.raw_user_meta_data ->> 'nombre_negocio', '');
  end if;
  if v_negocio is null then
    v_negocio := split_part(coalesce(new.email, 'usuario'), '@', 1);
  end if;
  v_telefono := nullif(new.raw_user_meta_data ->> 'telefono', '');

  insert into public.licencias (
    user_id,
    negocio,
    telefono_contacto,
    plan,
    max_dispositivos,
    pagado_hasta,
    dias_gracia,
    notas
  ) values (
    new.id,
    v_negocio,
    v_telefono,
    'pro',                 -- prueba completa (todas las funciones) por 3 días
    3,                     -- tope de dispositivos del trial Pro
    (current_date + interval '3 days')::date,
    0,                     -- sin días de gracia en el trial
    'Trial automatico 3 dias (sin renovacion)'
  )
  on conflict (user_id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created_licencia on auth.users;

create trigger on_auth_user_created_licencia
  after insert on auth.users
  for each row
  execute function public.crear_licencia_trial_nuevo_usuario();

-- Nota: no existe ningún job pg_cron ni proceso que extienda pagado_hasta;
-- la única forma de ampliar una licencia es una acción manual del admin
-- (admin_renovar / admin_cambiar_plan / SQL del dueño).
