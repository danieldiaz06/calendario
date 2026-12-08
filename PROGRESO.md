# PROGRESO

## Bloque 1 · Base común (hecho)
- [x] Monorepo con pub workspaces: `packages/diseno`, `packages/datos`, `apps/{notas,recordatorios,calendario}`.
- [x] Migración de Supabase con RLS en todas las tablas + 22 tests pgTAP (verificados en Supabase local).
- [x] Drift, motor de sincronización offline-first, conflictos (copia de la nota perdedora), avisos locales, login.
- [x] 41 tests de `packages/datos` en verde (sincronización, offline + reinicio, repeticiones, fechas, alta rápida).
- [x] `flutter analyze` sin errores.
- [x] Apps mínimas con tema, idioma español y sesión.
- [x] Workflow `compilar.yml` (análisis, tests, RLS, 3 × Windows ZIP, 3 × iOS .ipa, release).
- [x] Repo en GitHub "mis-apps" + primer workflow en verde (run 48075003940: 3 ZIP + 3 .ipa).
- [x] Proyecto Supabase "mis-apps" (eu-west-3, plan gratuito) + migración + secrets en GitHub. Asesor de seguridad sin avisos.

## Bloque 2 · Recordatorios (hecho, pendiente de CI)
- [x] Barra lateral: Buscar, Hoy, Programados, Todos, Completados (con contadores) y listas con color (crear, editar, eliminar).
- [x] Alta rápida con vista previa ("comprar pan mañana 18:00", "cada lunes", "!!").
- [x] Filas con casilla, prioridad, fecha (en rojo si vence), repetición, lista y subtareas.
- [x] Detalle: título, notas, lista, fecha, hora, repetición, prioridad y subtareas; se guarda al cerrar.
- [x] Aviso local a la hora; se cancela al completar o borrar (lógica en `packages/datos`).
- [x] Ctrl+N nuevo, Ctrl+F buscar, Esc cerrar.
- [x] 7 tests de widgets (alta rápida, completar, detalle, 390/1440 claro/oscuro sin desbordes).
- [x] Capturas revisadas en `apps/recordatorios/test/capturas` (se regeneran con `CAPTURAS=1 flutter test --update-goldens`).
- [x] Iconos propios de las tres apps (`packages/pruebas/test/iconos_test.dart`).
## Bloque 3 · Calendario (en curso)
## Bloque 4 · Notas (pendiente)
## Bloque 5 · Repaso final (pendiente)
