import AppIntents
import CryptoKit
import SwiftUI
import UIKit
import WidgetKit

// Widget de la app Calendario (el mismo que el "Hoy" de Agenda), con el aspecto del widget Calendario de Apple:
// - pequeño: fecha y lo siguiente;
// - mediano: hoy a la izquierda y los próximos días a la derecha;
// - grande: línea de horas de hoy y de mañana.
// Los datos salen de la carpeta compartida con la app (agenda.json) o, si se ha pegado el enlace
// del widget en «Editar widget», del servidor (así funciona aunque Sideloadly no active el App Group).
// El widget calcula él mismo qué toca en cada momento.

// MARK: - Datos

struct Elemento: Decodable, Hashable {
  let k: String        // "e" evento, "r" recordatorio
  let t: String
  let dia: String      // AAAA-MM-DD (Madrid)
  let ult: String?     // último día que ocupa un evento
  let ini: Double?     // ms UTC (null = todo el día / sin hora)
  let fin: Double?
  let col: String      // #RRGGBB

  var inicio: Date? { ini.map { Date(timeIntervalSince1970: $0 / 1000) } }
  var termina: Date? { fin.map { Date(timeIntervalSince1970: $0 / 1000) } }
  var esEvento: Bool { k == "e" }
  var color: Color { Color(hex: col) }
}

private struct Archivo: Decodable { let items: [Elemento] }

/// Resultado de leer la carpeta compartida (con el motivo si falla, para poder diagnosticarlo).
struct Lectura {
  enum Estado { case ok, sinGrupo, sinArchivo, ilegible, enlaceNoValido, sinConexion }
  let items: [Elemento]
  let estado: Estado
  let grupo: String
}

enum Almacen {
  static let grupoPorDefecto = "group.com.misapps.calendario"

  /// El identificador real del grupo está en el perfil con el que se firmó (Sideloadly puede cambiarlo).
  static var grupo: String {
    if let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
       let datos = try? Data(contentsOf: url),
       let texto = String(data: datos, encoding: .isoLatin1),
       let a = texto.range(of: "<?xml"), let b = texto.range(of: "</plist>"),
       let plist = try? PropertyListSerialization.propertyList(
         from: Data(texto[a.lowerBound..<b.upperBound].utf8), format: nil) as? [String: Any],
       let ent = plist["Entitlements"] as? [String: Any],
       let grupos = ent["com.apple.security.application-groups"] as? [String],
       let g = grupos.first(where: { $0.contains("calendario") }) ?? grupos.first {
      return g
    }
    return grupoPorDefecto
  }

  /// Servidor de Supabase (lo pone la compilación en el Info.plist del widget).
  static var servidor: String? {
    guard let s = Bundle.main.object(forInfoDictionaryKey: "AgendaServidor") as? String,
          s.hasPrefix("https://") else { return nil }
    return s
  }

  /// Clave de este iPhone: la misma que calcula la app (AppDelegate.swift) y registra al abrirse.
  static var claveDispositivo: String? {
    guard let id = UIDevice.current.identifierForVendor?.uuidString else { return nil }
    let resumen = SHA256.hash(data: Data("agenda-widget-v1:\(id)".utf8))
    return resumen.map { String(format: "%02x", $0) }.joined()
  }

  static func enlacePegado(_ enlace: String?) -> String? {
    guard let e = enlace?.trimmingCharacters(in: .whitespacesAndNewlines), !e.isEmpty else { return nil }
    return e
  }

  /// Dirección para pedir los datos: el enlace pegado o, si no hay, la clave automática del iPhone.
  static func direccion(_ enlace: String?) -> String? {
    if let e = enlacePegado(enlace) { return e }
    guard let s = servidor, let c = claveDispositivo else { return nil }
    return "\(s)/functions/v1/asistente/\(c)"
  }

  /// Del servidor; si falla, de la carpeta compartida o de la última copia.
  static func leer(enlace: String?) async -> Lectura {
    let local = leerGrupo()
    guard let url = direccion(enlace) else { return local }
    let (items, noValido) = await descargar(url)
    if let items { return Lectura(items: items, estado: .ok, grupo: local.grupo) }
    if local.estado == .ok { return local }
    if noValido {
      // Con la clave automática, "no válido" es que la app aún no ha registrado este iPhone.
      return enlacePegado(enlace) != nil ? Lectura(items: [], estado: .enlaceNoValido, grupo: local.grupo) : local
    }
    if let datos = UserDefaults.standard.data(forKey: claveCopia),
       let archivo = try? JSONDecoder().decode(Archivo.self, from: datos) {
      return Lectura(items: archivo.items, estado: .ok, grupo: local.grupo)
    }
    return Lectura(items: [], estado: .sinConexion, grupo: local.grupo)
  }

