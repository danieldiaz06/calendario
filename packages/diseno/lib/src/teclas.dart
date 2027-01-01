import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Suelta las teclas Ctrl, Alt, Mayús y Windows cuando la ventana pierde o recupera el foco.
///
/// Con Alt+Tab, Win+Mayús+S, etc. la tecla se suelta fuera de la ventana y Flutter la cree
/// pulsada: desde entonces algunas letras se tomaban por atajos y no se escribían.
class SoltarTeclas extends StatefulWidget {
  const SoltarTeclas({super.key, required this.child});

  final Widget child;

  static final _modificadoras = {
    PhysicalKeyboardKey.controlLeft,
    PhysicalKeyboardKey.controlRight,
    PhysicalKeyboardKey.altLeft,
    PhysicalKeyboardKey.altRight,
    PhysicalKeyboardKey.shiftLeft,
    PhysicalKeyboardKey.shiftRight,
    PhysicalKeyboardKey.metaLeft,
    PhysicalKeyboardKey.metaRight,
  };

  static void soltar() {
    final teclado = HardwareKeyboard.instance;
    for (final fisica in teclado.physicalKeysPressed.intersection(_modificadoras)) {
      final logica = teclado.lookUpLayout(fisica);
      if (logica == null) continue;
      teclado.handleKeyEvent(KeyUpEvent(
        physicalKey: fisica,
        logicalKey: logica,
        timeStamp: Duration.zero,
        synthesized: true,
      ));
    }
  }

  @override
  State<SoltarTeclas> createState() => _SoltarTeclasState();
}

class _SoltarTeclasState extends State<SoltarTeclas> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux) {
      SoltarTeclas.soltar();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
