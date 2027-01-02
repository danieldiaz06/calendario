import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'avisos.dart';
import 'db/base_datos.dart';
import 'logica/tiempo.dart';
import 'repos/repositorios.dart';
import 'servidor.dart';
import 'sync/esquema.dart';
import 'sync/motor_sync.dart';
import 'sync/remoto_supabase.dart';

abstract final class Config {
  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _clave = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  /// El servidor que llevaban dentro las versiones que no dejaban elegirlo (--dart-define, opcional).
  /// Solo sirve para que los dispositivos que ya lo usaban sigan igual: ver [Servidor.elegida].
  static Servidor? get servidorAnterior {
    if (_url.isEmpty || _clave.isEmpty) return null;
    return Servidor(_url.endsWith('/') ? _url.substring(0, _url.length - 1) : _url, _clave);
  }

  /// Vuelta del acceso con Google. Las dos deben estar en Supabase → Authentication → URL Configuration.
  /// Cada app tiene la suya (`com.misapps.<app>://login-callback`); la pone lanzarApp.
  static String vueltaIos = 'com.misapps.agenda://login-callback';
  static const puertoWindows = 53682;
  static const vueltaWindows = 'http://127.0.0.1:$puertoWindows/';
}

/// Punto de entrada a datos, sesión y sincronización de una app.
class Nucleo extends ChangeNotifier {
  Nucleo._(this.db, this.tablas, this.avisos, this._eleccion, [List<EspecTabla>? conAvisos])
      : conAvisos = conAvisos ?? tablas {
    notas = RepoNotas(db, alCambiar: _cambioLocal);
    recordatorios = RepoRecordatorios(db,
        alCambiar: _cambioLocal, avisos: this.conAvisos.contains(especReminders) ? avisos : null);
    eventos = RepoEventos(db, alCambiar: _cambioLocal, avisos: this.conAvisos.contains(especEvents) ? avisos : null);
  }

  /// Sin servidor ni avisos: solo para tests y capturas.
  factory Nucleo.local(BaseDatos db, List<EspecTabla> tablas, {Eleccion eleccion = const Eleccion.local()}) =>
      Nucleo._(db, tablas, null, eleccion);

  final BaseDatos db;
  final List<EspecTabla> tablas;

  /// Conexión con el servidor elegido; null si los datos están solo en este dispositivo.
  SupabaseClient? get cliente => _cliente;
  SupabaseClient? _cliente;

  Eleccion _eleccion;
  Servidor? get servidor => _eleccion.servidor;

  /// Aún no se ha dicho dónde guardar los datos (primera vez que se abre).
  bool get sinElegir => !_eleccion.hecha;

  /// Qué formas de entrar tiene el servidor (se preguntan al enseñar el acceso).
  AccesosServidor accesos = const AccesosServidor();
  final Avisos? avisos;

  /// Tablas cuyos avisos programa esta app (Calendario muestra recordatorios pero no los avisa:
  /// de eso se encarga Recordatorios, como en Apple).
  final List<EspecTabla> conAvisos;

  late final RepoNotas notas;
  late final RepoRecordatorios recordatorios;
  late final RepoEventos eventos;

  MotorSync? motor;
  RemotoSupabase? _remoto;
  StreamSubscription<AuthState>? _subAuth;
  StreamSubscription<EstadoSync>? _subEstado;

  EstadoSync _estado = EstadoSync.sinCuenta;
  EstadoSync get estado => _estado;

  bool get modoLocal => servidor == null;
  User? get usuario => cliente?.auth.currentUser;

  /// La app puede usarse: hay sesión o se ha elegido usarla sin servidor.
  bool get listo => !sinElegir && (modoLocal || usuario != null);

  static Future<Nucleo> abrir({
    required String nombre,
    required List<EspecTabla> tablas,
    List<EspecTabla>? conAvisos,
  }) async {
    Tiempo.iniciar();
    final db = BaseDatos(driftDatabase(name: nombre));
    final usadaAntes =
        await db.customSelect("SELECT 1 FROM sync_state WHERE tabla = '__usuario'").getSingleOrNull() != null;
    final eleccion = await Servidor.elegida(anterior: Config.servidorAnterior, usadaAntes: usadaAntes);
    final avisos = Avisos();
    try {
      await avisos.iniciar(nombre);
    } catch (e) {
      debugPrint('Avisos no disponibles: $e');
    }
    final n = Nucleo._(db, tablas, avisos, eleccion, conAvisos);
    await n._arrancar();
    return n;
  }

  Future<void> _arrancar() async {
    if (tablas.contains(especNotes)) await notas.purgarPapelera();
    if (tablas.contains(especReminders)) await recordatorios.purgarPapelera();
    if (tablas.contains(especEvents)) await eventos.purgarPapelera();
    if (servidor != null) await _abrirServidor(servidor!);
    await _reprogramarAvisos();
  }

