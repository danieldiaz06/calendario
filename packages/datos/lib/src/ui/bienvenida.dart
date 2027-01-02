import 'package:diseno/diseno.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../nucleo.dart';
import '../servidor.dart';

/// Cómo montar el servidor propio (Supabase en su web o con Docker) y el conector de IA.
const guiaServidor = 'https://github.com/danieldiaz06/servidor/blob/main/docs/servidor-propio.md';

Future<void> abrirGuiaServidor() async {
  try {
    await launchUrl(Uri.parse(guiaServidor), mode: LaunchMode.externalApplication);
  } catch (_) {}
}

/// Primera vez que se abre la app: usarla sin más o sincronizar con un servidor propio.
class PantallaBienvenida extends ConsumerStatefulWidget {
  const PantallaBienvenida({super.key, required this.nombreApp, required this.icono, this.enServidor = false, this.onVolver});

  final String nombreApp;
  final IconData icono;

  /// Empieza en los datos del servidor («Cambiar de servidor»), con [onVolver] para dejarlo como estaba.
  final bool enServidor;
  final VoidCallback? onVolver;

  @override
  ConsumerState<PantallaBienvenida> createState() => _PantallaBienvenidaState();
}

class _PantallaBienvenidaState extends ConsumerState<PantallaBienvenida> {
  late bool _servidor = widget.enServidor;
  bool _ocupado = false;

  Future<void> _local() async {
    setState(() => _ocupado = true);
    await ref.read(nucleoProvider).usarLocal();
    if (mounted) setState(() => _ocupado = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Esp.x6),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Icon(widget.icono, size: 48, color: p.acento),
                const SizedBox(height: Esp.x4),
                Text(widget.nombreApp, textAlign: TextAlign.center, style: Tipo.titulo.copyWith(color: p.texto)),
                const SizedBox(height: Esp.x1),
                Text(_servidor ? 'Conecta tu servidor' : '¿Dónde quieres guardar tus datos?',
                    textAlign: TextAlign.center, style: Tipo.secundario.copyWith(color: p.secundario)),
                const SizedBox(height: Esp.x8),
                if (_servidor) ...[
                  FormularioServidor(alConectar: widget.onVolver),
                  const SizedBox(height: Esp.x2),
                  TextButton(
                    key: const ValueKey('volver'),
                    onPressed: widget.onVolver ?? () => setState(() => _servidor = false),
                    child: const Text('Volver'),
                  ),
                ] else ...[
                  FilledButton(
                    key: const ValueKey('usar-local'),
                    onPressed: _ocupado ? null : _local,
                    child: const Text('Usar en este dispositivo'),
                  ),
                  const SizedBox(height: Esp.x2),
                  Text('Sin cuenta y sin conexión. Podrás sincronizar más adelante.',
                      textAlign: TextAlign.center, style: Tipo.secundario.copyWith(color: p.secundario)),
                  const SizedBox(height: Esp.x6),
                  OutlinedButton(
                    key: const ValueKey('usar-servidor'),
                    onPressed: _ocupado ? null : () => setState(() => _servidor = true),
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                    child: const Text('Sincronizar con mi servidor'),
                  ),
                  const SizedBox(height: Esp.x2),
                  Text('Para usarla en varios dispositivos, con tu propio Supabase.',
                      textAlign: TextAlign.center, style: Tipo.secundario.copyWith(color: p.secundario)),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dirección y clave (o el código de otro dispositivo): se comprueban antes de guardarlas.
class FormularioServidor extends ConsumerStatefulWidget {
  const FormularioServidor({super.key, this.alConectar});

  final VoidCallback? alConectar;

  /// Las pruebas ponen otra para no usar la red.
  @visibleForTesting
  static Future<AccesosServidor> Function(Servidor s, List<String> tablas) comprobar = (s, t) => s.comprobar(t);

  @override
  ConsumerState<FormularioServidor> createState() => _FormularioServidorState();
}

class _FormularioServidorState extends ConsumerState<FormularioServidor> {
  final _url = TextEditingController();
  final _clave = TextEditingController();
  bool _ocupado = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _conectar() async {
    final n = ref.read(nucleoProvider);
    final alConectar = widget.alConectar;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final s = Servidor.leer(_url.text, _clave.text);
      final accesos = await FormularioServidor.comprobar(s, [for (final t in n.tablas) t.nombre]);
      if (!mounted) return;
      await n.conectar(s, accesos);
      alConectar?.call();
    } on ErrorServidor catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo conectar. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _pegar() async {
    final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text?.trim() ?? '';
    if (!mounted || t.isEmpty) return;
    (t.startsWith('sb_') || t.startsWith('eyJ') ? _clave : _url).text = t;
  }

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      TextField(
        key: const ValueKey('servidor-url'),
        controller: _url,
        keyboardType: TextInputType.url,
        autocorrect: false,
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(hintText: 'Dirección o código de otro dispositivo'),
      ),
      const SizedBox(height: Esp.x3),
      TextField(
        key: const ValueKey('servidor-clave'),
        controller: _clave,
        autocorrect: false,
        onSubmitted: (_) => _ocupado ? null : _conectar(),
        decoration: const InputDecoration(hintText: 'Clave pública (publishable)'),
      ),
      const SizedBox(height: Esp.x1),
      Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: _ocupado ? null : _pegar,
          icon: const Icon(LucideIcons.clipboardPaste, size: 16),
          label: const Text('Pegar'),
        ),
      ),
      const SizedBox(height: Esp.x1),
      FilledButton(
        key: const ValueKey('conectar-servidor'),
        onPressed: _ocupado ? null : _conectar,
        child: _ocupado
            ? SizedBox(
                width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.sobreAcento))
            : const Text('Conectar'),
      ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: Esp.x3),
          child: Text(_error!, textAlign: TextAlign.center, style: Tipo.secundario.copyWith(color: rojo)),
        ),
      const SizedBox(height: Esp.x2),
      TextButton.icon(
        onPressed: abrirGuiaServidor,
        icon: const Icon(LucideIcons.bookOpen, size: 16),
        label: const Text('Cómo crear mi servidor'),
      ),
    ]);
  }
}

