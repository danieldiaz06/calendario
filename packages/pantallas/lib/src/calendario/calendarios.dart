import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../papelera.dart';
import '../recordatorios/comun.dart' show pedirLista;

/// Crea un calendario y devuelve su id (o null si se cancela).
Future<String?> crearCalendario(BuildContext context, WidgetRef ref) async {
  final r = await pedirLista(context, calendario: true, color: 0);
  if (r == null) return null;
  return ref.read(eventosRepoProvider).crearCalendario(r.$1, r.$2);
}

/// Pide un enlace .ics y se suscribe. Devuelve el id del calendario (o null si se cancela).
Future<String?> suscribirseACalendario(BuildContext context) =>
    showDialog<String>(context: context, builder: (_) => const _DialogoSuscribir());

/// «hace 5 min», «hace 2 h», «ayer»…
String haceCuanto(DateTime utc) {
  final d = Tiempo.ahoraUtc().difference(utc);
  if (d.inMinutes < 1) return 'hace un momento';
  if (d.inMinutes < 60) return 'hace ${d.inMinutes} min';
  if (d.inHours < 24) return 'hace ${d.inHours} h';
  if (d.inDays == 1) return 'ayer';
  return 'hace ${d.inDays} días';
}

class _DialogoSuscribir extends ConsumerStatefulWidget {
  const _DialogoSuscribir();

  @override
  ConsumerState<_DialogoSuscribir> createState() => _DialogoSuscribirState();
}

class _DialogoSuscribirState extends ConsumerState<_DialogoSuscribir> {
  final _url = TextEditingController();
  final _nombre = TextEditingController();
  int _color = 5;
  bool _cargando = false;
  String? _error;

  @override
  void dispose() {
    _url.dispose();
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (_url.text.trim().isEmpty || _cargando) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final id = await ref.read(suscripcionesProvider.notifier).suscribir(_url.text, nombre: _nombre.text, color: _color);
      if (mounted) Navigator.of(context).pop(id);
    } on ErrorSuscripcion catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return AlertDialog(
      title: const Text('Suscribirse a un calendario'),
      content: SizedBox(
        width: 420,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            'Pega el enlace .ics del calendario (Canvas, Google, Outlook, iCloud…). '
            'Se actualiza solo cada hora y sus eventos no se editan aquí.',
            style: Tipo.secundario.copyWith(color: p.secundario),
          ),
          const SizedBox(height: Esp.x4),
          TextField(
            key: const ValueKey('url-suscripcion'),
            controller: _url,
            autofocus: true,
            enabled: !_cargando,
            keyboardType: TextInputType.url,
            decoration: const InputDecoration(hintText: 'https://… o webcal://…', prefixIcon: Icon(LucideIcons.link, size: 18)),
            onSubmitted: (_) => _enviar(),
          ),
          const SizedBox(height: Esp.x3),
          TextField(
            controller: _nombre,
            enabled: !_cargando,
            decoration: const InputDecoration(hintText: 'Nombre (opcional, p. ej. Campus)'),
            onSubmitted: (_) => _enviar(),
          ),
          const SizedBox(height: Esp.x4),
          SelectorColor(seleccionado: _color, onChanged: (i) => setState(() => _color = i)),
          if (_error != null) ...[
            const SizedBox(height: Esp.x3),
            Text(_error!, style: Tipo.secundario.copyWith(color: rojo)),
          ],
        ]),
      ),
      actions: [
        TextButton(onPressed: _cargando ? null : () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _cargando ? null : _enviar,
          child: _cargando
              ? SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: p.sobreAcento))
              : const Text('Suscribirse'),
        ),
      ],
    );
  }
}

Future<void> abrirCalendarios(BuildContext context) =>
    mostrarPanel<void>(context, ancho: 440, builder: (_) => const PanelCalendarios());

/// Lista de calendarios: mostrar u ocultar, crear, editar y eliminar (como en Apple).
class PanelCalendarios extends ConsumerWidget {
  const PanelCalendarios({super.key});

  Future<void> _editar(BuildContext context, WidgetRef ref, Calendar c) async {
    final r = await pedirLista(context, nombre: c.name, color: c.color, nueva: false, calendario: true);
    if (r != null) await ref.read(eventosRepoProvider).editarCalendario(c.id, r.$1, r.$2);
  }