  private static let claveCopia = "ultimaCopia"

  /// GET <enlace>/widget. Devuelve los elementos, o nil y si el enlace no vale (403/404).
  private static func descargar(_ enlace: String) async -> ([Elemento]?, Bool) {
    var base = enlace.trimmingCharacters(in: .whitespacesAndNewlines)
    while base.hasSuffix("/") { base.removeLast() }
    if !base.hasSuffix("/widget") { base += "/widget" }
    guard let url = URL(string: base), url.scheme == "https" else { return (nil, true) }
    let peticion = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
    do {
      let (datos, respuesta) = try await URLSession.shared.data(for: peticion)
      let codigo = (respuesta as? HTTPURLResponse)?.statusCode ?? 0
      if codigo == 403 || codigo == 404 { return (nil, true) }
      guard codigo == 200, let archivo = try? JSONDecoder().decode(Archivo.self, from: datos) else { return (nil, false) }
      UserDefaults.standard.set(datos, forKey: claveCopia)
      return (archivo.items, false)
    } catch {
      return (nil, false)
    }
  }

  static func leerGrupo() -> Lectura {
    let g = grupo
    guard let carpeta = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g) else {
      return Lectura(items: [], estado: .sinGrupo, grupo: g)
    }
    guard let datos = try? Data(contentsOf: carpeta.appendingPathComponent("agenda.json")) else {
      return Lectura(items: [], estado: .sinArchivo, grupo: g)
    }
    guard let archivo = try? JSONDecoder().decode(Archivo.self, from: datos) else {
      return Lectura(items: [], estado: .ilegible, grupo: g)
    }
    return Lectura(items: archivo.items, estado: .ok, grupo: g)
  }
}

enum Fechas {
  static let zona = TimeZone(identifier: "Europe/Madrid") ?? .current
  static var calendario: Calendar = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = zona
    c.locale = Locale(identifier: "es_ES")
    c.firstWeekday = 2
    return c
  }()

  private static func formato(_ f: String) -> DateFormatter {
    let d = DateFormatter()
    d.locale = Locale(identifier: "es_ES")
    d.timeZone = zona
    d.dateFormat = f
    return d
  }

  static let clave = formato("yyyy-MM-dd")
  static let hora = formato("H:mm")
  static let diaSemana = formato("EEEE")
  static let diaLargo = formato("EEEE, d MMM")

  /// Inicio del día `n` días después del de `fecha`.
  static func dia(_ n: Int, desde fecha: Date) -> Date {
    let hoy = calendario.startOfDay(for: fecha)
    return calendario.date(byAdding: .day, value: n, to: hoy) ?? hoy.addingTimeInterval(Double(n) * 86400)
  }

  static func manana(de fecha: Date) -> Date { dia(1, desde: fecha) }

  /// "MAÑANA" o "JUEVES, 10 DIC".
  static func titulo(_ d0: Date, ahora: Date) -> String {
    if d0 == manana(de: ahora) { return "MAÑANA" }
    return diaLargo.string(from: d0).replacingOccurrences(of: ".", with: "").uppercased(with: Locale(identifier: "es_ES"))
  }
}

private func orden(_ e: Elemento) -> (Int, Double) {
  if e.esEvento && e.ini == nil { return (0, 0) }   // todo el día primero
  if let i = e.ini { return (1, i) }
  return (2, 0)                                      // recordatorios sin hora al final
}

private func ordenar(_ l: [Elemento]) -> [Elemento] {
  l.sorted { a, b in
    let (x, y) = (orden(a), orden(b))
    return x.0 != y.0 ? x.0 < y.0 : (x.1 != y.1 ? x.1 < y.1 : a.t < b.t)
  }
}

/// Lo de hoy que no ha terminado (y los recordatorios vencidos), ordenado.
func restoDeHoy(_ items: [Elemento], en ahora: Date) -> [Elemento] {
  let hoy = Fechas.clave.string(from: ahora)
  return ordenar(items.filter { e in
    if e.esEvento {
      guard e.dia <= hoy, hoy <= (e.ult ?? e.dia) else { return false }
      if let f = e.termina { return f > ahora }
      return true
    }
    return e.dia <= hoy
  })
}

