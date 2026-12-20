<p align="center"><img src="apps/calendario/assets/icono_windows.png" width="112" alt="Icono de Calendario"></p>

<h1 align="center">Calendario</h1>

<p align="center">Eventos y calendarios en iPhone y Windows, sin conexión y sincronizados con mi cuenta.</p>

<p align="center">Forma parte de mis apps de productividad: <a href="https://github.com/danieldiaz06/calendario">Calendario</a> · <a href="https://github.com/danieldiaz06/recordatorios">Recordatorios</a> · <a href="https://github.com/danieldiaz06/notas">Notas</a>, que comparten cuenta y datos a través de su <a href="https://github.com/danieldiaz06/servidor">servidor</a>.</p>

<p align="center"><a href="README.en.md">Read in English</a></p>

![Calendario en Windows](docs/screenshots/calendario.png)

Comparte cuenta y datos con Recordatorios y Notas: funciona sin conexión
y se sincroniza con el servidor ([servidor](https://github.com/danieldiaz06/servidor), Supabase)
cuando hay red.

## Descargar

Cada push a `main` compila la app en GitHub Actions y publica la versión **"ultima"** en *Releases*:
`Calendario-Setup.exe` (Windows) y `Calendario.ipa` (iPhone).

## Instalar en Windows

1. Descarga `Calendario-Setup.exe` y ábrelo. Si aparece SmartScreen, pulsa "Más información" → "Ejecutar de todas formas" (el instalador no está firmado).
2. Se instala solo para tu usuario (no pide administrador) y crea la app en el menú Inicio; el icono del escritorio es opcional.
3. Para actualizar, abre el instalador nuevo: sustituye la versión anterior y conserva tus datos.
4. Para desinstalar: Configuración → Aplicaciones → Aplicaciones instaladas.

## Instalar en iPhone (con Sideloadly y un Apple ID gratuito)

1. Instala Sideloadly (sideloadly.io) e iTunes de Apple (no la versión de la Microsoft Store) en el PC.
2. Conecta el iPhone por cable y acepta "Confiar en este ordenador".
3. Arrastra el `.ipa` a Sideloadly, escribe tu Apple ID y pulsa *Start*.
4. En el iPhone: Ajustes → General → VPN y gestión de dispositivos → tu Apple ID → *Confiar*.
5. En iOS 16 o posterior, activa Ajustes → Privacidad y seguridad → *Modo de desarrollador* y reinicia.

Con un Apple ID gratuito la app caduca a los **7 días**: vuelve a pasarla con Sideloadly (los datos se conservan).

## Primer uso

Abre la app, pulsa "Crear una cuenta" y escribe tu email y una contraseña (mínimo 6 caracteres). Confirma el email con el enlace que te llega y entra con "Entrar". Usa la misma cuenta en Windows y en iPhone; una vez dentro, funciona también sin conexión.

## Atajos (Windows)

Ctrl+N nuevo · Ctrl+F buscar · Esc cerrar.

## Alarmas

En un recordatorio con hora o un evento con aviso, activa **"Sonar como alarma"**. En iPhone con iOS 26 suena como una alarma del Reloj aunque esté en silencio; en Windows la notificación se queda en pantalla y repite el sonido hasta pulsar "Parar".

### Avisos en el PC

En Windows, **Calendario** avisa de los eventos y también de los recordatorios. Arranca con Windows oculto junto al reloj (icono de Calendario en la bandeja) y, al cerrar su ventana, sigue ahí avisando; así llegan también los que creas en el iPhone. Para abrirlo, haz clic en el icono; para cerrarlo del todo, clic derecho › *Salir*. Los recordatorios se quedan en pantalla hasta que los cierras, y las alarmas además suenan sin parar.

## Calendarios suscritos (.ics)

Para ver en tu calendario los de otros sitios (Canvas, Google, Outlook, iCloud…): **Calendarios › Suscribirse a un calendario…**, pega el enlace `.ics` (o `webcal://`), ponle nombre y color.

- Se actualiza solo **cada hora** en el servidor, aunque no tengas ninguna app abierta, y llega a Windows, al iPhone y al widget. Con el botón ↻ junto al calendario se actualiza al momento.
- Sus eventos se abren para leerlos (con sus notas y enlaces), pero **no se editan ni se mueven**: cambian en su origen. Tampoco se pueden crear eventos dentro.
- Para quitarlo, la papelera junto al calendario (no pasa por «Eliminados recientemente»: vuelve con el mismo enlace).
- En Canvas el enlace está en *Calendario › Feed de calendario*.

## Usar tus datos desde Claude (u otra IA)

Desde la app (icono del robot, junto a sincronizar) puedes crear un enlace de conector MCP para que tu
asistente vea y cambie tus datos. Cómo funciona y cómo añadirlo: [servidor](https://github.com/danieldiaz06/servidor).

## Desarrollo

- Flutter estable, Riverpod, go_router, Drift, Supabase, flutter_local_notifications.
- `apps/calendario`: el `main.dart`, el icono, el widget y las carpetas de iPhone y Windows.
- `packages/`: datos (base de datos local y sincronización), diseño (tema y componentes) y pantallas.
- `flutter analyze` y `flutter test` desde cada paquete; capturas con `CAPTURAS=1 flutter test --update-goldens` en `packages/pantallas`.
- Los iconos salen del repo de diseño común (`diseno`).

## Licencia

[MIT](LICENSE)
