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

## Bloque 2 · Recordatorios (hecho, CI en verde: run 48081207050)
- [x] Barra lateral: Buscar, Hoy, Programados, Todos, Completados (con contadores) y listas con color (crear, editar, eliminar).
- [x] Alta rápida con vista previa ("comprar pan mañana 18:00", "cada lunes", "!!").
- [x] Filas con casilla, prioridad, fecha (en rojo si vence), repetición, lista y subtareas.
- [x] Detalle: título, notas, lista, fecha, hora, repetición, prioridad y subtareas; se guarda al cerrar.
- [x] Aviso local a la hora; se cancela al completar o borrar (lógica en `packages/datos`).
- [x] Ctrl+N nuevo, Ctrl+F buscar, Esc cerrar.
- [x] 7 tests de widgets (alta rápida, completar, detalle, 390/1440 claro/oscuro sin desbordes).
- [x] Capturas revisadas en `apps/recordatorios/test/capturas` (se regeneran con `CAPTURAS=1 flutter test --update-goldens`).
- [x] Iconos propios de las tres apps (`packages/pruebas/test/iconos_test.dart`).
## Bloque 3 · Calendario (hecho, CI en verde: run 48083348806)
- [x] Vistas Mes, Semana y Día; la semana empieza en lunes. Navegación anterior/hoy/siguiente.
- [x] Barra lateral con mes pequeño (puntos en días con algo) y agenda del día elegido.
- [x] Eventos con color, lugar, notas, todo el día, repetición y aviso (panel de creación/edición).
- [x] Arrastrar para mover (ratón: directo; dedo: mantener pulsado) y estirar por abajo para cambiar la duración; en Mes, arrastrar a otro día.
- [x] Eventos solapados en columnas; línea de la hora actual.
- [x] Recordatorios con fecha en las tres vistas, con casilla para completarlos; también se pueden arrastrar a otro día en Mes.
- [x] Búsqueda de eventos (Ctrl+F), Ctrl+N nuevo evento, Esc cerrar.
- [x] 11 tests (reparto en columnas, completar, arrastrar, estirar, crear, mover en mes, 390/1440 claro/oscuro).
- [x] Capturas revisadas en `apps/calendario/test/capturas`.
## Bloque 4 · Notas (hecho, CI en verde: run 48085140699)
- [x] Carpetas (crear, renombrar, eliminar), "Todas las notas" con contadores, fijar notas arriba.
- [x] Papelera de 30 días con aviso de cuántos quedan, recuperar, eliminar definitivamente y vaciar.
- [x] Búsqueda por título y texto (Ctrl+F).
- [x] Editor Markdown con resaltado: títulos, negrita, listas, numeradas, casillas (se marcan tocando "[ ]"), citas, código y enlaces; Intro continúa listas.
- [x] Guardado automático (0,6 s tras dejar de escribir y al salir); una nota nueva que se deja vacía no se guarda.
- [x] Menú "/" para insertar bloques (flechas + Intro) y "[[" con sugerencias de notas; los enlaces [[nota]] abren o crean la nota.
- [x] Exportar a .md (Windows: Guardar como; iPhone: Compartir → Guardar en Archivos).
- [x] Las copias por conflicto ya las crea la sincronización (paquete datos).
- [x] 15 tests (6 de lógica Markdown, 9 de pantalla, 390/1440 claro/oscuro sin desbordes).
- [x] Capturas revisadas en `apps/notas/test/capturas`.
## Alarmas (hecho, CI en verde: run 48088938051)
- [x] "Sonar como alarma" en recordatorios con hora y eventos con aviso; sincronizado (columna `alarm`).
- [x] iPhone: AlarmKit (iOS 26+), con respaldo de notificación normal. Windows: notificación de alarma.
## Una sola app: Agenda (hecho, CI en verde: run 48090531879)
- [x] Notas, Recordatorios y Calendario dentro de `apps/agenda`; riel (>=600 px) o barra inferior (<600 px).
- [x] Atajos Ctrl+1/2/3 para cambiar de sección; Ctrl+N/F/Esc actúan en la sección visible.
- [x] 37 tests (33 de las secciones + 4 del armazón).
## Pulido visual y pantalla Hoy (hecho, pendiente de CI)
- [x] Estilo sobrio: acento neutro en blanco y negro (más claro en oscuro), neutros nuevos, títulos con tracking ajustado.
- [x] Iconos de las barras en gris y el elegido en el acento; eventos con relleno suave y borde (sin franja lateral).
- [x] Pantalla Hoy: eventos del día (el actual marcado "Ahora"), recordatorios de hoy y vencidos, notas fijadas, y campo para añadir para hoy.
- [x] Icono nuevo minimalista (calendario + check). 42 tests; capturas revisadas en `apps/agenda/test/capturas`.
## Bloque 5 · Repaso final (pendiente)

## Google y widget (hecho en código; pendiente de tu configuración y de probar en el iPhone)
- [x] Botón «Continuar con Google» en la pantalla de acceso (iPhone y Windows). Activado en Google y Supabase y probado en el navegador.
- [x] Widget «Hoy» para iPhone (pequeño, mediano, grande, pantalla bloqueada) con eventos y recordatorios del día.
- [x] Tests: 47 en la app, 43 en datos.

