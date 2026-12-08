# DECISIONES

- Monorepo con *pub workspaces* (raíz `pubspec.yaml`), un único `pubspec.lock`.
- Autor de los commits: `danieldiaz06 <danieldiaz06@users.noreply.github.com>` para no publicar el email real en un repo público.
- Supabase local (Docker, `supabase start`) para el test de RLS (pgTAP en `supabase/tests`). También corre en GitHub Actions.
- `updated_at` lo pone un trigger con `clock_timestamp()`; además el trigger impide cambiar `user_id` y `created_at`.
- Sin política DELETE en ninguna tabla: el borrado es solo lógico (`deleted_at`).
