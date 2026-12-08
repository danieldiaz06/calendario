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
