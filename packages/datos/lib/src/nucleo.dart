import 'dart:async';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'avisos.dart';
import 'db/base_datos.dart';
import 'logica/tiempo.dart';
import 'repos/repositorios.dart';
import 'sync/esquema.dart';
import 'sync/motor_sync.dart';
import 'sync/remoto_supabase.dart';

/// Configuración inyectada con --dart-define (desde los secrets de GitHub).
abstract final class Config {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static bool get conServidor => supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;
}

/// Punto de entrada a datos, sesión y sincronización de una app.
class Nucleo extends ChangeNotifier {
  Nucleo._(this.db, this.tablas, this.cliente, this.avisos) {
    notas = RepoNotas(db, alCambiar: _cambioLocal);
    // Los avisos de recordatorios solo los programa la app Recordatorios (evita duplicados).
    recordatorios = RepoRecordatorios(db,
        alCambiar: _cambioLocal, avisos: tablas.contains(especEvents) ? null : avisos);
    eventos = RepoEventos(db, alCambiar: _cambioLocal, avisos: avisos);
  }

  /// Constructor para tests y capturas (sin servidor).
  @visibleForTesting
  factory Nucleo.local(BaseDatos db, List<EspecTabla> tablas) => Nucleo._(db, tablas, null, null);

  final BaseDatos db;
  final List<EspecTabla> tablas;
  final SupabaseClient? cliente;
  final Avisos? avisos;

  late final RepoNotas notas;
  late final RepoRecordatorios recordatorios;
  late final RepoEventos eventos;

  MotorSync? motor;
  RemotoSupabase? _remoto;
  StreamSubscription<AuthState>? _subAuth;
  StreamSubscription<EstadoSync>? _subEstado;

  EstadoSync _estado = EstadoSync.sinCuenta;
  EstadoSync get estado => _estado;

  bool get modoLocal => cliente == null;
  User? get usuario => cliente?.auth.currentUser;

  /// La app puede usarse: hay sesión o no hay servidor configurado.
  bool get listo => modoLocal || usuario != null;

  static Future<Nucleo> abrir({required String nombre, required List<EspecTabla> tablas}) async {
    Tiempo.iniciar();
    final db = BaseDatos(driftDatabase(name: nombre));
    SupabaseClient? cliente;
    if (Config.conServidor) {
      await Supabase.initialize(url: Config.supabaseUrl, publishableKey: Config.supabaseKey);
      cliente = Supabase.instance.client;
    }
    final avisos = Avisos();
    try {
      await avisos.iniciar(nombre);
    } catch (e) {
      debugPrint('Avisos no disponibles: $e');
    }
    final n = Nucleo._(db, tablas, cliente, avisos);
    await n._arrancar();
    return n;
  }

  Future<void> _arrancar() async {
    if (tablas.contains(especNotes)) await notas.purgarPapelera();
    final c = cliente;
    if (c != null) {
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
    await _reprogramarAvisos();
  }

  Future<void> _conSesion(User u) async {
    if (motor != null) return;
    // Si entra otro usuario, se vacían los datos locales del anterior.
    final previo = await db
        .customSelect("SELECT cursor FROM sync_state WHERE tabla = '__usuario'")
        .getSingleOrNull();
    final idPrevio = previo?.read<String?>('cursor');
    if (idPrevio != null && idPrevio != u.id) await db.vaciar();
    await db.customStatement(
      "INSERT INTO sync_state (tabla, cursor) VALUES ('__usuario', ?) "
      'ON CONFLICT(tabla) DO UPDATE SET cursor = excluded.cursor',
      [u.id],
    );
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

  Future<void> _reprogramarAvisos() async {
    try {
      if (tablas.contains(especReminders)) {
        await recordatorios.reprogramarTodo();
      }
      if (tablas.contains(especEvents)) await eventos.reprogramarTodo();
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

  /// Cierra sesión. Si hay cambios sin subir, se conservan hasta la próxima sesión del mismo usuario.
  Future<void> salir() async {
    await motor?.sincronizar();
    await cliente?.auth.signOut();
  }

  Future<int> pendientes() async => (await motor?.pendientes()) ?? 0;

  String _traducir(AuthException e) {
    final m = e.message.toLowerCase();
    if (m.contains('invalid login')) return 'Email o contraseña incorrectos.';
    if (m.contains('not confirmed')) return 'Confirma tu email antes de entrar (revisa tu correo).';
    if (m.contains('already registered')) return 'Ya existe una cuenta con ese email.';
    if (m.contains('password')) return 'La contraseña no es válida (mínimo 6 caracteres).';
    if (m.contains('rate limit')) return 'Demasiados intentos. Espera unos minutos.';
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
final eventosProvider = StreamProvider((ref) => ref.watch(eventosRepoProvider).todos());
final carpetasProvider = StreamProvider((ref) => ref.watch(notasRepoProvider).carpetas());

/// Hora actual que se refresca cada minuto (para "vencido", línea de ahora...).
final relojProvider = StreamProvider<DateTime>((ref) async* {
  yield Tiempo.ahoraUtc();
  yield* Stream.periodic(const Duration(minutes: 1), (_) => Tiempo.ahoraUtc());
});

/// Para usar el tipo `Value` de drift sin importarlo en las apps.
typedef Valor<T> = Value<T>;
