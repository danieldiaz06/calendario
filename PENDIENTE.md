# PENDIENTE (lo que depende de ti)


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
Ahora es **una sola app, Agenda**: desinstala Notas, Recordatorios y Calendario si las tenías (los datos están en tu cuenta).
La primera vez que marques algo como alarma, el iPhone pedirá permiso para alarmas: acéptalo.

## Activar «Continuar con Google» (lo tienes que hacer tú, ~10 minutos)
El botón ya está en la app; hasta que hagas esto, dirá «El acceso con Google aún no está activado en el servidor».
1. Entra en https://console.cloud.google.com → crea un proyecto (gratis) → «APIs y servicios» → «Pantalla de consentimiento de OAuth»: tipo **Externo**, nombre «Agenda», tu email. Añádete como usuario de prueba.
2. «Credenciales» → «Crear credenciales» → «ID de cliente de OAuth» → tipo **Aplicación web**.
   En «URI de redireccionamiento autorizados» pon: `https://bmakvyuzrfnucodeblhp.supabase.co/auth/v1/callback`
   Copia el **ID de cliente** y el **Secreto**.
3. En Supabase (proyecto mis-apps) → Authentication → Sign In / Providers → **Google** → actívalo y pega el ID y el secreto → Save.
4. En Supabase → Authentication → URL Configuration → «Redirect URLs» → añade estas dos:
   - `com.misapps.agenda://login-callback` (iPhone)
   - `http://127.0.0.1:53682/` (Windows)
Si tu cuenta actual usa el mismo Gmail, Supabase une las dos formas de entrar y verás los mismos datos.

## Widget del iPhone
- Necesita que la carpeta compartida (App Group) funcione con tu Apple ID gratuito. Sideloadly debería registrarla al instalar; si el widget dice «Abre Agenda para ver tu día» aunque la hayas abierto, es que no se pudo, y hay que mirarlo.
- El widget es una extensión: gasta 1 App ID más de los 10 por semana del Apple ID gratuito.
- Requiere iOS 17 o posterior (la app funciona desde iOS 15).
