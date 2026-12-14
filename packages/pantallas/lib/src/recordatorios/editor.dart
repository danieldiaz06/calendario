import 'package:datos/datos.dart';
import 'package:diseno/diseno.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../repeticion_ui.dart';
import 'comun.dart';
import 'fila.dart';

/// Abre el panel de detalle de un recordatorio.
Future<void> abrirEditor(BuildContext context, WidgetRef ref, String id) async {
  final r = await ref.read(recordatoriosRepoProvider).obtener(id);
  if (r == null || !context.mounted) return;
  await mostrarPanel<void>(context, builder: (_) => EditorRecordatorio(inicial: r));
}

class EditorRecordatorio extends ConsumerStatefulWidget {
  const EditorRecordatorio({super.key, required this.inicial});
  final Reminder inicial;

  @override
  ConsumerState<EditorRecordatorio> createState() => _EditorRecordatorioState();
}

class _EditorRecordatorioState extends ConsumerState<EditorRecordatorio> {
  late final RepoRecordatorios _repo;
  late final TextEditingController _titulo;
  late final TextEditingController _notas;
  final _subtarea = TextEditingController();
  final _focoSubtarea = FocusNode();
  late String? _lista;
  late Fecha? _fecha;
  late TimeOfDay? _hora;
  late Repeticion _rep;
  late int _prio;
  late bool _alarma;
  bool _borrado = false;

  Reminder get r => widget.inicial;

  @override
  void initState() {
    super.initState();
    _repo = ref.read(recordatoriosRepoProvider);
    _titulo = TextEditingController(text: r.title);
    _notas = TextEditingController(text: r.notes);
    _lista = r.listId;
    _fecha = r.fecha;
    if (r.dueAt != null) {
      final m = Tiempo.aMadrid(r.dueAt!);
      _hora = TimeOfDay(hour: m.hour, minute: m.minute);
    } else {
      _hora = null;
    }
    _rep = r.repeticion;
    _prio = r.priority;
    _alarma = r.alarm;
  }

  bool get _cambiado {
    final horaOriginal = r.dueAt == null ? null : Tiempo.aMadrid(r.dueAt!);
    return _titulo.text.trim() != r.title ||
        _notas.text != r.notes ||
        _lista != r.listId ||
        _fecha != r.fecha ||
        _hora?.hour != horaOriginal?.hour ||
        _hora?.minute != horaOriginal?.minute ||
        _rep != r.repeticion ||
        _prio != r.priority ||
        (_hora != null && _alarma) != r.alarm;
  }

  /// Guarda al cerrar el panel (cualquier forma de cerrarlo).
  @override
  void dispose() {
    if (!_borrado && _cambiado) {
      final t = _titulo.text.trim();
      _repo.editar(
        r.id,
        titulo: t.isEmpty ? r.title : t,
        notas: _notas.text,
        lista: _lista,
        fecha: _fecha,
        hora: _fecha == null ? null : _hora?.hour,
        minuto: _fecha == null ? null : _hora?.minute,
        repeticion: _fecha == null ? Repeticion.ninguna : _rep,
        prioridad: _prio,
        alarma: _fecha != null && _hora != null && _alarma,
      );
    }
    _titulo.dispose();
    _notas.dispose();
    _subtarea.dispose();
    _focoSubtarea.dispose();
    super.dispose();
  }