/// Todo lo de un día concreto (eventos que lo ocupan y recordatorios de ese día).
func delDia(_ items: [Elemento], _ d0: Date) -> [Elemento] {
  let clave = Fechas.clave.string(from: d0)
  return ordenar(items.filter { e in
    e.esEvento ? (e.dia <= clave && clave <= (e.ult ?? e.dia)) : e.dia == clave
  })
}

/// Sin hora, o un evento de varios días que ocupa el día entero: se muestra como pastilla.
func esDeTodoElDia(_ e: Elemento, _ d0: Date) -> Bool {
  guard let i = e.inicio else { return true }
  if !e.esEvento { return false }
  let d1 = Fechas.dia(1, desde: d0)
  return i <= d0 && (e.termina ?? d1) >= d1
}

func textoHora(_ e: Elemento) -> String? {
  guard let i = e.inicio else { return nil }
  if let f = e.termina, e.esEvento { return "\(Fechas.hora.string(from: i))–\(Fechas.hora.string(from: f))" }
  return Fechas.hora.string(from: i)
}

// MARK: - Línea de tiempo

struct Entrada: TimelineEntry {
  let date: Date
  let lectura: Lectura

  static let ejemplo: [Elemento] = {
    let ahora = Date()
    let hoy = Fechas.clave.string(from: ahora)
    let manana = Fechas.clave.string(from: Fechas.manana(de: ahora))
    let base = Fechas.calendario.startOfDay(for: ahora).timeIntervalSince1970 * 1000
    let h = 3_600_000.0
    return [
      Elemento(k: "e", t: "Festivo", dia: hoy, ult: hoy, ini: nil, fin: nil, col: "#FF9F0A"),
      Elemento(k: "e", t: "Reunión de equipo", dia: hoy, ult: hoy, ini: base + 17 * h, fin: base + 18 * h, col: "#0A84FF"),
      Elemento(k: "e", t: "Clase", dia: manana, ult: manana, ini: base + 32.5 * h, fin: base + 38.5 * h, col: "#FF453A"),
      Elemento(k: "e", t: "Entrenamiento", dia: manana, ult: manana, ini: base + 41 * h, fin: base + 42.5 * h, col: "#30D158"),
    ]
  }()
}

/// Lo que se configura en «Editar widget».
struct ConfigHoy: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "Calendario"
  static var description = IntentDescription("Pega el enlace del widget que da la app Calendario.")

  @Parameter(title: "Enlace")
  var enlace: String?

  init() {}
}

struct Proveedor: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> Entrada {
    Entrada(date: Date(), lectura: Lectura(items: Entrada.ejemplo, estado: .ok, grupo: ""))
  }

  func snapshot(for configuration: ConfigHoy, in context: Context) async -> Entrada {
    let l = await Almacen.leer(enlace: configuration.enlace)
    if context.isPreview && l.items.isEmpty { return placeholder(in: context) }
    return Entrada(date: Date(), lectura: l)
  }

  func timeline(for configuration: ConfigHoy, in context: Context) async -> Timeline<Entrada> {
    let l = await Almacen.leer(enlace: configuration.enlace)
    let ahora = Date()
    let manana = Fechas.manana(de: ahora)
    let conRed = Almacen.direccion(configuration.enlace) != nil
    // Con enlace se vuelve a pedir al servidor cada 30 minutos; sin él, a medianoche
    // (la app avisa al widget cuando cambia algo).
    let hasta = conRed ? min(manana, ahora.addingTimeInterval(30 * 60)) : manana
    // Cada 15 minutos (mueve la línea de "ahora") y en cada inicio/fin.
    var momentos = Set<Date>([ahora])
    var t = ahora.addingTimeInterval(900)
    while t < hasta { momentos.insert(t); t = t.addingTimeInterval(900) }
    for e in l.items {
      for d in [e.inicio, e.termina].compactMap({ $0 }) where d > ahora && d < hasta { momentos.insert(d) }
    }
    var entradas = momentos.sorted().prefix(140).map { Entrada(date: $0, lectura: l) }
    if hasta == manana { entradas.append(Entrada(date: manana, lectura: l)) }
    return Timeline(entries: entradas, policy: .after(hasta))
  }
}