  Future<void> _borrar(BuildContext context, WidgetRef ref, Calendar c) async {
    final repo = ref.read(eventosRepoProvider);
    if (ref.read(suscripcionesProvider).containsKey(c.id)) {
      final ok = await confirmar(context,
          titulo: 'Dejar de suscribirte a «${c.name}»',
          mensaje: 'Se quita el calendario y sus eventos. Puedes volver a suscribirte con el mismo enlace.',
          aceptar: 'Quitar');
      if (ok) await repo.borrarCalendario(c.id, sinPapelera: true);
      return;
    }
    final n = await repo.eventosDeCalendario(c.id);
    if (!context.mounted) return;
    final ok = await confirmar(context,
        titulo: 'Eliminar «${c.name}»',
        mensaje: n == 0
            ? 'El calendario no tiene eventos.'
            : 'Sus $n ${n == 1 ? 'evento irá' : 'eventos irán'} a Eliminados recientemente (se pueden recuperar 30 días).',
        aceptar: 'Eliminar');
    if (ok) await repo.borrarCalendario(c.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Paleta.de(context);
    final cals = ref.watch(calendariosProvider).value ?? const <Calendar>[];
    final suscritos = ref.watch(suscripcionesProvider);
    final ocultos = ref.watch(calendariosOcultosProvider);
    final prefs = ref.read(prefsCalendariosProvider.notifier);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(Esp.x5),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Expanded(child: Text('Calendarios', style: Tipo.seccion)),
          BotonIcono(icono: LucideIcons.x, ayuda: 'Cerrar', onPressed: () => Navigator.of(context).pop()),
        ]),
        const SizedBox(height: Esp.x2),
        if (cals.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Esp.x3),
            child: Text(
              'Crea calendarios para separar tus cosas (Universidad, Entrenos, Personal…). '
              'Cada uno tiene su color y puedes ocultarlo cuando no quieras verlo.',
              style: Tipo.texto.copyWith(color: p.secundario),
            ),
          ),
        for (final c in cals)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: tactil),
            child: Row(children: [
              Checkbox(
                key: ValueKey('ver-${c.id}'),
                value: !ocultos.contains(c.id),
                activeColor: colorElegible(c.color),
                side: BorderSide(color: colorElegible(c.color), width: 2),
                onChanged: (v) => prefs.mostrar(c.id, v ?? true),
              ),
              const SizedBox(width: Esp.x1),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: Tipo.texto.copyWith(color: p.texto)),
                  if (suscritos[c.id] case final s?)
                    Row(children: [
                      Icon(LucideIcons.link, size: 12, color: s.error != null ? rojo : p.secundario),
                      const SizedBox(width: Esp.x1),
                      Expanded(
                        child: Text(
                          s.error != null
                              ? 'No se pudo actualizar: ${s.error}'
                              : 'Suscrito${s.actualizada != null ? ' · actualizado ${haceCuanto(s.actualizada!)}' : ''}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Tipo.secundario.copyWith(color: s.error != null ? rojo : p.secundario, fontSize: 12),
                        ),
                      ),
                    ]),
                ]),
              ),
              if (suscritos.containsKey(c.id)) _BotonActualizar(id: c.id, nombre: c.name),
              BotonIcono(
                  icono: LucideIcons.pencil,
                  ayuda: 'Editar ${c.name}',
                  color: p.secundario,
                  onPressed: () => _editar(context, ref, c)),
              BotonIcono(
                  icono: LucideIcons.trash2,
                  ayuda: 'Eliminar ${c.name}',
                  color: p.secundario,
                  onPressed: () => _borrar(context, ref, c)),
            ]),
          ),
        const SizedBox(height: Esp.x2),
        const TituloSeccion('Incluidos'),
        for (final (id, nombre, color, ayuda) in [
          (idFestivos, 'Festivos', colorFestivos, 'España, Comunidad de Madrid y Madrid capital'),
          (idDiasImportantes, 'Días importantes', colorDiasImportantes, 'Día de la Madre, cambio de hora, Nochebuena…'),
        ])
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: tactil),
            child: Row(children: [
              Checkbox(
                key: ValueKey('ver-$id'),
                value: !ocultos.contains(id),
                activeColor: colorElegible(color),
                side: BorderSide(color: colorElegible(color), width: 2),
                onChanged: (v) => prefs.mostrar(id, v ?? true),
              ),
              const SizedBox(width: Esp.x1),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(nombre, style: Tipo.texto.copyWith(color: p.texto)),
                  Text(ayuda, style: Tipo.secundario.copyWith(color: p.secundario)),
                ]),
              ),
            ]),
          ),
        const SizedBox(height: Esp.x3),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => abrirEliminados(context),
            icon: const Icon(LucideIcons.trash2, size: 16),
            label: const Text('Eliminados recientemente'),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('nuevo-calendario'),
            onPressed: () => crearCalendario(context, ref),
            icon: const Icon(LucideIcons.plus, size: 16),
            label: const Text('Añadir calendario'),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('suscribirse'),
            onPressed: () => suscribirseACalendario(context),
            icon: const Icon(LucideIcons.link, size: 16),
            label: const Text('Suscribirse a un calendario…'),
          ),
        ),
        Padding(
            padding: const EdgeInsets.only(top: Esp.x2),
            child: Text('Lo que ocultas aquí solo se oculta en este dispositivo.',
                style: Tipo.secundario.copyWith(color: p.secundario)),
          ),
      ]),
    );
  }
}

/// Lee ahora el enlace de una suscripción (en vez de esperar a la siguiente hora).
class _BotonActualizar extends ConsumerStatefulWidget {
  const _BotonActualizar({required this.id, required this.nombre});
  final String id;
  final String nombre;

  @override
  ConsumerState<_BotonActualizar> createState() => _BotonActualizarState();
}

class _BotonActualizarState extends ConsumerState<_BotonActualizar> {
  bool _cargando = false;

  Future<void> _actualizar() async {
    setState(() => _cargando = true);
    String? error;
    try {
      await ref.read(suscripcionesProvider.notifier).actualizar(widget.id);
    } on ErrorSuscripcion catch (e) {
      error = e.mensaje;
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
    if (error != null && mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(error)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    if (_cargando) {
      return const SizedBox(
          width: tactil, height: tactil, child: Center(child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))));
    }
    return BotonIcono(
        icono: LucideIcons.refreshCw, ayuda: 'Actualizar ${widget.nombre}', color: p.secundario, onPressed: _actualizar);
  }
}
