import 'package:material_ui/material_ui.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'tema.dart';

/// Pide un texto (nombre de carpeta, lista...). Devuelve null si se cancela.
Future<String?> pedirTexto(
  BuildContext context, {
  required String titulo,
  String inicial = '',
  String hint = '',
  String aceptar = 'Guardar',
}) {
  final c = TextEditingController(text: inicial);
  return showDialog<String>(
    context: context,
    builder: (context) {
      void enviar() {
        final t = c.text.trim();
        if (t.isNotEmpty) Navigator.of(context).pop(t);
      }

      return AlertDialog(
        title: Text(titulo),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: c,
            autofocus: true,
            decoration: InputDecoration(hintText: hint),
            onSubmitted: (_) => enviar(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
          FilledButton(onPressed: enviar, child: Text(aceptar)),
        ],
      );
    },
  );
}

Future<bool> confirmar(
  BuildContext context, {
  required String titulo,
  String? mensaje,
  String aceptar = 'Eliminar',
  bool peligro = true,
}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(titulo),
      content: mensaje == null ? null : Text(mensaje),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
        FilledButton(
          style: peligro ? FilledButton.styleFrom(backgroundColor: rojo) : null,
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(aceptar),
        ),
      ],
    ),
  );
  return r ?? false;
}

/// Fila de muestras de color seleccionables.
class SelectorColor extends StatelessWidget {
  const SelectorColor({super.key, required this.seleccionado, required this.onChanged});

