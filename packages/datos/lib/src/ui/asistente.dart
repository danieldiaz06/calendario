import 'package:diseno/diseno.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../logica/tiempo.dart';
import '../nucleo.dart';
import 'bienvenida.dart';

/// Un enlace activo para un asistente de IA.
class EnlaceIa {
  const EnlaceIa({required this.id, required this.nombre, required this.creado, this.usado});

  final String id;
  final String nombre;
  final DateTime creado;
  final DateTime? usado;
}

/// Operaciones sobre los enlaces (en la app van a Supabase; en las pruebas, a memoria).
class ServicioAsistente {
  const ServicioAsistente({required this.listar, required this.crear, required this.quitar});

  final Future<List<EnlaceIa>> Function() listar;

  /// Devuelve la URL completa del conector (contiene el token: solo se ve una vez).
  final Future<String> Function(String nombre) crear;
  final Future<void> Function(String id) quitar;

  factory ServicioAsistente.de(Nucleo n) {
    final c = n.cliente!;
    return ServicioAsistente(
      listar: () async {
        final filas = await c
            .from('ai_tokens')
            .select('id,name,created_at,last_used_at')
            .isFilter('revoked_at', null)
            .eq('alcance', 'ia')
            .order('created_at');
        return [
          for (final f in filas)
            EnlaceIa(
              id: f['id'] as String,
              nombre: f['name'] as String,
              creado: DateTime.parse(f['created_at'] as String),
              usado: f['last_used_at'] == null ? null : DateTime.parse(f['last_used_at'] as String),
            ),
        ];
      },
      crear: (nombre) async {
        final token = await c.rpc<String>('asistente_crear_enlace', params: {'p_nombre': nombre});
        return '${n.servidor!.url}/functions/v1/asistente/$token';
      },
      quitar: (id) => c.rpc<void>('asistente_revocar', params: {'p_id': id}),
    );
  }
}

Future<void> abrirAsistente(BuildContext context, ServicioAsistente servicio) =>
    mostrarPanel<void>(context, ancho: 520, builder: (_) => PanelAsistente(servicio: servicio));

/// Crear, copiar y desactivar los enlaces que dan acceso a la agenda a un asistente de IA.
class PanelAsistente extends StatefulWidget {
  const PanelAsistente({super.key, required this.servicio});

  final ServicioAsistente servicio;

  @override
  State<PanelAsistente> createState() => _PanelAsistenteState();
}