// MARK: - Piezas

extension Color {
  init(hex: String) {
    let v = UInt64(hex.dropFirst(), radix: 16) ?? 0x18181B
    self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
  }
}

enum Acento {
  static func de(_ esquema: ColorScheme) -> Color {
    esquema == .dark ? Color(hex: "#ECECEF") : Color(hex: "#18181B")
  }
}

enum Medida {
  static let separacion: CGFloat = 5
  static let cabecera: CGFloat = 16
  static let pastilla: CGFloat = 22
  static let bloque: CGFloat = 38
  static let mas: CGFloat = 16
}

/// Evento con hora: bloque de color con barra a la izquierda, título y horas.
struct Bloque: View {
  let e: Elemento
  var mostrarHora = true
  @Environment(\.colorScheme) private var esquema

  var body: some View {
    HStack(alignment: .top, spacing: 4) {
      RoundedRectangle(cornerRadius: 1.5).fill(e.color).frame(width: 3)
      VStack(alignment: .leading, spacing: 0) {
        HStack(spacing: 3) {
          if !e.esEvento { Image(systemName: "circle").font(.system(size: 9, weight: .bold)) }
          Text(e.t).font(.system(size: 13, weight: .semibold)).lineLimit(1)
        }
        if mostrarHora, let h = textoHora(e) {
          Text(h).font(.system(size: 12)).monospacedDigit().lineLimit(1).opacity(0.85)
        }
      }
      .foregroundStyle(e.color)
      Spacer(minLength: 0)
    }
    .padding(.vertical, 3)
    .padding(.leading, 3)
    .padding(.trailing, 4)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(RoundedRectangle(cornerRadius: 5).fill(e.color.opacity(esquema == .dark ? 0.28 : 0.16)))
    .clipShape(RoundedRectangle(cornerRadius: 5))
  }
}

/// Todo el día / sin hora: pastilla.
struct Pastilla: View {
  let e: Elemento
  @Environment(\.colorScheme) private var esquema

  var body: some View {
    HStack(spacing: 4) {
      if e.esEvento {
        Circle().fill(e.color).frame(width: 7, height: 7)
      } else {
        Circle().strokeBorder(e.color, lineWidth: 1.5).frame(width: 8, height: 8)
      }
      Text(e.t).font(.system(size: 12, weight: .semibold)).lineLimit(1).foregroundStyle(e.color)
    }
    .padding(.horizontal, 7)
    .frame(height: Medida.pastilla)
    .background(Capsule().fill(e.color.opacity(esquema == .dark ? 0.25 : 0.15)))
  }
}

struct Mas: View {
  let elementos: [Elemento]

  var body: some View {
    let n = elementos.count
    let texto = elementos.allSatisfy(\.esEvento) ? (n == 1 ? "1 evento más" : "\(n) eventos más") : "\(n) más"
    HStack(spacing: 4) {
      HStack(spacing: 2) {
        ForEach(Array(elementos.prefix(3).enumerated()), id: \.offset) { _, e in
          RoundedRectangle(cornerRadius: 1).fill(e.color).frame(width: 3, height: 13)
        }
      }
      Text(texto).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
    }
    .frame(height: Medida.mas)
  }
}

struct Etiqueta: View {
  let texto: String
  var body: some View {
    Text(texto).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
      .frame(height: Medida.cabecera)
  }
}

struct CabeceraFecha: View {
  let fecha: Date
  var grande = false
  @Environment(\.colorScheme) private var esquema

  var body: some View {
    VStack(alignment: .leading, spacing: -3) {
      Text(Fechas.diaSemana.string(from: fecha).uppercased(with: Locale(identifier: "es_ES")))
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(Acento.de(esquema))
      Text("\(Fechas.calendario.component(.day, from: fecha))")
        .font(.system(size: grande ? 38 : 34, weight: .medium))
        .monospacedDigit()
        .foregroundStyle(.primary)
    }
  }
}

// MARK: - Listas (pequeño y mediano)

enum Pieza {
  case cabecera(String)
  case pastilla(Elemento)
  case bloque(Elemento)
  case mas([Elemento])

  var alto: CGFloat {
    switch self {
    case .cabecera: return Medida.cabecera
    case .pastilla: return Medida.pastilla
    case .bloque: return Medida.bloque
    case .mas: return Medida.mas
    }
  }
}