## Conector de IA (MCP) — 2026-12-08
- Función Edge «asistente» desplegada en Supabase (sin verificación JWT: se autentica con el token de la URL) y migración `asistente` aplicada.
- Verificado: pruebas Deno (11), pruebas SQL de permisos, prueba de punta a punta en CI, panel de la app (2 pruebas) y llamadas de solo lectura contra el proyecto real con un enlace temporal (ya desactivado).
- Aviso de Supabase esperado: las funciones `asistente_crear_enlace` y `asistente_revocar` son SECURITY DEFINER ejecutables por usuarios con sesión; es intencionado (comprueban auth.uid()).
- 2026-12-08 · Calendarios como en Apple: crear (Universidad, OJE, Entrenos…), color, editar, eliminar (con sus eventos), mostrar/ocultar por dispositivo y elegir calendario en cada evento. Sincronizados con Supabase (migración aplicada). Conector de IA: `ver_calendarios`, `crear_calendario` y parámetro `calendario` en crear/editar evento; desplegado (v3) y comprobado contra el proyecto real con un enlace temporal ya desactivado. Pruebas: datos 46, app 56, Deno 12.
- 2026-12-08 · Widget del iPhone como el de Calendario de Apple y funcionando sin App Group: la app registra el iPhone (clave del dispositivo) y el widget lee del servidor (GET asistente/<clave>/widget, solo lectura). Plan B: enlace pegado en «Editar widget». Migración «widget» aplicada y función «asistente» v4 desplegada; comprobado en producción que una clave no registrada da 403. Pruebas: Deno 13, punta a punta con widget y registro.
- 2026-12-08 · Festivos y límites resueltos: calendarios incluidos «Festivos» (España, Comunidad de Madrid y Madrid capital, oficiales 2026-2027) y «Días importantes» (Día de la Madre, cambio de hora, Nochebuena…), que se pueden ocultar; cambiar/borrar solo una repetición, esta y las siguientes o toda la serie; repetir en días concretos («lunes y miércoles») y cada año, con fecha de fin; papelera de 30 días («Eliminados recientemente») para eventos y recordatorios; imágenes en notas (Markdown); el conector puede editar/borrar calendarios y listas, crear/renombrar/borrar carpetas, ver la papelera y restaurar. Migración «series_papelera» aplicada y función «asistente» v5 desplegada (arranca bien en producción). Pruebas: datos 59, app 60, Deno 18.
- 2026-12-09 · Notas como Apple Notas: se escribe con formato sin ver Markdown (se sigue guardando en Markdown), panel «Formato» (Aa), tareas con círculo que se marcan al tocarlas, deshacer, botón ✓ «Hecho», píldora inferior (Aa, tareas, adjuntar, nota nueva) y barra de formato en el ordenador. Calendario como Apple Calendario: Año › Mes › Día en el iPhone, día en «Un día / Varios días / Lista», mes «Compacta / Detalles / Lista», botón «Hoy»; en el ordenador Día, Semana, Mes, Año y Lista. Volver deslizando desde el borde en Notas, Calendario y el resto. Pruebas: datos 59, app 91 (28 nuevas del modelo de notas). Pendiente de probar en el iPhone real.
- 2026-12-10 · Calendarios suscritos por enlace .ics: función «suscripciones» (lee el enlace, convierte VEVENT con zonas horarias, repeticiones —las que no entiende la app se despliegan—, EXDATE y repeticiones cambiadas; ids fijos por evento, solo escribe lo que cambia y borra lo que desaparece), pg_cron cada hora (minuto 7) vía pg_net con la dirección en Vault («url_funciones»). Migración «suscripciones» aplicada y función desplegada; probado en producción con el feed de Canvas (33 eventos; una segunda lectura no reescribe nada). En la app: «Suscribirse a un calendario…», estado y ↻ por calendario, eventos de solo lectura (ficha, sin arrastrar ni estirar, fuera del selector de calendario). Festivos y Días importantes con colores fijos que no se pueden elegir (pizarra y piedra). Semana y día al estilo Notion Calendar: tinta del color con barra, título y hora, pasados apagados, fin de semana sombreado, hora actual en el margen y eventos que coinciden en columnas (si empiezan a menos de 30 min) o encima con sangría. Pruebas Deno de .ics: 6 (pasadas con Node; CI con Deno).
- 2026-12-10 · Arreglos: avisos en el PC (Calendario arranca con Windows en la bandeja, cerrar la ventana no la cierra, una sola copia, avisa eventos y recordatorios; Recordatorios ya no avisa en Windows para no repetir; los avisos pendientes se quitan uno a uno porque Windows no tiene cancelAllPendingNotifications; tocar un aviso abre la ventana). Botón «Hoy» (en el iPhone no movía el mes ni el año; ahora vuelve a hoy y a la hora actual). Notas en el iPhone: el cursor saltaba al borrar letras repetidas y con el autocorrector, y un eco tardío del guardado volvía a cargar el texto anterior mientras se escribía.
