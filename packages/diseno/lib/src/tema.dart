import 'package:material_ui/material_ui.dart';

/// Paleta común (claro / oscuro). Valores fijados en el diseño.
@immutable
class Paleta extends ThemeExtension<Paleta> {
  const Paleta({
    required this.fondo,
    required this.lateral,
    required this.texto,
    required this.secundario,
    required this.linea,
    required this.acento,
  });

  final Color fondo;
  final Color lateral;
  final Color texto;
  final Color secundario;
  final Color linea;
  final Color acento;

  static const claro = Paleta(
    fondo: Color(0xFFFFFFFF),
    lateral: Color(0xFFF6F6F8),
    texto: Color(0xFF18181B),
    secundario: Color(0xFF696974),
    linea: Color(0xFFEAEAEE),
    acento: Acentos.claro,
  );

  static const oscuro = Paleta(
    fondo: Color(0xFF151517),
    lateral: Color(0xFF1C1C1F),
    texto: Color(0xFFECECEF),
    secundario: Color(0xFF9B9BA4),
    linea: Color(0xFF2A2A2E),
    acento: Acentos.oscuro,
  );

  /// Color del texto sobre el acento.
  Color get sobreAcento => acento.computeLuminance() > 0.5 ? const Color(0xFF1D1D1F) : Colors.white;

  /// Fondo suave para elementos seleccionados.
  Color get seleccion => acento.withValues(alpha: 0.14);

  static Paleta de(BuildContext context) => Theme.of(context).extension<Paleta>()!;

  @override
  Paleta copyWith({Color? acento}) => Paleta(
    fondo: fondo,
    lateral: lateral,
    texto: texto,
    secundario: secundario,
    linea: linea,
    acento: acento ?? this.acento,
  );

  @override
  Paleta lerp(ThemeExtension<Paleta>? other, double t) {
    if (other is! Paleta) return this;
    return Paleta(
      fondo: Color.lerp(fondo, other.fondo, t)!,
      lateral: Color.lerp(lateral, other.lateral, t)!,
      texto: Color.lerp(texto, other.texto, t)!,
      secundario: Color.lerp(secundario, other.secundario, t)!,
      linea: Color.lerp(linea, other.linea, t)!,
      acento: Color.lerp(acento, other.acento, t)!,
    );
  }
}

/// Un único acento para toda la app, neutro (casi negro; casi blanco en oscuro); en oscuro, más claro para mantener el contraste.
abstract final class Acentos {
  static const claro = Color(0xFF18181B);
  static const oscuro = Color(0xFFECECEF);

  static Color de(Brightness b) => b == Brightness.light ? claro : oscuro;
}

/// Rojo de peligro, vencido y error.
const rojo = Color(0xFFE5484D);

/// Fondo de acciones secundarias al deslizar (texto blanco encima).
const grisAccion = Color(0xFF7C7C86);

/// Colores que el usuario puede elegir para listas y eventos.
const coloresElegibles = <Color>[
  Color(0xFF0A84FF),
  Color(0xFFFF453A),
  Color(0xFFFF9F0A),
  Color(0xFFE5A800),
  Color(0xFF30D158),
  Color(0xFF64D2FF),
  Color(0xFFBF5AF2),
  Color(0xFFFF375F),
  Color(0xFFA2845E),
  Color(0xFF8E8E93),
];

/// Colores fijos de los calendarios incluidos (Festivos y Días importantes): grises neutros
/// que no están entre los elegibles, para no confundirlos con los calendarios propios.
const colorFijoFestivos = Color(0xFF7C8798); // pizarra
const colorFijoImportantes = Color(0xFFA39A8B); // piedra

/// Índices reservados para esos dos colores (fuera de [coloresElegibles]).
const indiceColorFestivos = 100;
const indiceColorImportantes = 101;

Color colorElegible(int indice) => switch (indice) {
      indiceColorFestivos => colorFijoFestivos,
      indiceColorImportantes => colorFijoImportantes,
      _ => coloresElegibles[indice.clamp(0, coloresElegibles.length - 1)],
    };

/// Espaciado: siempre múltiplos de 4.
abstract final class Esp {
  static const double x1 = 4;
  static const double x2 = 8;
  static const double x3 = 12;
  static const double x4 = 16;
  static const double x5 = 20;
  static const double x6 = 24;
  static const double x8 = 32;
  static const double x10 = 40;
  static const double x12 = 48;
}

const double radio = 10;
const double tactil = 44;
const Duration duracion = Duration(milliseconds: 200);
const Curve curva = Curves.easeOut;

const String fuente = 'Inter';
const String paqueteFuente = 'diseno';

/// Escala tipográfica: título 28/700, sección 20/600, texto 16/400, secundario 13/400.
abstract final class Tipo {
  static const titulo = TextStyle(
    fontFamily: fuente,
    package: paqueteFuente,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: -0.6,
  );
  static const seccion = TextStyle(
    fontFamily: fuente,
    package: paqueteFuente,
    fontSize: 20,
    fontWeight: FontWeight.w600,
    height: 1.3,
    letterSpacing: -0.3,
  );
  static const texto = TextStyle(
    fontFamily: fuente,
    package: paqueteFuente,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );
  static const secundario = TextStyle(
    fontFamily: fuente,
    package: paqueteFuente,
    fontSize: 13,
    fontWeight: FontWeight.w400,
    height: 1.3,
  );
}

