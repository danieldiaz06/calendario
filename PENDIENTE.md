# PENDIENTE (lo que depende de ti)

## Apps separadas (Calendario, Recordatorios y Notas): prueba
- **Subir el conector nuevo al servidor** (para los widgets de Recordatorios y Notas): escribe en Claude Code `! npx supabase login`, entra con tu cuenta y pídeme «sube el conector». Mientras tanto esos dos widgets dirán «Abre … una vez»; el de Calendario y todo lo demás ya funcionan.
- **iPhone con Apple ID gratuito**: como mucho 3 apps instaladas a la vez con Sideloadly. Para probar las tres, desinstala Agenda mientras tanto (tus datos están en la cuenta). Cada app con su widget gasta 2 de los 10 App ID por semana: las tres juntas son 6.
- Si tienes Agenda y las separadas a la vez, los avisos te llegarán dos veces (de Agenda y de Calendario/Recordatorios).
- **Entrar con Google** en las apps separadas del iPhone y Android: añade en supabase.com → proyecto «mis-apps» → Authentication → URL Configuration → Redirect URLs: `com.misapps.calendario://login-callback`, `com.misapps.recordatorios://login-callback` y `com.misapps.notas://login-callback`. Con email y contraseña funciona sin hacer nada. En Windows también funciona sin hacer nada.


## Modo de desarrollador de Windows (opcional, solo para compilar en este PC)
`flutter build windows` en local falla con "Building with plugins requires symlink support".
No bloquea nada: los .exe se compilan en GitHub Actions. Si quieres compilar aquí:
1. Ejecuta `start ms-settings:developers` (o Configuración > Sistema > Para desarrolladores).
2. Activa "Modo de desarrollador".

## Confirmación del email al crear la cuenta (una vez)
Supabase pide confirmar el email. Al pulsar el enlace del correo el navegador abre `localhost` y da error:
**es normal, la cuenta ya queda confirmada**. Vuelve a la app y entra.
Si prefieres que no pase, en supabase.com → proyecto "mis-apps" → Authentication → URL Configuration,
cambia "Site URL" por `https://github.com/danieldiaz06/mis-apps` (o desactiva "Confirm email" en Authentication → Sign In / Providers → Email).

## Instalar las apps
Sigue los pasos de `README.md` (ZIP en Windows; Sideloadly con tu Apple ID en iPhone, se renueva cada 7 días).
Agenda tiene todo en una sola app. Para la prueba también están otra vez Calendario, Recordatorios y Notas por separado (ver arriba).
La primera vez que marques algo como alarma, el iPhone pedirá permiso para alarmas: acéptalo.

## «Continuar con Google»: activado (8-12-2026)
- Cliente OAuth «Agenda (Supabase)» en el proyecto de Google Cloud «My First Project» (no se pudo crear otro: límite de proyectos). Está en modo de prueba: solo pueden entrar los usuarios de prueba (tu Gmail ya lo es; se añaden más en Google Auth Platform → Público).
- Supabase: proveedor Google activado y redirecciones del iPhone y de Windows añadidas.
- Probado en el navegador: Supabase devuelve sesión y la cuenta de Google quedó unida a la de email (mismo usuario, mismos datos).
- Falta probarlo dentro de la app en iPhone y Windows.

## Widget del iPhone
- Funciona solo con instalar y abrir la app: la app registra el iPhone en tu cuenta y el widget pide sus datos al servidor (cada 30 min y cuando cambias algo). Si además Sideloadly activa la carpeta compartida, también la usa.
- Plan B si un día no sale nada: en Agenda, botón «Widget del iPhone» (cuadrícula, abajo) › copiar enlace › mantener pulsado el widget › Editar widget › Enlace › pegar.
- Diseño como el widget Calendario de Apple: mediano = hoy + próximos días; grande = horas de hoy y de mañana.
- El widget es una extensión: gasta 1 App ID más de los 10 por semana del Apple ID gratuito.
- Requiere iOS 17 o posterior (la app funciona desde iOS 15).

## Android
- **Guarda una copia de `claves/`** (fuera del PC: USB o tu nube). Es la clave de firma del APK; si se pierde, la próxima versión no se podrá instalar encima (habría que desinstalar, y lo no sincronizado se perdería). En GitHub está guardada como secret cifrado.
- Sin widget de pantalla de inicio en Android por ahora (el widget es solo de iPhone).

