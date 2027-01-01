# Supabase — correo OTP de FluxoGO

## 1. Plantilla del código (email_otp.html)

La app entra con `signInWithOtp()` + `verifyOTP(type: OtpType.email)` y espera
un **código de 6 dígitos** en el correo. La plantilla vive en
`supabase/templates/email_otp.html` y usa la variable `{{ .Token }}`.

Para aplicarla en el proyecto (el dashboard no la toma sola desde el repo):

1. Supabase Dashboard → **Authentication → Emails**.
2. Abre la plantilla de **Magic Link** (es la que usa el flujo OTP por email).
3. Pega el contenido de `email_otp.html` y guarda.

> Sin este paso, Supabase envía su plantilla por defecto (que también trae el
> código si el proyecto lo soporta, pero sin la identidad visual FluxoGO).

## 2. SMTP propio (recomendado en producción)

Los límites del SMTP por defecto de Supabase (3 correos/hora en proyectos
free) alcanzan para probar, pero en producción conviene un SMTP propio.
**No requiere ningún cambio en la app**: `signInWithOtp` y `verifyOTP` en
`AuthRepositoryImpl` quedan intactos.

1. Crea la cuenta en el proveedor (ej. **Resend** o **Brevo**) y verifica tu
   dominio (registros SPF/DKIM en el DNS).
2. Supabase Dashboard → **Project Settings → Authentication → SMTP Settings**
   → activa *Enable custom SMTP* y completa:
   - Sender email: `no-reply@tudominio.com`
   - Sender name: `FluxoGO`
   - Host / Port: los del proveedor (p. ej. Resend: `smtp.resend.com` : 465)
   - Username / Password: las credenciales SMTP del proveedor
3. Guarda y envía un correo de prueba desde el dashboard.

## 3. Verificación rápida

- Desde Auth → Users → *Send email* (o desde la app: Ajustes → enviar código)
  debería llegar el correo con el código grande y centrado.
- Si llega a spam, revisa SPF/DKIM del dominio remitente.