ThemeData temaApp({Color? acento, required Brightness brillo}) {
  acento ??= Acentos.de(brillo);
  final p = (brillo == Brightness.light ? Paleta.claro : Paleta.oscuro).copyWith(acento: acento);
  final scheme = ColorScheme(
    brightness: brillo,
    primary: acento,
    onPrimary: p.sobreAcento,
    secondary: acento,
    onSecondary: p.sobreAcento,
    error: rojo,
    onError: Colors.white,
    surface: p.fondo,
    onSurface: p.texto,
    surfaceContainerHighest: p.lateral,
    surfaceContainerHigh: p.lateral,
    surfaceContainer: p.fondo,
    surfaceContainerLow: p.fondo,
    outline: p.linea,
    outlineVariant: p.linea,
    onSurfaceVariant: p.secundario,
  );
  final texto = TextTheme(
    headlineMedium: Tipo.titulo.copyWith(color: p.texto),
    titleLarge: Tipo.seccion.copyWith(color: p.texto),
    titleMedium: Tipo.texto.copyWith(color: p.texto, fontWeight: FontWeight.w600),
    bodyLarge: Tipo.texto.copyWith(color: p.texto),
    bodyMedium: Tipo.texto.copyWith(color: p.texto),
    bodySmall: Tipo.secundario.copyWith(color: p.secundario),
    labelLarge: Tipo.texto.copyWith(color: p.texto, fontWeight: FontWeight.w500),
    labelMedium: Tipo.secundario.copyWith(color: p.secundario),
    labelSmall: Tipo.secundario.copyWith(color: p.secundario, fontSize: 11),
  );
  final borde = OutlineInputBorder(
    borderRadius: BorderRadius.circular(radio),
    borderSide: BorderSide(color: p.linea, width: 1),
  );
  return ThemeData(
    useMaterial3: true,
    brightness: brillo,
    colorScheme: scheme,
    fontFamily: fuente,
    package: paqueteFuente,
    scaffoldBackgroundColor: p.fondo,
    canvasColor: p.fondo,
    textTheme: texto,
    extensions: [p],
    splashFactory: NoSplash.splashFactory,
    highlightColor: p.seleccion,
    hoverColor: p.texto.withValues(alpha: 0.04),
    dividerTheme: DividerThemeData(color: p.linea, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: p.secundario, size: 20),
    appBarTheme: AppBarTheme(
      backgroundColor: p.fondo,
      foregroundColor: p.texto,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: Tipo.texto.copyWith(color: p.texto, fontWeight: FontWeight.w600),
      iconTheme: IconThemeData(color: acento, size: 22),
      actionsIconTheme: IconThemeData(color: acento, size: 22),
      shape: Border(bottom: BorderSide(color: p.linea, width: 1)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: p.lateral,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: Esp.x3, vertical: Esp.x3),
      border: borde,
      enabledBorder: borde.copyWith(borderSide: BorderSide.none),
      focusedBorder: borde.copyWith(borderSide: BorderSide(color: acento, width: 1)),
      hintStyle: Tipo.texto.copyWith(color: p.secundario),
      labelStyle: Tipo.texto.copyWith(color: p.secundario),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: acento,
      selectionColor: acento.withValues(alpha: 0.3),
      selectionHandleColor: acento,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: acento,
        foregroundColor: p.sobreAcento,
        minimumSize: const Size(tactil, tactil),
        textStyle: Tipo.texto.copyWith(fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: acento,
        minimumSize: const Size(tactil, tactil),
        textStyle: Tipo.texto.copyWith(fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.texto,
        minimumSize: const Size(tactil, tactil),
        side: BorderSide(color: p.linea),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: acento,
        minimumSize: const Size(tactil, tactil),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      shape: const CircleBorder(),
      side: BorderSide(color: p.secundario, width: 1.5),
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? acento : Colors.transparent),
      checkColor: WidgetStatePropertyAll(p.sobreAcento),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: const WidgetStatePropertyAll(Colors.white),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? acento : p.linea),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    // Sombra solo en menús y ventanas emergentes.
    popupMenuTheme: PopupMenuThemeData(
      color: p.fondo,
      elevation: 8,
      shadowColor: Colors.black.withValues(alpha: 0.25),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radio),
        side: BorderSide(color: p.linea),
      ),
      textStyle: Tipo.texto.copyWith(color: p.texto),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(p.fondo),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(8),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radio),
            side: BorderSide(color: p.linea),
          ),
        ),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: p.fondo,
      surfaceTintColor: Colors.transparent,
      elevation: 16,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
      titleTextStyle: Tipo.seccion.copyWith(color: p.texto),
      contentTextStyle: Tipo.texto.copyWith(color: p.texto),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: p.fondo,
      surfaceTintColor: Colors.transparent,
      elevation: 16,
      showDragHandle: true,
      dragHandleColor: p.linea,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(radio))),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: p.fondo,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: p.fondo,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: p.texto,
      contentTextStyle: Tipo.texto.copyWith(color: p.fondo),
      actionTextColor: acento,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radio)),
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: p.lateral,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shape: const RoundedRectangleBorder(),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: acento,
      foregroundColor: p.sobreAcento,
      elevation: 0,
      highlightElevation: 0,
      shape: const CircleBorder(),
    ),
    // Selector de vistas suave: la opción elegida con un fondo tenue del acento, sin bloques blancos.
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStatePropertyAll(BorderSide(color: p.linea)),
        shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
        visualDensity: VisualDensity.compact,
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? p.acento.withValues(alpha: brillo == Brightness.dark ? 0.16 : 0.10)
              : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? (p.acento.computeLuminance() > 0.6 || p.acento.computeLuminance() < 0.05 ? p.texto : acento)
              : p.secundario,
        ),
        overlayColor: WidgetStatePropertyAll(p.acento.withValues(alpha: 0.06)),
        textStyle: WidgetStatePropertyAll(Tipo.secundario.copyWith(fontSize: 13, fontWeight: FontWeight.w600)),
      ),
    ),
  );
}