Future<void> abrirSincronizacion(BuildContext context) =>
    mostrarPanel<void>(context, ancho: 420, builder: (_) => const PanelSincronizacion());

/// Dónde están los datos: conectar un servidor o, si ya lo hay, llevarlo a otro dispositivo o dejarlo.
class PanelSincronizacion extends ConsumerWidget {
  const PanelSincronizacion({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = ref.watch(nucleoProvider);
    final p = Paleta.de(context);
    final s = n.servidor;
    final nota = Tipo.secundario.copyWith(color: p.secundario);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Esp.x5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Expanded(child: Text('Sincronización', style: Tipo.seccion)),
          BotonIcono(icono: LucideIcons.x, ayuda: 'Cerrar', onPressed: () => Navigator.of(context).pop()),
        ]),
        const SizedBox(height: Esp.x2),
        if (s == null) ...[
          Text(
            'Ahora tus datos están solo en este dispositivo. Con tu propio servidor Supabase los tendrás en todos; '
            'lo que ya has creado se sube al entrar.',
            style: Tipo.texto.copyWith(color: p.secundario),
          ),
          const SizedBox(height: Esp.x4),
          FormularioServidor(alConectar: () {
            if (context.mounted) Navigator.of(context).pop();
          }),
        ] else ...[
          Text(Uri.parse(s.url).host, style: Tipo.texto.copyWith(color: p.texto, fontWeight: FontWeight.w600)),
          if (n.usuario?.email case final e?) Text(e, style: nota),
          const SizedBox(height: Esp.x4),
          FilledButton.icon(
            key: const ValueKey('copiar-codigo'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: s.codigo));
              if (!context.mounted) return;
              Navigator.of(context).pop();
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Código copiado')));
            },
            icon: const Icon(LucideIcons.copy, size: 16),
            label: const Text('Copiar código para otro dispositivo'),
          ),
          const SizedBox(height: Esp.x2),
          Text(
            'En el otro dispositivo elige «Sincronizar con mi servidor», pega el código y entra con tu cuenta.',
            style: nota,
          ),
          const SizedBox(height: Esp.x4),
          TextButton(
            key: const ValueKey('dejar-servidor'),
            onPressed: () async {
              final ok = await confirmar(context,
                  titulo: 'Dejar de sincronizar',
                  mensaje: 'Se cerrará la sesión y este dispositivo se quedará con una copia de tus datos. '
                      'Lo que hay en el servidor no se borra.',
                  aceptar: 'Dejar de sincronizar',
                  peligro: false);
              if (!ok || !context.mounted) return;
              Navigator.of(context).pop();
              await n.usarLocal();
            },
            child: const Text('Usar solo en este dispositivo'),
          ),
        ],
      ]),
    );
  }
}