  Future<void> _abrirServidor(Servidor s) async {
    await Supabase.initialize(url: s.url, publishableKey: s.clave);
    final c = _cliente = Supabase.instance.client;
    _subAuth = c.auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedIn || s.event == AuthChangeEvent.initialSession) {
        if (s.session != null) _conSesion(s.session!.user);
      } else if (s.event == AuthChangeEvent.signedOut) {
        _sinSesion();
      }
      notifyListeners();
    });
    if (c.auth.currentUser != null) await _conSesion(c.auth.currentUser!);
  }

  Future<void> _cerrarServidor() async {
    await _subAuth?.cancel();
    _subAuth = null;
    await _sinSesion();
    if (_cliente == null) return;
    _cliente = null;
    await Supabase.instance.dispose();
  }

  /// Empieza a usar [s] (ya comprobado). Lo que hay en el dispositivo se sube al entrar con la cuenta.
  Future<void> conectar(Servidor s, AccesosServidor accesosDe) async {
    if (_cliente != null) {
      await _salirSinFallar();
      await _cerrarServidor();
    }
    if (s.url != servidor?.url) await db.conservarAlCambiarDeCuenta();
    await s.guardar();
    _eleccion = Eleccion.con(s);
    accesos = accesosDe;
    await _abrirServidor(s);
    notifyListeners();
  }

  /// Deja los datos solo en este dispositivo: la cuenta y lo que tenga el servidor no se tocan.
  Future<void> usarLocal() async {
    if (_cliente != null) {
      await _salirSinFallar();
      await _cerrarServidor();
      await db.conservarAlCambiarDeCuenta();
    }
    await Servidor.guardarLocal();
    _eleccion = const Eleccion.local();
    notifyListeners();
    await _reprogramarAvisos();
  }

  /// Vuelve a preguntar qué formas de entrar admite el servidor; sin conexión se quedan las que había.
  Future<void> refrescarAccesos() async {
    final s = servidor;
    if (s == null) return;
    try {
      final a = await s.comprobar(const []);
      if (s.url != servidor?.url) return;
      accesos = a;
      notifyListeners();
    } catch (_) {}
  }

  Future<void>? _entrando;

  /// De una en una: al arrancar, la sesión guardada llega por dos caminos a la vez.
  Future<void> _conSesion(User u) => _entrando ??= _abrirSesion(u).whenComplete(() => _entrando = null);

  Future<void> _abrirSesion(User u) async {
    if (motor != null) return;
    await db.prepararCuenta(u.id);
    final remoto = RemotoSupabase(cliente!, tablas);
    final m = MotorSync(db, remoto, tablas);
    _remoto = remoto;
    motor = m;
    _subEstado = m.estados.listen((e) {
      _estado = e;
      notifyListeners();
      if (e == EstadoSync.alDia || e == EstadoSync.pendiente) _reprogramarAvisos();
    });
    m.iniciar();
    notifyListeners();
  }

  Future<void> _sinSesion() async {
    await _subEstado?.cancel();
    await motor?.detener();
    await _remoto?.cerrar();
    motor = null;
    _remoto = null;
    _estado = EstadoSync.sinCuenta;
    notifyListeners();
  }

  Future<void> _avisosEnCurso = Future.value();

  /// De uno en uno: dos pasadas a la vez dejarían avisos repetidos.
  Future<void> _reprogramarAvisos() => _avisosEnCurso = _avisosEnCurso.then((_) => _programarAvisos());

  /// Sube y baja lo pendiente y deja los avisos programados, para poder cerrar la app.
  /// Con [insistir], reintenta hasta tener conexión (al iniciar Windows la red tarda).
  Future<void> ponerAlDia({required Duration maximo, bool insistir = false}) async {
    final limite = DateTime.now().add(maximo);
    final m = motor;
    while (m != null) {
      final queda = limite.difference(DateTime.now());
      if (queda <= Duration.zero) break;
      try {
        await m.sincronizar().timeout(queda);
        // Si ya había una en marcha, la segunda recoge los últimos cambios.
        await m.sincronizar().timeout(queda);
      } on TimeoutException {
        break;
      }
      if (!insistir || m.estado == EstadoSync.alDia) break;
      await Future<void>.delayed(const Duration(seconds: 5));
    }
    await _reprogramarAvisos();
  }

  Future<void> _programarAvisos() async {
    try {
      // Todos juntos: sincronizar() cancela los pendientes y programa los más próximos.
      await avisos?.sincronizar([
        if (conAvisos.contains(especReminders)) ...await recordatorios.conAviso(),
        if (conAvisos.contains(especEvents)) ...await eventos.conAviso(),
      ]);
    } catch (e) {
      debugPrint('No se pudieron programar avisos: $e');
    }
  }

  void _cambioLocal() {
    motor?.programar();
    if (motor != null && _estado != EstadoSync.sincronizando) {
      _estado = EstadoSync.pendiente;
      notifyListeners();
    }
  }

  /// Sincroniza ya (al volver a primer plano, por ejemplo).
  void sincronizarAhora() => motor?.sincronizar();

  Future<String?> entrar(String email, String clave) async {
    try {
      await cliente!.auth.signInWithPassword(email: email, password: clave);
      return null;
    } on AuthException catch (e) {
      return _traducir(e);
    } catch (e) {
      return 'No hay conexión. Inténtalo de nuevo.';
    }
  }

  Future<String?> crearCuenta(String email, String clave) async {
    try {
      final r = await cliente!.auth.signUp(email: email, password: clave);
      if (r.session == null) {
        return '✓ Cuenta creada. Abre el email de confirmación y después entra aquí.';
      }
      return null;
    } on AuthException catch (e) {
      return _traducir(e);
    } catch (e) {
      return 'No hay conexión. Inténtalo de nuevo.';
    }
  }

  /// Entra con la cuenta de Google. En iPhone la sesión llega por el enlace de vuelta
  /// (la recoge supabase_flutter); en Windows la app escucha un momento en un puerto local.
  Future<String?> entrarConGoogle() async {
    try {
      if (Platform.isIOS || Platform.isAndroid || Platform.isMacOS) {
        await cliente!.auth.signInWithOAuth(
          OAuthProvider.google,
          redirectTo: Config.vueltaIos,
          authScreenLaunchMode: LaunchMode.externalApplication,
        );
        return null;
      }
      final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, Config.puertoWindows);
      try {
        final r = await cliente!.auth.getOAuthSignInUrl(provider: OAuthProvider.google, redirectTo: Config.vueltaWindows);
        if (!await launchUrl(Uri.parse(r.url), mode: LaunchMode.externalApplication)) {
          return 'No se pudo abrir el navegador.';
        }
        await for (final pet in servidor.timeout(const Duration(minutes: 5))) {
          final q = pet.uri.queryParameters;
          if (!q.containsKey('code') && !q.containsKey('error')) {
            pet.response.statusCode = HttpStatus.notFound;
            await pet.response.close();
            continue;
          }
          final ok = q.containsKey('code');
          pet.response
            ..headers.contentType = ContentType.html
            ..write('<!DOCTYPE html><html lang="es"><meta charset="utf-8"><title>Agenda</title>'
                '<body style="font-family:system-ui;text-align:center;padding-top:20vh;color:#18181B">'
                '<h2>${ok ? 'Listo' : 'No se pudo entrar'}</h2>'
                '<p>Ya puedes cerrar esta pestaña y volver a Agenda.</p></body></html>');
          await pet.response.close();
          if (!ok) return 'Google no autorizó el acceso.';
          await cliente!.auth.exchangeCodeForSession(q['code']!);
          return null;
        }
        return 'No se completó el acceso con Google.';
      } finally {
        await servidor.close(force: true);
      }
    } on TimeoutException {
      return 'Se agotó el tiempo para entrar con Google.';
    } on SocketException {
      return 'No se pudo preparar el acceso (¿hay otra Agenda abierta?).';
    } on AuthException catch (e) {
      return _traducir(e);
    } catch (e) {
      return 'No hay conexión. Inténtalo de nuevo.';
    }
  }

  /// Cierra sesión. Si hay cambios sin subir, se conservan hasta la próxima sesión del mismo usuario.
  Future<void> salir() async {
    await motor?.sincronizar();
    await cliente?.auth.signOut();
  }

  /// Sin conexión no se puede avisar al servidor, pero la sesión se deja igualmente.
  Future<void> _salirSinFallar() async {
    try {
      await salir().timeout(const Duration(seconds: 15));
    } catch (e) {
      debugPrint('No se pudo cerrar la sesión en el servidor: $e');
    }
  }

  Future<int> pendientes() async => (await motor?.pendientes()) ?? 0;

  String _traducir(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) return 'Email o contraseña incorrectos.';
    if (m.contains('not confirmed')) return 'Confirma tu email antes de entrar (revisa tu correo).';
    if (m.contains('already registered')) return 'Ya existe una cuenta con ese email.';
    if (m.contains('password')) return 'La contraseña no es válida (mínimo 6 caracteres).';
    if (m.contains('rate limit')) return 'Demasiados intentos. Espera unos minutos.';
    if (m.contains('provider is not enabled') || m.contains('unsupported provider')) {
      return 'El acceso con Google aún no está activado en el servidor.';
    }
    return e.message;
  }

  @override
  Future<void> dispose() async {
    await _subAuth?.cancel();
    await _sinSesion();
    await db.close();
    super.dispose();
  }
}

