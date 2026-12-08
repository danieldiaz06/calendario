# DECISIONES

- Monorepo con *pub workspaces* (raíz `pubspec.yaml`), un único `pubspec.lock`.
- Autor de los commits: `danieldiaz06 <danieldiaz06@users.noreply.github.com>` para no publicar el email real en un repo público.
- Supabase local (Docker, `supabase start`) para el test de RLS (pgTAP en `supabase/tests`). También corre en GitHub Actions.
- `updated_at` lo pone un trigger con `clock_timestamp()`; además el trigger impide cambiar `user_id` y `created_at`.
- Sin política DELETE en ninguna tabla: el borrado es solo lógico (`deleted_at`).
- Proyecto Supabase "mis-apps" en eu-west-3 (París), la misma región que tus otros proyectos y cercana a Madrid.
- Las apps usan la clave publicable moderna (`sb_publishable_...`), no la `anon` heredada.
- Desarrollar y probar las apps de iPhone con Flutter + GitHub Actions + Sideloadly. xtool solo compila apps Swift; queda como opción para instalar el .ipa o para futuras apps solo de iPhone.
