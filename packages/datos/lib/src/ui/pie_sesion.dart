import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../actualizador.dart';
import '../nucleo.dart';
import '../sync/motor_sync.dart';
import 'asistente.dart';
import 'bienvenida.dart';

/// La primera vez pregunta dónde guardar los datos; con servidor pide entrar; si no, enseña la app. Sincroniza al volver a primer plano.
class PuertaSesion extends ConsumerStatefulWidget {
  const PuertaSesion({super.key, required this.nombreApp, required this.icono, required this.child});

  final String nombreApp;
  final IconData icono;
  final Widget child;

  @override
  ConsumerState<PuertaSesion> createState() => _PuertaSesionState();
}

class _PuertaSesionState extends ConsumerState<PuertaSesion> {
  late final AppLifecycleListener _ciclo;
  bool _cambiando = false;
  String? _preguntado;

  @override
  void initState() {
    super.initState();
    _ciclo = AppLifecycleListener(onResume: () => ref.read(nucleoProvider).sincronizarAhora());
  }

  @override
  void dispose() {
    _ciclo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = ref.watch(nucleoProvider);
    final servidor = n.servidor;
    if (!n.listo && servidor != null && _preguntado != servidor.url) {
      _preguntado = servidor.url;
      WidgetsBinding.instance.addPostFrameCallback((_) => n.refrescarAccesos());
    }
    return AnimatedSwitcher(
      duration: duracion,
      switchInCurve: curva,
      child: n.listo
          ? KeyedSubtree(key: const ValueKey('app'), child: widget.child)
          // Estas pantallas van fuera del navegador: su propio Overlay permite seleccionar y pegar texto.
          : Overlay.wrap(
              key: const ValueKey('acceso'),
              child: n.sinElegir || servidor == null || _cambiando
                  ? PantallaBienvenida(
                      key: ValueKey('bienvenida-$_cambiando'),
                      nombreApp: widget.nombreApp,
                      icono: widget.icono,
                      enServidor: _cambiando,
                      onVolver: _cambiando ? () => setState(() => _cambiando = false) : null,
                    )
                  : PantallaAcceso(
                      key: ValueKey('acceso-${servidor.url}'),
                      nombreApp: widget.nombreApp,
                      icono: widget.icono,
                      onEntrar: n.entrar,
                      onCrearCuenta: n.accesos.registro ? n.crearCuenta : null,
                      onGoogle: n.accesos.google ? n.entrarConGoogle : null,
                      servidor: Uri.parse(servidor.url).host,
                      onCambiarServidor: () => setState(() => _cambiando = true),
                      onSinCuenta: n.usarLocal,
                    ),
            ),
    );
  }
}

/// Pie de la barra lateral: estado de sincronización y cuenta.
class PieSesion extends ConsumerWidget {
  const PieSesion({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(nucleoProvider);
    final p = Paleta.de(context);
    final (IconData icono, String texto, Color color) = switch (n.modoLocal ? null : n.estado) {
      null => (LucideIcons.hardDrive, 'Solo en este dispositivo', p.secundario),
      EstadoSync.sinCuenta => (LucideIcons.cloudOff, 'Sin sesión', p.secundario),
      EstadoSync.sincronizando => (LucideIcons.refreshCw, 'Sincronizando…', p.secundario),
      EstadoSync.alDia => (LucideIcons.cloudCheck, 'Sincronizado', p.secundario),
      EstadoSync.pendiente => (LucideIcons.cloudUpload, 'Cambios por subir', p.secundario),
      EstadoSync.sinConexion => (LucideIcons.cloudOff, 'Sin conexión · guardado aquí', p.secundario),
      EstadoSync.error => (LucideIcons.triangleAlert, 'Error al sincronizar', rojo),
    };
    return Container(
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.linea))),
      padding: const EdgeInsets.symmetric(horizontal: Esp.x2, vertical: Esp.x1),
      child: SafeArea(
        top: false,
        right: false,
        child: Row(children: [
          const SizedBox(width: Esp.x2),
          Icon(icono, size: 16, color: color),
          const SizedBox(width: Esp.x2),
          Expanded(
            child: Tooltip(
              message: n.motor?.ultimoError ?? (n.usuario?.email ?? texto),
              child: InkWell(
                key: const ValueKey('sincronizacion'),
                onTap: () => abrirSincronizacion(context),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Esp.x2),
                  child: Text(texto,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.secundario.copyWith(color: color)),
                ),
              ),
            ),
          ),
          ListenableBuilder(
            listenable: Actualizador.instancia,
            builder: (context, _) => Actualizador.instancia.lista
                ? BotonIcono(
                    key: const ValueKey('actualizar'),
                    icono: LucideIcons.circleArrowUp,
                    ayuda: 'Versión nueva lista: reiniciar y actualizar',
                    onPressed: Actualizador.instancia.reiniciar,
                  )
                : const SizedBox.shrink(),
          ),
          if (n.modoLocal)
            BotonIcono(
              key: const ValueKey('conectar-sincronizacion'),
              icono: LucideIcons.cloudUpload,
              ayuda: 'Sincronizar con mi servidor',
              color: p.secundario,
              onPressed: () => abrirSincronizacion(context),
            ),
          if (!n.modoLocal && n.usuario != null) ...[
            if (Theme.of(context).platform == TargetPlatform.iOS)
              BotonIcono(
                key: const ValueKey('widget-iphone'),
                icono: LucideIcons.layoutGrid,
                ayuda: 'Widget del iPhone',
                color: p.secundario,
                onPressed: () => abrirWidgetIphone(context, () => crearEnlaceWidget(n)),
              ),
            BotonIcono(
              key: const ValueKey('conectar-ia'),
              icono: LucideIcons.bot,
              ayuda: 'Conectar una IA',
              color: p.secundario,
              onPressed: () => abrirAsistente(context, ServicioAsistente.de(n)),
            ),
            BotonIcono(
              icono: LucideIcons.refreshCw,
              ayuda: 'Sincronizar ahora',
              color: p.secundario,
              onPressed: n.sincronizarAhora,
            ),
            BotonIcono(
              icono: LucideIcons.logOut,
              ayuda: 'Cerrar sesión (${n.usuario!.email ?? ''})',
              color: p.secundario,
              onPressed: () async {
                final ok = await confirmar(context,
                    titulo: 'Cerrar sesión',
                    mensaje: 'Se cerrará la sesión de ${n.usuario!.email}. '
                        'Los datos siguen guardados en tu cuenta.',
                    aceptar: 'Cerrar sesión',
                    peligro: false);
                if (ok) await n.salir();
              },
            ),
          ],
        ]),
      ),
    );
  }
}