final nucleoProvider = ChangeNotifierProvider<Nucleo>((ref) => throw UnimplementedError('Se inyecta en main'));

// Atajos de lectura reactiva.
final notasRepoProvider = Provider((ref) => ref.watch(nucleoProvider.select((n) => n.notas)));
final recordatoriosRepoProvider = Provider((ref) => ref.watch(nucleoProvider.select((n) => n.recordatorios)));
final eventosRepoProvider = Provider((ref) => ref.watch(nucleoProvider.select((n) => n.eventos)));

final listasProvider = StreamProvider((ref) => ref.watch(recordatoriosRepoProvider).listas());
final recordatoriosProvider = StreamProvider((ref) => ref.watch(recordatoriosRepoProvider).todos());
final calendariosProvider = StreamProvider((ref) => ref.watch(eventosRepoProvider).calendarios());

/// Todos los eventos, también los de calendarios ocultos (para buscar o editar).
final todosEventosProvider = StreamProvider((ref) => ref.watch(eventosRepoProvider).todos());

/// Festivos y días importantes del año pasado al de dentro de dos (se calculan, no se guardan).
final diasEspecialesProvider = Provider<List<Event>>((ref) {
  final anio = Tiempo.hoy().anio;
  return eventosEspeciales(Fecha(anio - 1, 1, 1), Fecha(anio + 2, 12, 31));
});

