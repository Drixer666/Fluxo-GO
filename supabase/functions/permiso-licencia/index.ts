// supabase/functions/permiso-licencia/index.ts
//
// Permiso de licencia FIRMADO (doc §2): emite un token EdDSA (Ed25519)
// para trabajar sin internet con licencia vigente. La clave privada vive
// SOLO aquí, como secreto de Supabase (LICENCIA_PRIVATE_KEY); la pública
// va en la app (Fase 3, lib/licencia/) como constante.
//
// Flujo:
// 1. Verifica el JWT del usuario (Authorization header) con auth.getUser.
// 2. Lee la licencia del dueño del negocio con el cliente de servicio
//    (service_role: solo existe en esta función, como secreto).
// 3. Registra el device_id en `dispositivos` y respeta max_dispositivos.
// 4. Firma un token con LICENCIA_PRIVATE_KEY (PKCS8 PEM):
//    sub=user_id, plan, max_dispositivos, device_id,
//    iat=ahora (hora del servidor),
//    exp=min(ahora+7d, fin del día de pagado_hasta+dias_gracia en Lima).
//
// Despliegue (CLI instalado vía proot-distro en el equipo del agente):
//   supabase login                      (lo hace el dueño — ver informe)
//   supabase secrets set LICENCIA_PRIVATE_KEY="$(cat licencia_ed25519.pem)" \
//     --project-ref jcrqzrlfgwgjbmecpmci
//   supabase functions deploy permiso-licencia --project-ref jcrqzrlfgwgjbmecpmci
//
// La app lo invoca con functions.invoke('permiso-licencia',
// body: { device_id }) y guarda el token en flutter_secure_storage.

import { createClient } from 'npm:@supabase/supabase-js@2';

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });

function base64url(bytes: Uint8Array): string {
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin)
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/, '');
}

function pemToDer(pem: string): Uint8Array {
  const b64 = pem
    .split('\n')
    .filter((l) => !l.startsWith('-----'))
    .join('')
    .replace(/\s+/g, '');
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response(null, {
      headers: {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Headers':
          'authorization, x-client-info, apikey, content-type',
      },
    });
  }
  if (req.method !== 'POST') return json({ error: 'method not allowed' }, 405);

  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL');
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY');
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
    const privatePem = Deno.env.get('LICENCIA_PRIVATE_KEY');
    if (!supabaseUrl || !anonKey || !serviceKey || !privatePem) {
      return json({ error: 'faltan secretos de la función' }, 500);
    }

    // 1) Identidad verificada (JWT del usuario).
    const authHeader = req.headers.get('Authorization') ?? '';
    if (!authHeader.startsWith('Bearer ')) {
      return json({ error: 'faltan credenciales' }, 401);
    }
    const jwt = authHeader.slice('Bearer '.length).trim();
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: userData, error: userErr } = await userClient.auth.getUser(
      jwt,
    );
    if (userErr || !userData.user) {
      return json({ error: 'sesión inválida' }, 401);
    }
    const userId = userData.user.id;

    // 2) device_id del body (estable por dispositivo, lo genera la app).
    const body = (await req.json().catch(() => ({}))) as {
      device_id?: unknown;
    };
    const deviceId = String(body.device_id ?? '').trim();
    if (deviceId.length === 0 || deviceId.length > 120) {
      return json({ error: 'device_id inválido' }, 400);
    }

    // 3) Licencia del negocio (service role: la RLS no estorba).
    const admin = createClient(supabaseUrl, serviceKey);
    const { data: lic, error: licErr } = await admin
      .from('licencias')
      .select('plan, pagado_hasta, dias_gracia, max_dispositivos')
      .eq('user_id', userId)
      .maybeSingle();
    if (licErr) return json({ error: 'no se pudo leer la licencia' }, 500);
    if (!lic) return json({ error: 'sin licencia' }, 403);

    // 4) Registro de dispositivos + límite del plan.
    const { data: dispositivos, error: dispErr } = await admin
      .from('dispositivos')
      .select('device_id')
      .eq('user_id', userId);
    if (dispErr) {
      return json({ error: 'no se pudieron leer los dispositivos' }, 500);
    }
    const conocidos = new Set(
      (dispositivos ?? []).map((d) => d.device_id as string),
    );
    const esNuevo = !conocidos.has(deviceId);
    const maxDispositivos = Number(lic.max_dispositivos ?? 1);
    if (esNuevo && conocidos.size >= maxDispositivos) {
      return json({ error: 'límite de dispositivos alcanzado' }, 403);
    }
    await admin.from('dispositivos').upsert(
      {
        user_id: userId,
        device_id: deviceId,
        ultimo_visto: new Date().toISOString(),
      },
      { onConflict: 'user_id,device_id' },
    );

    // 5) Vigencia: menor entre ahora+7d y el fin del día
    //    (hora de Lima, UTC-5) de pagado_hasta + dias_gracia.
    const now = new Date();
    const partes = String(lic.pagado_hasta).split('-').map(Number);
    const finGracia = new Date(
      Date.UTC(partes[0], partes[1] - 1, partes[2] + Number(lic.dias_gracia ?? 0)),
    );
    finGracia.setUTCHours(23, 59, 59, 999);
    finGracia.setUTCHours(finGracia.getUTCHours() + 5); // Lima → UTC
    const exp7 = new Date(now.getTime() + 7 * 24 * 60 * 60 * 1000);
    const exp = finGracia < exp7 ? finGracia : exp7;

    // 6) JWT EdDSA firmado (WebCrypto de Deno, sin dependencias externas).
    const header = { alg: 'EdDSA', typ: 'JWT' };
    const payload = {
      sub: userId,
      plan: lic.plan,
      max_dispositivos: maxDispositivos,
      device_id: deviceId,
      iat: Math.floor(now.getTime() / 1000),
      exp: Math.floor(exp.getTime() / 1000),
    };
    const encoder = new TextEncoder();
    const signingInput =
      `${base64url(encoder.encode(JSON.stringify(header)))}.` +
      `${base64url(encoder.encode(JSON.stringify(payload)))}`;
    const key = await crypto.subtle.importKey(
      'pkcs8',
      pemToDer(privatePem),
      { name: 'Ed25519' },
      false,
      ['sign'],
    );
    const firma = await crypto.subtle.sign(
      'Ed25519',
      key,
      encoder.encode(signingInput),
    );
    const token = `${signingInput}.${base64url(new Uint8Array(firma))}`;

    return json({
      token,
      plan: payload.plan,
      max_dispositivos: payload.max_dispositivos,
      exp: payload.exp,
      hora_servidor: now.toISOString(),
    });
  } catch (e) {
    return json({ error: 'error interno', detalle: String(e) }, 500);
  }
});
