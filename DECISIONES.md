# DECISIONES

- Monorepo con *pub workspaces* (raíz `pubspec.yaml`), un único `pubspec.lock`.
- Autor de los commits: `danieldiaz06 <danieldiaz06@users.noreply.github.com>` para no publicar el email real en un repo público.
- Supabase local (Docker, `supabase start`) para el test de RLS (pgTAP en `supabase/tests`). También corre en GitHub Actions.
- `updated_at` lo pone un trigger con `clock_timestamp()`; además el trigger impide cambiar `user_id` y `created_at`.
- Sin política DELETE en ninguna tabla: el borrado es solo lógico (`deleted_at`).
- Proyecto Supabase "mis-apps" en eu-west-3 (París), la misma región que tus otros proyectos y cercana a Madrid.
- Las apps usan la clave publicable moderna (`sb_publishable_...`), no la `anon` heredada.
- Desarrollar y probar las apps de iPhone con Flutter + GitHub Actions + Sideloadly. xtool solo compila apps Swift; queda como opción para instalar el .ipa o para futuras apps solo de iPhone.
- Los recordatorios creados sin lista van a la primera lista; en Hoy y Programados, sin fecha se crean para hoy (si no, desaparecerían de la vista).
- El detalle de un recordatorio se guarda al cerrar el panel (no en cada tecla) para no generar una versión por letra.
- Capturas y tests de pantalla con datos de ejemplo y reloj fijo (martes 8-12-2026 10:00); las imágenes solo se regeneran con CAPTURAS=1 porque dependen de la fuente.
- Iconos dibujados con código (sin recursos de terceros). No se usa `ASSETCATALOG...=AppIcon` que mete flutter_launcher_icons por error.
- Calendario: mover o estirar un evento que se repite cambia toda la serie (no hay excepciones por ocurrencia, la opción más simple).
- Calendario: con ratón se arrastra directamente; con el dedo hay que mantener pulsado (si no, no se podría desplazar la rejilla).
- Calendario: los avisos de recordatorios solo los programa la app Recordatorios, para no duplicar notificaciones.