  final int seleccionado;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = Paleta.de(context);
    return Wrap(
      spacing: Esp.x1,
      runSpacing: Esp.x1,
      children: [
        for (var i = 0; i < coloresElegibles.length; i++)
          Semantics(
            label: 'Color ${i + 1}',
            selected: i == seleccionado,
            button: true,
            child: InkResponse(
              onTap: () => onChanged(i),
              radius: 22,
              child: SizedBox(
                width: tactil,
                height: tactil,
                child: Center(
                  child: AnimatedContainer(
                    duration: duracion,
                    curve: curva,
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: coloresElegibles[i],
                      shape: BoxShape.circle,
                      border: Border.all(
                          color: i == seleccionado ? p.texto : Colors.transparent, width: 2),
                    ),
                    child: i == seleccionado
                        ? const Icon(LucideIcons.check, size: 14, color: Colors.white)
                        : null,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Ventana emergente adaptable: hoja inferior en móvil, diálogo en escritorio.
Future<T?> mostrarPanel<T>(BuildContext context, {required WidgetBuilder builder, double ancho = 480}) {
  final w = MediaQuery.sizeOf(context).width;
  if (w < 600) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: builder(context),
      ),
    );
  }
  return showDialog<T>(
    context: context,
    builder: (context) => Dialog(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: ancho, maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: builder(context),
      ),
    ),
  );
}

/// Pantalla de acceso con email y contraseña. Permite crear la cuenta.
class PantallaAcceso extends StatefulWidget {
  const PantallaAcceso({
    super.key,
    required this.nombreApp,
    required this.icono,
    required this.onEntrar,
    required this.onCrearCuenta,
    this.onGoogle,
    this.servidor,
    this.onCambiarServidor,
    this.onSinCuenta,
  });

  final String nombreApp;
  final IconData icono;

  /// Devuelven un mensaje de error o null si todo fue bien.
  final Future<String?> Function(String email, String clave) onEntrar;

  /// null si el servidor no admite cuentas nuevas.
  final Future<String?> Function(String email, String clave)? onCrearCuenta;

  /// Acceso con Google (null si el servidor no lo tiene activado).
  final Future<String?> Function()? onGoogle;

  /// Servidor en el que se entra, para no escribir la contraseña en otro sin darse cuenta.
  final String? servidor;
  final VoidCallback? onCambiarServidor;
  final VoidCallback? onSinCuenta;

  @override
  State<PantallaAcceso> createState() => _PantallaAccesoState();
}

class _PantallaAccesoState extends State<PantallaAcceso> {
  final _email = TextEditingController();
  final _clave = TextEditingController();
  bool _crear = false;
  bool _ocupado = false;
  String? _mensaje;
  bool _mensajeEsError = true;

  Future<void> _enviar() async {
    final email = _email.text.trim();
    final clave = _clave.text;
    if (!email.contains('@') || clave.length < 6) {
      setState(() {
        _mensaje = 'Escribe un email válido y una contraseña de al menos 6 caracteres.';
        _mensajeEsError = true;
      });
      return;
    }
    setState(() {
      _ocupado = true;
      _mensaje = null;
    });
    final r = _crear && widget.onCrearCuenta != null ? await widget.onCrearCuenta!(email, clave) : await widget.onEntrar(email, clave);
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _mensaje = r;
      _mensajeEsError = r != null && !r.startsWith('✓');
      if (r != null && r.startsWith('✓')) {
        _mensaje = r.substring(1).trim();
        _crear = false;
      }
    });
  }

  Future<void> _google() async {
    setState(() {
      _ocupado = true;
      _mensaje = null;
    });
    final r = await widget.onGoogle!();
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _mensaje = r;
      _mensajeEsError = true;
    });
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
              child: AutofillGroup(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Icon(widget.icono, size: 48, color: p.acento),
                  const SizedBox(height: Esp.x4),
                  Text(widget.nombreApp, textAlign: TextAlign.center, style: Tipo.titulo.copyWith(color: p.texto)),
                  const SizedBox(height: Esp.x1),
                  Text(_crear ? 'Crea tu cuenta' : 'Inicia sesión para sincronizar',
                      textAlign: TextAlign.center, style: Tipo.secundario.copyWith(color: p.secundario)),
                  const SizedBox(height: Esp.x8),
                  if (widget.onGoogle != null) ...[
                    OutlinedButton.icon(
                      key: const ValueKey('google'),
                      onPressed: _ocupado ? null : _google,
                      icon: const Icon(LucideIcons.logIn, size: 18),
                      label: const Text('Continuar con Google'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                    ),
                    const SizedBox(height: Esp.x4),
                    Row(children: [
                      Expanded(child: Divider(color: p.linea)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Esp.x3),
                        child: Text('o con email', style: Tipo.secundario.copyWith(color: p.secundario)),
                      ),
                      Expanded(child: Divider(color: p.linea)),
                    ]),
                    const SizedBox(height: Esp.x4),
                  ],
                  TextField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    textInputAction: TextInputAction.next,
                    decoration: const InputDecoration(hintText: 'Email'),
                  ),
                  const SizedBox(height: Esp.x3),
                  TextField(
                    controller: _clave,
                    obscureText: true,
                    autofillHints: [_crear ? AutofillHints.newPassword : AutofillHints.password],
                    onSubmitted: (_) => _enviar(),
                    decoration: const InputDecoration(hintText: 'Contraseña'),
                  ),
                  const SizedBox(height: Esp.x4),
                  FilledButton(
                    onPressed: _ocupado ? null : _enviar,
                    child: _ocupado
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: p.sobreAcento))
                        : Text(_crear ? 'Crear cuenta' : 'Entrar'),
                  ),
                  const SizedBox(height: Esp.x2),
                  if (_crear || widget.onCrearCuenta != null)
                    TextButton(
                      onPressed: _ocupado
                          ? null
                          : () => setState(() {
                                _crear = !_crear;
                                _mensaje = null;
                              }),
                      child: Text(_crear ? 'Ya tengo cuenta' : 'Crear una cuenta'),
                    ),
                  AnimatedSize(
                    duration: duracion,
                    curve: curva,
                    child: _mensaje == null
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: Esp.x3),
                            child: Text(_mensaje!,
                                textAlign: TextAlign.center,
                                style: Tipo.secundario.copyWith(
                                    color: _mensajeEsError ? rojo : p.secundario)),
                          ),
                  ),
                  if (widget.servidor != null) ...[
                    const SizedBox(height: Esp.x4),
                    Divider(color: p.linea),
                    const SizedBox(height: Esp.x2),
                    Text('Servidor: ${widget.servidor}',
                        textAlign: TextAlign.center, style: Tipo.secundario.copyWith(color: p.secundario)),
                    Wrap(alignment: WrapAlignment.center, children: [
                      TextButton(
                        key: const ValueKey('cambiar-servidor'),
                        onPressed: _ocupado ? null : widget.onCambiarServidor,
                        child: const Text('Cambiar'),
                      ),
                      TextButton(
                        key: const ValueKey('sin-cuenta'),
                        onPressed: _ocupado ? null : widget.onSinCuenta,
                        child: const Text('Usar sin cuenta'),
                      ),
                    ]),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