struct Grupo {
  let titulo: String?
  let elementos: [(Elemento, Pieza)]

  init(titulo: String?, d0: Date, elementos: [Elemento]) {
    self.titulo = titulo
    self.elementos = elementos.map { ($0, esDeTodoElDia($0, d0) ? .pastilla($0) : .bloque($0)) }
  }
}

/// Coloca los grupos mientras quepan; lo que no cabe se resume en "N eventos más".
func componer(_ grupos: [Grupo], alto: CGFloat) -> [Pieza] {
  var piezas: [Pieza] = []
  var usado: CGFloat = 0
  func cabe(_ h: CGFloat) -> Bool { usado + h <= alto }

  for g in grupos where !g.elementos.isEmpty {
    if let t = g.titulo {
      guard cabe(Medida.cabecera + Medida.separacion + Medida.mas) else { break }
      piezas.append(.cabecera(t))
      usado += Medida.cabecera + Medida.separacion
    }
    var resto = g.elementos
    while let primero = resto.first {
      let p = primero.1
      let reserva = resto.count > 1 ? Medida.mas + Medida.separacion : 0
      guard cabe(p.alto + reserva) else { break }
      piezas.append(p)
      usado += p.alto + Medida.separacion
      resto.removeFirst()
    }
    if !resto.isEmpty {
      piezas.append(.mas(resto.map { $0.0 }))
      break
    }
  }
  return piezas
}

struct Columna: View {
  let piezas: [Pieza]

