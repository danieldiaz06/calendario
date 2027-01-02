<p align="center"><img src="apps/calendario/assets/icono_windows.png" width="112" alt="Calendario icon"></p>

<h1 align="center">Calendario</h1>

<p align="center">Events and calendars on Windows, Linux, Android and iPhone, offline-first and synced to my account.</p>

<p align="center"><i>Calendario</i> is Spanish for calendar. Part of my productivity apps: <a href="https://github.com/danieldiaz06/calendario">Calendario</a> · <a href="https://github.com/danieldiaz06/recordatorios">Recordatorios</a> · <a href="https://github.com/danieldiaz06/notas">Notas</a>, sharing one account and one set of data through their <a href="https://github.com/danieldiaz06/servidor">server</a>.</p>

<p align="center"><a href="README.md">Leer en español</a></p>

![Calendario on Windows](docs/screenshots/calendario.png)

It shares one account and its data with Recordatorios and Notas: it works
offline and syncs with the [server](https://github.com/danieldiaz06/servidor) (Supabase) when online.
The interface is in Spanish.

## Download

| System | File | Updates itself |
|---|---|---|
| Windows 10/11 | [Calendario-Setup.exe](https://github.com/danieldiaz06/calendario/releases/latest/download/Calendario-Setup.exe) (per user, no admin rights) | yes |
| Linux (x86_64, glibc 2.35+, GTK 3) | [Calendario-x86_64.AppImage](https://github.com/danieldiaz06/calendario/releases/latest/download/Calendario-x86_64.AppImage) | yes |
| Android 7+ (arm64) | [Calendario.apk](https://github.com/danieldiaz06/calendario/releases/latest/download/Calendario.apk) | yes |
| iPhone | [Calendario.ipa](https://github.com/danieldiaz06/calendario/releases/latest/download/Calendario.ipa) (install with Sideloadly) | no |

Every push to `main` builds the app on GitHub Actions and publishes a new release. The app checks this repository's
releases when it starts and every 6 hours, downloads the new version in the background, verifies its SHA-256 and
switches to it on the next start. It connects to GitHub for that and sends none of your data. On Android the first
update asks for permission; from Android 12 on, later ones install themselves when you leave the app. On Linux, alerts only fire while the app is open. On Windows the app does not stay in the background: Windows delivers the alerts, and at sign-in the app starts hidden for a moment to sync and schedule them.

## Use your data from Claude

The app can create an MCP connector link so an AI assistant can read and change your data on request.
See the [server](https://github.com/danieldiaz06/servidor) for details.

## Development

Flutter (stable), Riverpod, go_router, Drift and Supabase. `apps/calendario` holds the entry point, icon,
widget and the project of each platform; `packages/` holds data, design and screens.
Run `flutter analyze` and `flutter test` in each package. Full documentation (Spanish): [README.md](README.md).

## License

[MIT](LICENSE)