/// Eventos visibles: los guardados más festivos y días importantes,
/// sin los de calendarios ocultos en este dispositivo.
final eventosProvider = Provider<AsyncValue<List<Event>>>((ref) {
  final ocultos = ref.watch(calendariosOcultosProvider);
  final especiales = ref.watch(diasEspecialesProvider);
  return ref.watch(todosEventosProvider).whenData((l) => [
        for (final e in [...l, ...especiales])
          if (e.calendarId == null || !ocultos.contains(e.calendarId)) e,
      ]);
});
final carpetasProvider = StreamProvider((ref) => ref.watch(notasRepoProvider).carpetas());

/// Hora actual que se refresca cada minuto (para "vencido", línea de ahora...).
final relojProvider = StreamProvider<DateTime>((ref) async* {
  yield Tiempo.ahoraUtc();
  yield* Stream.periodic(const Duration(minutes: 1), (_) => Tiempo.ahoraUtc());
});

/// Para usar el tipo `Value` de drift sin importarlo en las apps.
typedef Valor<T> = Value<T>;

/// Calendarios ocultos en este dispositivo y el último usado (para los eventos nuevos).
/// Se guardan en el dispositivo, no se sincronizan (como en Apple).
class PrefsCalendarios {
  const PrefsCalendarios({this.ocultos = const {}, this.porDefecto});

  final Set<String> ocultos;
  final String? porDefecto;

  static const _claveOcultos = 'calendarios_ocultos';
  static const _clavePorDefecto = 'calendario_por_defecto';

  static Future<PrefsCalendarios> leer() async {
    try {
      final p = await SharedPreferences.getInstance();
      return PrefsCalendarios(
          ocultos: (p.getStringList(_claveOcultos) ?? const []).toSet(), porDefecto: p.getString(_clavePorDefecto));
    } catch (_) {
      return const PrefsCalendarios();
    }
  }
}

class CalendariosElegidos extends Notifier<PrefsCalendarios> {
  CalendariosElegidos([this._inicial = const PrefsCalendarios()]);

  final PrefsCalendarios _inicial;

  @override
  PrefsCalendarios build() => _inicial;

  Future<void> mostrar(String id, bool visible) async {
    final o = {...state.ocultos};
    visible ? o.remove(id) : o.add(id);
    state = PrefsCalendarios(ocultos: o, porDefecto: state.porDefecto);
    try {
      await (await SharedPreferences.getInstance()).setStringList(PrefsCalendarios._claveOcultos, o.toList());
    } catch (_) {}
  }

  Future<void> usar(String? id) async {
    if (id == state.porDefecto) return;
    state = PrefsCalendarios(ocultos: state.ocultos, porDefecto: id);
    try {
      final p = await SharedPreferences.getInstance();
      id == null ? await p.remove(PrefsCalendarios._clavePorDefecto) : await p.setString(PrefsCalendarios._clavePorDefecto, id);
    } catch (_) {}
  }
}

final prefsCalendariosProvider = NotifierProvider<CalendariosElegidos, PrefsCalendarios>(CalendariosElegidos.new);
final calendariosOcultosProvider = Provider((ref) => ref.watch(prefsCalendariosProvider).ocultos);