  var body: some View {
    VStack(alignment: .leading, spacing: Medida.separacion) {
      ForEach(Array(piezas.enumerated()), id: \.offset) { _, p in
        switch p {
        case .cabecera(let t): Etiqueta(texto: t)
        case .pastilla(let e): Pastilla(e: e)
        case .bloque(let e): Bloque(e: e).frame(height: Medida.bloque)
        case .mas(let l): Mas(elementos: l)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

// MARK: - Línea de horas (grande)

struct Colocado: Identifiable {
  let id: Int
  let e: Elemento
  let a: Date
  let b: Date
  var col: Int
  var cols: Int
}

/// Eventos que se solapan, en columnas (como en Calendario).
func colocar(_ l: [(Elemento, Date, Date)]) -> [Colocado] {
  var res: [Colocado] = []
  var grupo: [Int] = []
  var finesCol: [Date] = []
  var finGrupo = Date.distantPast
  func cerrar() {
    for i in grupo { res[i].cols = max(finesCol.count, 1) }
    grupo = []
    finesCol = []
  }
  for (e, a, b) in l.sorted(by: { $0.1 < $1.1 }) {
    if a >= finGrupo { cerrar() }
    let c = finesCol.firstIndex(where: { $0 <= a }) ?? finesCol.count
    if c == finesCol.count { finesCol.append(b) } else { finesCol[c] = b }
    res.append(Colocado(id: res.count, e: e, a: a, b: b, col: c, cols: 1))
    grupo.append(res.count - 1)
    finGrupo = max(finGrupo, b)
  }
  cerrar()
  return res
}

struct LineaHoras: View {
  let d0: Date
  let eventos: [Elemento]   // con hora, de este día
  let ahora: Date?          // solo si es hoy

  var body: some View {
    GeometryReader { geo in
      let w = geo.size.width
      let margen: CGFloat = 7
      let util = max(geo.size.height - 2 * margen - Medida.mas - 4, 20)
      let horas = max(2, min(12, Int(util / 34)))
      let alto = util / CGFloat(horas)
      let desde = primeraHora(horas)
      let ini = d0.addingTimeInterval(Double(desde) * 3600)
      let fin = ini.addingTimeInterval(Double(horas) * 3600)
      let d1 = Fechas.dia(1, desde: d0)
      let tramos: [(Elemento, Date, Date)] = eventos.compactMap { e in
        guard let i = e.inicio else { return nil }
        let a = max(i, d0)
        let b = min(e.esEvento ? (e.termina ?? i.addingTimeInterval(1800)) : i.addingTimeInterval(1800), d1)
        return (e, a, max(b, a.addingTimeInterval(900)))
      }
      let colocados = colocar(tramos.filter { $0.2 > ini && $0.1 < fin })
      let despues = tramos.filter { $0.1 >= fin }.map { $0.0 }
      let x0: CGFloat = 24
      let ancho = w - x0 - 2

      ZStack(alignment: .topLeading) {
        ForEach(0...horas, id: \.self) { h in
          let y = margen + CGFloat(h) * alto
          Text("\((desde + h) % 24)")
            .font(.system(size: 11, weight: .medium)).monospacedDigit()
            .foregroundStyle(.secondary)
            .frame(width: x0 - 6, alignment: .trailing)
            .position(x: (x0 - 6) / 2, y: y)
          Rectangle().fill(Color.secondary.opacity(0.3))
            .frame(width: w - x0, height: 0.5)
            .position(x: x0 + (w - x0) / 2, y: y)
        }
        ForEach(colocados) { c in
          let a = max(c.a, ini), b = min(c.b, fin)
          let y = margen + CGFloat(a.timeIntervalSince(ini) / 3600) * alto
          let h = max(CGFloat(b.timeIntervalSince(a) / 3600) * alto - 1, 16)
          let anchoCol = ancho / CGFloat(c.cols)
          Bloque(e: c.e, mostrarHora: h >= 34)
            .frame(width: anchoCol - 2, height: h)
            .position(x: x0 + 2 + anchoCol * CGFloat(c.col) + (anchoCol - 2) / 2, y: y + h / 2)
        }
        if let ahora, ahora >= ini, ahora <= fin {
          let y = margen + CGFloat(ahora.timeIntervalSince(ini) / 3600) * alto
          Rectangle().fill(Color.red).frame(width: w - 4, height: 1.5).position(x: 4 + (w - 4) / 2, y: y)
          Circle().fill(Color.red).frame(width: 7, height: 7).position(x: 4, y: y)
        }
        if !despues.isEmpty {
          Mas(elementos: despues)
            .frame(width: w - x0, alignment: .leading)
            .position(x: x0 + (w - x0) / 2, y: geo.size.height - Medida.mas / 2)
        }
      }
    }
  }

  /// Hoy: desde la hora anterior a la actual. Otro día: desde el primer evento (o las 8).
  private func primeraHora(_ horas: Int) -> Int {
    let maximo = max(24 - horas, 0)
    let cal = Fechas.calendario
    if let ahora { return min(max(cal.component(.hour, from: ahora) - 1, 0), maximo) }
    let primera = eventos.compactMap(\.inicio).filter { $0 >= d0 }.min()
    return min(primera.map { cal.component(.hour, from: $0) } ?? 8, maximo)
  }
}

// MARK: - Vistas

struct Aviso: View {
  let lectura: Lectura

  var body: some View {
    VStack(alignment: .leading, spacing: 3) {
      switch lectura.estado {
      case .sinGrupo, .sinArchivo:
        Text("Abre Calendario una vez").font(.system(size: 12, weight: .medium))
        Text("Si después sigue sin salir nada: en Calendario › «Widget del iPhone» copia el enlace y pégalo en Editar widget.")
          .font(.system(size: 10)).foregroundStyle(.secondary)
      case .enlaceNoValido:
        Text("El enlace no vale").font(.system(size: 12, weight: .medium))
        Text("Crea otro en Calendario («Widget del iPhone») y pégalo en Editar widget.")
          .font(.system(size: 10)).foregroundStyle(.secondary)
      case .sinConexion:
        Text("Sin conexión").font(.system(size: 12, weight: .medium))
        Text("Se actualizará solo en cuanto haya internet.").font(.system(size: 10)).foregroundStyle(.secondary)
      case .ilegible:
        Text("Abre Calendario para actualizar").font(.system(size: 12, weight: .medium))
      case .ok:
        EmptyView()
      }
    }
    .foregroundStyle(.primary)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct Nada: View {
  let texto: String
  var body: some View {
    Text(texto).font(.system(size: 12)).foregroundStyle(.secondary)
  }
}

struct VistaHoy: View {
  let entrada: Entrada
  @Environment(\.widgetFamily) private var familia

  private var ahora: Date { entrada.date }
  private var items: [Elemento] { entrada.lectura.items }
  private var hoy: Date { Fechas.dia(0, desde: ahora) }

  /// Próximos días con algo (de mañana en adelante).
  private func proximos(_ dias: Int) -> [Grupo] {
    (1...dias).compactMap { n in
      let d0 = Fechas.dia(n, desde: ahora)
      let l = delDia(items, d0)
      return l.isEmpty ? nil : Grupo(titulo: Fechas.titulo(d0, ahora: ahora), d0: d0, elementos: l)
    }
  }

  var body: some View {
    let resto = restoDeHoy(items, en: ahora)
    let ok = entrada.lectura.estado == .ok
    switch familia {
    case .accessoryInline:
      Text(resto.first.map { e in e.inicio.map { "\(Fechas.hora.string(from: $0)) \(e.t)" } ?? e.t } ?? "Nada más por hoy")
    case .accessoryRectangular:
      VStack(alignment: .leading, spacing: 1) {
        if let e = resto.first {
          Text(e.inicio.map { Fechas.hora.string(from: $0) } ?? (e.esEvento ? "Todo el día" : "Hoy"))
            .font(.system(size: 12, weight: .semibold)).monospacedDigit()
          Text(e.t).font(.system(size: 14, weight: .medium)).lineLimit(2)
        } else {
          Text("Hoy").font(.system(size: 12, weight: .semibold))
          Text("Nada más por hoy").font(.system(size: 14))
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)

    case .systemSmall:
      VStack(alignment: .leading, spacing: 6) {
        CabeceraFecha(fecha: ahora)
        if !ok {
          Aviso(lectura: entrada.lectura)
        } else {
          let grupos = (resto.isEmpty ? [] : [Grupo(titulo: nil, d0: hoy, elementos: resto)]) + proximos(7)
          if grupos.isEmpty {
            Nada(texto: "Sin eventos próximos")
          } else {
            GeometryReader { g in Columna(piezas: componer(grupos, alto: g.size.height)) }
          }
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

    case .systemMedium:
      HStack(alignment: .top, spacing: 12) {
        VStack(alignment: .leading, spacing: 6) {
          CabeceraFecha(fecha: ahora)
          if !ok {
            Aviso(lectura: entrada.lectura)
          } else if resto.isEmpty {
            Nada(texto: "Nada más hoy")
          } else {
            GeometryReader { g in
              Columna(piezas: componer([Grupo(titulo: nil, d0: hoy, elementos: resto)], alto: g.size.height))
            }
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        GeometryReader { g in
          let grupos = proximos(7)
          if ok && grupos.isEmpty {
            Nada(texto: "Sin eventos próximos")
          } else {
            Columna(piezas: componer(grupos, alto: g.size.height))
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }

    default:
      let manana = Fechas.manana(de: ahora)
      HStack(alignment: .top, spacing: 12) {
        VStack(alignment: .leading, spacing: 6) {
          CabeceraFecha(fecha: ahora, grande: true)
          if !ok {
            Aviso(lectura: entrada.lectura)
            Spacer(minLength: 0)
          } else {
            dia(hoy, conHora: delDia(items, hoy), sinHora: resto.filter { esDeTodoElDia($0, hoy) }, ahora: ahora)
          }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        VStack(alignment: .leading, spacing: 6) {
          Etiqueta(texto: "MAÑANA")
          let l = delDia(items, manana)
          dia(manana, conHora: l, sinHora: l.filter { esDeTodoElDia($0, manana) }, ahora: nil)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
    }
  }

  @ViewBuilder
  private func dia(_ d0: Date, conHora: [Elemento], sinHora: [Elemento], ahora: Date?) -> some View {
    ForEach(Array(sinHora.prefix(2).enumerated()), id: \.offset) { _, e in Pastilla(e: e) }
    if sinHora.count > 2 { Mas(elementos: Array(sinHora.dropFirst(2))) }
    LineaHoras(d0: d0, eventos: conHora.filter { !esDeTodoElDia($0, d0) }, ahora: ahora)
  }
}

/// Negro en oscuro y blanco en claro, como los widgets de Apple.
struct Fondo: View {
  @Environment(\.colorScheme) private var esquema
  var body: some View { esquema == .dark ? Color.black : Color.white }
}

struct HoyWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(kind: "CalendarioHoy", intent: ConfigHoy.self, provider: Proveedor()) { entrada in
      VistaHoy(entrada: entrada)
        .containerBackground(for: .widget) { Fondo() }
    }
    .configurationDisplayName("Calendario")
    .description("Tus eventos de hoy y de los próximos días.")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
  }
}

@main
struct CalendarioWidgets: WidgetBundle {
  var body: some Widget { HoyWidget() }
}
