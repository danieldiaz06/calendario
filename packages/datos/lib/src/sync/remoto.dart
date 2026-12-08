/// Error de red: el cambio se queda pendiente y se reintenta.
class SinConexion implements Exception {
  const SinConexion([this.detalle = '']);
  final String detalle;
  @override
  String toString() => 'SinConexion($detalle)';
}

/// Servidor remoto (Supabase en la app; uno en memoria en los tests).
/// Las filas viajan en JSON con los nombres de columna del servidor.
abstract class Remoto {
  /// Filas con updated_at > [desde] (ISO), ordenadas por updated_at.
  Future<List<Map<String, dynamic>>> descargar(String tabla, String? desde, int limite);

  Future<Map<String, dynamic>?> obtener(String tabla, String id);

  /// Inserta o actualiza. Devuelve la fila tal como queda en el servidor
  /// (con el updated_at asignado por él).
  Future<Map<String, dynamic>> subir(String tabla, Map<String, dynamic> fila);

  /// Avisos de cambios remotos (Realtime). Emite el nombre de la tabla.
  Stream<String> get cambios;
}
