<p align="center"><img src="apps/calendario/assets/icono_windows.png" width="112" alt="Calendario icon"></p>

<h1 align="center">Calendario</h1>

<p align="center">Events and calendars on iPhone and Windows, offline-first and synced to my account.</p>

<p align="center"><i>Calendario</i> is Spanish for calendar. Part of my productivity apps: <a href="https://github.com/danieldiaz06/calendario">Calendario</a> · <a href="https://github.com/danieldiaz06/recordatorios">Recordatorios</a> · <a href="https://github.com/danieldiaz06/notas">Notas</a>, sharing one account and one set of data through their <a href="https://github.com/danieldiaz06/servidor">server</a>.</p>

<p align="center"><a href="README.md">Leer en español</a></p>

![Calendario on Windows](docs/screenshots/calendario.png)

It shares one account and its data with Recordatorios and Notas: it works
offline and syncs with the [server](https://github.com/danieldiaz06/servidor) (Supabase) when online.
The interface is in Spanish.

## Download

Every push to `main` builds the app on GitHub Actions and publishes the **"ultima"** release:
`Calendario-Setup.exe` (Windows installer, per user, no admin rights) and `Calendario.ipa` (iPhone, install with Sideloadly).

## Use your data from Claude

The app can create an MCP connector link so an AI assistant can read and change your data on request.
See the [server](https://github.com/danieldiaz06/servidor) for details.

## Development

Flutter (stable), Riverpod, go_router, Drift and Supabase. `apps/calendario` holds the entry point, icon,
widget and the iOS/Windows projects; `packages/` holds data, design and screens.
Run `flutter analyze` and `flutter test` in each package. Full documentation (Spanish): [README.md](README.md).

## License

[MIT](LICENSE)