class _PanelAsistenteState extends State<PanelAsistente> {
  List<EnlaceIa>? _enlaces;
  String? _nuevo;
  String? _error;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final l = await widget.servicio.listar();
      if (mounted) setState(() => _enlaces = l);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudieron cargar los enlaces. Revisa la conexión.');
    }
  }

  Future<void> _crear() async {
    final nombre = await pedirTexto(context,
        titulo: 'Nombre del enlace', inicial: 'Claude', hint: 'Para qué asistente es', aceptar: 'Crear');
    if (nombre == null) return;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final url = await widget.servicio.crear(nombre);
      if (!mounted) return;
      setState(() => _nuevo = url);
      await _cargar();
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().contains('Máximo')
            ? 'Ya tienes 10 enlaces activos: quita alguno antes.'
            : 'No se pudo crear el enlace. Revisa la conexión.');
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _quitar(EnlaceIa e) async {
    final ok = await confirmar(context,
        titulo: 'Desactivar «${e.nombre}»',
        mensaje: 'El asistente que use este enlace dejará de tener acceso a tu agenda.',
        aceptar: 'Desactivar');
    if (!ok) return;
    try {
      await widget.servicio.quitar(e.id);
      await _cargar();
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo desactivar. Revisa la conexión.');
    }
  }

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: _nuevo!));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Enlace copiado')));
  }

  String _fecha(DateTime d) {
    final m = Tiempo.aMadrid(d);
    String dos(int x) => x.toString().padLeft(2, '0');
    return '${m.day}/${m.month}/${m.year} ${dos(m.hour)}:${dos(m.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final enlaces = _enlaces;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Esp.x5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Expanded(child: Text('Conectar una IA', style: Tipo.seccion)),
          BotonIcono(icono: LucideIcons.x, ayuda: 'Cerrar', onPressed: () => Navigator.of(context).pop()),
        ]),
        const SizedBox(height: Esp.x2),
        Text(
          'Crea un enlace para que tu asistente (Claude, ChatGPT u otro compatible con MCP) pueda ver y '
          'cambiar tus eventos, recordatorios y notas cuando se lo pidas.',
          style: Tipo.texto.copyWith(color: p.secundario),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: abrirGuiaServidor,
            icon: const Icon(LucideIcons.bookOpen, size: 16),
            label: const Text('Instalar antes el conector en mi servidor'),
          ),
        ),
        const SizedBox(height: Esp.x3),
        if (_nuevo != null) ...[
          Container(
            key: const ValueKey('enlace-nuevo'),
            padding: const EdgeInsets.all(Esp.x3),
            decoration: BoxDecoration(
              color: p.lateral,
              borderRadius: BorderRadius.circular(radio),
              border: Border.all(color: p.linea),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Tu enlace (cópialo ahora: no se vuelve a mostrar)',
                  style: Tipo.secundario.copyWith(fontWeight: FontWeight.w600, color: p.texto)),
              const SizedBox(height: Esp.x2),
              SelectableText(_nuevo!, style: Tipo.secundario.copyWith(color: p.texto, fontFamily: 'monospace')),
              const SizedBox(height: Esp.x3),
              FilledButton.icon(
                onPressed: _copiar,
                icon: const Icon(LucideIcons.copy, size: 16),
                label: const Text('Copiar enlace'),
              ),
              const SizedBox(height: Esp.x3),
              Text(
                'En Claude (claude.ai o la app del PC): Ajustes › Conectores › Añadir conector personalizado, pega el enlace y guarda. '
                'Se añade una sola vez y funciona también en Claude del iPhone. '
                'Desde ese momento puedes pedirle cosas como «apúntame el dentista el jueves a las 17:30».\n'
                'Quien tenga el enlace puede cambiar tu agenda: no lo compartas. Si se filtra, desactívalo aquí abajo.',
                style: Tipo.secundario.copyWith(color: p.secundario),
              ),
            ]),
          ),
          const SizedBox(height: Esp.x4),
        ],
        if (_error != null) ...[
          Text(_error!, style: Tipo.secundario.copyWith(color: rojo)),
          const SizedBox(height: Esp.x3),
        ],
        Row(children: [
          Expanded(child: Text('Enlaces activos', style: Tipo.texto.copyWith(fontWeight: FontWeight.w600))),
          TextButton.icon(
            key: const ValueKey('crear-enlace'),
            onPressed: _ocupado ? null : _crear,
            icon: const Icon(LucideIcons.plus, size: 16),
            label: const Text('Crear enlace'),
          ),
        ]),
        Divider(color: p.linea, height: Esp.x3),
        if (enlaces == null && _error == null)
          const Padding(padding: EdgeInsets.all(Esp.x4), child: Center(child: CircularProgressIndicator()))
        else if (enlaces != null && enlaces.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Esp.x3),
            child: Text('Ninguno todavía.', style: Tipo.secundario.copyWith(color: p.secundario)),
          )
        else
          for (final e in enlaces ?? const <EnlaceIa>[])
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(LucideIcons.bot, color: p.secundario),
              title: Text(e.nombre, style: Tipo.texto),
              subtitle: Text(
                'Creado el ${_fecha(e.creado)} · ${e.usado == null ? 'sin usar' : 'usado el ${_fecha(e.usado!)}'}',
                style: Tipo.secundario.copyWith(color: p.secundario),
              ),
              trailing: BotonIcono(
                icono: LucideIcons.trash2,
                ayuda: 'Desactivar',
                color: rojo,
                onPressed: () => _quitar(e),
              ),
            ),
      ]),
    );
  }
}