  Future<void> _elegirFecha() async {
    final f = _fecha ?? Tiempo.hoy();
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(f.anio, f.mes, f.dia),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Fecha',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
    );
    if (d != null) setState(() => _fecha = Fecha(d.year, d.month, d.day));
  }

  Future<void> _elegirHora() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _hora ?? const TimeOfDay(hour: 9, minute: 0),
      helpText: 'Hora',
      cancelText: 'Cancelar',
      confirmText: 'Aceptar',
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true), child: child!),
    );
    if (t != null) setState(() => _hora = t);
  }

  Future<void> _anadirSubtarea() async {
    final t = _subtarea.text.trim();
    if (t.isEmpty) return;
    await _repo.crear(titulo: t, lista: _lista, padre: r.id);
    _subtarea.clear();
    _focoSubtarea.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    final listas = ref.watch(listasProvider).value ?? const <ReminderList>[];
    final todos = ref.watch(recordatoriosProvider).value ?? const <Reminder>[];
    final hijos = todos.where((x) => x.parentId == r.id).toList();
    final listaValida = listas.any((l) => l.id == _lista) ? _lista : null;

    Widget fila(IconData icono, String texto, Widget control) => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: tactil),
          child: Row(children: [
            Icon(icono, size: 20, color: p.secundario),
            const SizedBox(width: Esp.x3),
            Expanded(child: Text(texto, style: Tipo.texto.copyWith(color: p.texto))),
            control,
          ]),
        );

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Esp.x5, Esp.x4, Esp.x5, Esp.x2),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: _titulo,
              autofocus: r.title.isEmpty,
              style: Tipo.seccion.copyWith(color: p.texto),
              maxLines: null,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                hintText: 'Título',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(height: Esp.x2),
            TextField(
              controller: _notas,
              minLines: 2,
              maxLines: 6,
              style: Tipo.texto.copyWith(color: p.texto),
              decoration: const InputDecoration(hintText: 'Notas'),
            ),
            const SizedBox(height: Esp.x3),
            fila(
              LucideIcons.list,
              'Lista',
              DropdownButton<String?>(
                value: listaValida,
                underline: const SizedBox.shrink(),
                borderRadius: BorderRadius.circular(radio),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Sin lista')),
                  for (final l in listas)
                    DropdownMenuItem(
                      value: l.id,
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(color: colorElegible(l.color), shape: BoxShape.circle)),
                        const SizedBox(width: Esp.x2),
                        Text(l.name),
                      ]),
                    ),
                ],
                onChanged: (v) => setState(() => _lista = v),
              ),
            ),
            Divider(color: p.linea),
            fila(
              LucideIcons.calendar,
              'Fecha',
              Row(mainAxisSize: MainAxisSize.min, children: [
                if (_fecha != null) TextButton(onPressed: _elegirFecha, child: Text(fechaCorta(_fecha!))),
                Switch(
                  value: _fecha != null,
                  onChanged: (v) => setState(() {
                    _fecha = v ? Tiempo.hoy() : null;
                    if (!v) {
                      _hora = null;
                      _rep = Repeticion.ninguna;
                    }
                  }),
                ),
              ]),
            ),
            if (_fecha != null) ...[
              fila(
                LucideIcons.clock,
                'Hora',
                Row(mainAxisSize: MainAxisSize.min, children: [
                  if (_hora != null)
                    TextButton(
                        onPressed: _elegirHora,
                        child: Text('${dosDigitos(_hora!.hour)}:${dosDigitos(_hora!.minute)}')),
                  Switch(
                    value: _hora != null,
                    onChanged: (v) {
                      if (v) {
                        _elegirHora();
                      } else {
                        setState(() => _hora = null);
                      }
                    },
                  ),
                ]),
              ),
              fila(
                LucideIcons.repeat,
                'Repetir',
                SelectorRepeticion(valor: _rep, inicio: _fecha, onChanged: (v) => setState(() => _rep = v)),
              ),
              if (_hora != null) ...[
                fila(
                  LucideIcons.alarmClock,
                  'Sonar como alarma',
                  Switch(value: _alarma, onChanged: (v) => setState(() => _alarma = v)),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 32, bottom: Esp.x1),
                  child: Text(
                      _alarma
                          ? 'Sonará como una alarma del reloj, aunque el iPhone esté en silencio.'
                          : 'Recibirás un aviso a esa hora.',
                      style: Tipo.secundario.copyWith(color: p.secundario)),
                ),
              ],
            ],
            Divider(color: p.linea),
            fila(LucideIcons.flag, 'Prioridad', const SizedBox.shrink()),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<int>(
                showSelectedIcon: false,
                style: const ButtonStyle(
                    padding: WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Esp.x1))),
                segments: [
                  for (var i = 0; i < nombresPrioridad.length; i++)
                    ButtonSegment(
                        value: i,
                        label: Text(nombresPrioridad[i], maxLines: 1, softWrap: false, overflow: TextOverflow.fade)),
                ],
                selected: {_prio},
                onSelectionChanged: (s) => setState(() => _prio = s.first),
              ),
            ),
            if (r.parentId == null) ...[
              const SizedBox(height: Esp.x3),
              Divider(color: p.linea),
              fila(LucideIcons.listChecks, 'Subtareas', const SizedBox.shrink()),
              for (final h in hijos)
                Row(children: [
                  Casilla(
                    hecho: h.completado,
                    color: p.acento,
                    tamano: 18,
                    onChanged: (v) => _repo.completar(h.id, v),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () async {
                        final t = await pedirTexto(context, titulo: 'Renombrar subtarea', inicial: h.title);
                        if (t != null) await _repo.renombrar(h.id, t);
                      },
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: tactil),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(h.title,
                              style: Tipo.texto.copyWith(color: h.completado ? p.secundario : p.texto)),
                        ),
                      ),
                    ),
                  ),
                  BotonIcono(
                    icono: LucideIcons.x,
                    ayuda: 'Eliminar subtarea',
                    color: p.secundario,
                    onPressed: () => _repo.borrar(h.id),
                  ),
                ]),
              Row(children: [
                const SizedBox(width: tactil, child: Icon(LucideIcons.plus, size: 18)),
                Expanded(
                  child: TextField(
                    controller: _subtarea,
                    focusNode: _focoSubtarea,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) => _anadirSubtarea(),
                    decoration: const InputDecoration(hintText: 'Añadir subtarea'),
                  ),
                ),
              ]),
            ],
          ]),
        ),
      ),
      Container(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: p.linea))),
        padding: const EdgeInsets.symmetric(horizontal: Esp.x3, vertical: Esp.x2),
        child: SafeArea(
          top: false,
          child: Row(children: [
            TextButton.icon(
              style: TextButton.styleFrom(foregroundColor: rojo),
              icon: const Icon(LucideIcons.trash2, size: 18),
              label: const Text('Eliminar'),
              onPressed: () async {
                final nav = Navigator.of(context);
                _borrado = true;
                await _repo.borrar(r.id);
                nav.pop();
              },
            ),
            const Spacer(),
            FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Hecho')),
          ]),
        ),
      ),
    ]);
  }
}
