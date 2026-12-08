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
- Notas: el editor es un único campo de texto Markdown con resaltado (los símbolos se ven atenuados) en lugar de un editor de bloques: el contenido se guarda tal cual en Markdown y no hay conversión que pueda perder formato.
- Notas: los bloques de código usan la fuente monoespaciada del sistema (Consolas en Windows, Menlo en iPhone); en las capturas de los tests salen como cuadros porque allí solo se carga Inter.
- Notas: la exportación en iPhone usa el menú Compartir (no hay "Guardar como" en iOS sin extensiones).
- El marco común usa un `Scaffold` para poder mostrar avisos con "Deshacer" y encoger el contenido cuando sale el teclado.
- Alarmas (a petición tuya): recordatorios con hora y eventos con aviso pueden "sonar como alarma". iPhone con iOS 26+: alarma del sistema (AlarmKit), suena aunque esté en silencio; con iOS anterior, notificación normal. Windows: notificación en modo alarma (se queda en pantalla y repite el sonido hasta pulsar "Parar"). El código nativo va dentro de AppDelegate.swift para no editar el proyecto de Xcode sin Mac.
- Una sola app, **Agenda** (a petición tuya), en lugar de tres: secciones Calendario, Recordatorios y Notas con un riel a la izquierda (Windows) o una barra inferior (iPhone). Cada sección conserva su color y su estado al cambiar. Se abre en Calendario. Con un Apple ID gratuito ocupa 1 hueco de 3.
- Los avisos de recordatorios y eventos se programan juntos en una sola pasada (antes cada app programaba los suyos).
- Icono propio y minimalista: hoja de calendario blanca con un check índigo sobre fondo índigo degradado; el mismo dibujo es la marca del riel.
- Estilo (elegido por ti): sobrio y limpio, un solo color (índigo #5156DB; #8E92F7 en oscuro). Los colores de listas y eventos que eliges siguen existiendo. Etiquetas de grupo en minúscula normal, sin mayúsculas.
- La app se abre en **Hoy**. Lo que se añade desde Hoy sin fecha va a hoy, en la primera lista.