/// Crea el enlace del widget del iPhone (solo lectura; desactiva el anterior) y devuelve su URL.
Future<String> crearEnlaceWidget(Nucleo n) async {
  final token = await n.cliente!.rpc<String>('widget_crear_enlace');
  return '${n.servidor!.url}/functions/v1/asistente/$token';
}

Future<void> abrirWidgetIphone(BuildContext context, Future<String> Function() crear) =>
    mostrarPanel<void>(context, ancho: 520, builder: (_) => PanelWidgetIphone(crear: crear));

/// El widget pide sus datos por internet con este enlace, así funciona aunque la carpeta
/// compartida con la app (App Group) no esté activa en la instalación con Sideloadly.
class PanelWidgetIphone extends StatefulWidget {
  const PanelWidgetIphone({super.key, required this.crear});

  final Future<String> Function() crear;

  @override
  State<PanelWidgetIphone> createState() => _PanelWidgetIphoneState();
}

class _PanelWidgetIphoneState extends State<PanelWidgetIphone> {
  String? _enlace;
  String? _error;
  bool _ocupado = false;

  Future<void> _crear() async {
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final url = await widget.crear();
      await Clipboard.setData(ClipboardData(text: url));
      if (mounted) setState(() => _enlace = url);
    } catch (_) {
      if (mounted) setState(() => _error = 'No se pudo crear el enlace. Revisa la conexión.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _copiar() async {
    await Clipboard.setData(ClipboardData(text: _enlace!));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(content: Text('Enlace copiado')));
  }

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final paso = Tipo.texto.copyWith(color: p.texto);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Esp.x5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Expanded(child: Text('Widget del iPhone', style: Tipo.seccion)),
          BotonIcono(icono: LucideIcons.x, ayuda: 'Cerrar', onPressed: () => Navigator.of(context).pop()),
        ]),
        const SizedBox(height: Esp.x2),
        Text(
          'Para que el widget muestre tu agenda, dale este enlace una vez. Con él lee tus eventos y '
          'recordatorios por internet (solo puede verlos, no cambiarlos) y se actualiza solo.',
          style: Tipo.texto.copyWith(color: p.secundario),
        ),
        const SizedBox(height: Esp.x4),
        if (_enlace == null)
          FilledButton.icon(
            key: const ValueKey('crear-enlace-widget'),
            onPressed: _ocupado ? null : _crear,
            icon: const Icon(LucideIcons.link, size: 16),
            label: const Text('Crear y copiar el enlace'),
          )
        else ...[
          Container(
            key: const ValueKey('enlace-widget'),
            padding: const EdgeInsets.all(Esp.x3),
            decoration: BoxDecoration(
              color: p.lateral,
              borderRadius: BorderRadius.circular(radio),
              border: Border.all(color: p.linea),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Enlace copiado. Ahora:', style: paso.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: Esp.x2),
              Text('1. Ve a la pantalla de inicio y mantén pulsado el widget de Agenda.', style: paso),
              Text('2. Toca «Editar widget».', style: paso),
              Text('3. Toca «Enlace», pega y sal.', style: paso),
              const SizedBox(height: Esp.x3),
              TextButton.icon(
                onPressed: _copiar,
                icon: const Icon(LucideIcons.copy, size: 16),
                label: const Text('Copiar otra vez'),
              ),
              Text(
                'Si creas otro enlace, el anterior deja de funcionar.',
                style: Tipo.secundario.copyWith(color: p.secundario),
              ),
            ]),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: Esp.x3),
          Text(_error!, style: Tipo.secundario.copyWith(color: rojo)),
        ],
      ]),
    );
  }
}
