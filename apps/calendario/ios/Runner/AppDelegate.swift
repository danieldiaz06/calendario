import CryptoKit
import Flutter
import UIKit
import UserNotifications
import WidgetKit
#if canImport(AlarmKit)
import AlarmKit
import SwiftUI
#endif

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Notificaciones locales también con la app abierta.
    UNUserNotificationCenter.current().delegate = self
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "AlarmasPlugin") {
      AlarmasPlugin.register(with: registrar)
    }
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "WidgetPlugin") {
      WidgetPlugin.register(with: registrar)
    }
  }
}

/// Canal "misapps/alarmas": alarmas del sistema (AlarmKit, iOS 26+) para lo marcado como importante.
/// Sin AlarmKit, "programar" devuelve false y la app usa una notificación normal.
class AlarmasPlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let canal = FlutterMethodChannel(name: "misapps/alarmas", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(AlarmasPlugin(), channel: canal)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    #if canImport(AlarmKit)
    if #available(iOS 26.0, *) {
      Task { @MainActor in
        do {
          result(try await Alarmas.manejar(call))
        } catch {
          NSLog("Alarmas: \(call.method) falló: \(error)")
          result(call.method == "programar" ? false : nil)
        }
      }
      return
    }
    #endif
    result(call.method == "programar" ? false : nil)
  }
}

#if canImport(AlarmKit)
@available(iOS 26.0, *)
struct MetadatosAlarma: AlarmMetadata {}

@available(iOS 26.0, *)
enum Alarmas {
  static func manejar(_ call: FlutterMethodCall) async throws -> Any? {
    let args = call.arguments as? [String: Any] ?? [:]
    let gestor = AlarmManager.shared
    switch call.method {
    case "programar":
      guard let texto = args["id"] as? String, let id = UUID(uuidString: texto),
            let ms = args["fecha"] as? NSNumber else { return false }
      guard try await permiso() else { return false }
      let titulo = (args["titulo"] as? String) ?? "Alarma"
      let alerta = AlarmPresentation.Alert(
        title: LocalizedStringResource(stringLiteral: titulo),
        stopButton: AlarmButton(text: "Parar", textColor: .white, systemImageName: "stop.circle"))
      let atributos = AlarmAttributes<MetadatosAlarma>(
        presentation: AlarmPresentation(alert: alerta), tintColor: .orange)
      try? gestor.cancel(id: id)
      let fecha = Date(timeIntervalSince1970: ms.doubleValue / 1000)
      _ = try await gestor.schedule(
        id: id, configuration: .alarm(schedule: .fixed(fecha), attributes: atributos))
      return true
    case "cancelar":
      if let texto = args["id"] as? String, let id = UUID(uuidString: texto) {
        try? gestor.cancel(id: id)
      }
      return nil
    case "cancelarTodas":
      for alarma in (try? gestor.alarms) ?? [] {
        try? gestor.cancel(id: alarma.id)
      }
      return nil
    default:
      return nil
    }
  }

  static func permiso() async throws -> Bool {
    switch AlarmManager.shared.authorizationState {
    case .authorized: return true
    case .denied: return false
    case .notDetermined: return try await AlarmManager.shared.requestAuthorization() == .authorized
    @unknown default: return false
    }
  }
}
#endif

/// Canal "misapps/widget": la app deja los datos del día en la carpeta compartida (App Group)
/// y pide al widget que se redibuje.
class WidgetPlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let canal = FlutterMethodChannel(name: "misapps/widget", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(WidgetPlugin(), channel: canal)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "claveDispositivo" {
      result(ClaveDispositivo.valor)
      return
    }
    if call.method == "servidor" {
      if let carpeta = GrupoCompartido.carpeta, let url = call.arguments as? String {
        try? Data(url.utf8).write(to: carpeta.appendingPathComponent("servidor.txt"), options: .atomic)
      }
      result(nil)
      return
    }
    if call.method == "recargar" {
      WidgetCenter.shared.reloadAllTimelines()
      result(nil)
      return
    }
    guard call.method == "actualizar", let json = call.arguments as? String else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let carpeta = GrupoCompartido.carpeta else {
      // Sin carpeta compartida el widget lee por internet: basta con pedirle que se redibuje.
      WidgetCenter.shared.reloadAllTimelines()
      result(FlutterError(code: "sin_grupo", message: "Sin App Group", details: nil))
      return
    }
    do {
      try Data(json.utf8).write(to: carpeta.appendingPathComponent("agenda.json"), options: .atomic)
      WidgetCenter.shared.reloadAllTimelines()
      result(nil)
    } catch {
      result(FlutterError(code: "escritura", message: error.localizedDescription, details: nil))
    }
  }
}

/// Carpeta compartida con el widget. El identificador se lee del perfil de firma (Sideloadly
/// puede cambiarlo al firmar con tu Apple ID); si no hay perfil, se usa el del proyecto.
enum GrupoCompartido {
  static let porDefecto = "group.com.misapps.calendario"

  static var id: String {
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
    return porDefecto
  }

  static var carpeta: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) }
}

/// Clave de este iPhone para el widget: la calculan igual la app y el widget (CalendarioWidget.swift)
/// a partir del identificador del iPhone para este desarrollador. La app la registra en el servidor
/// y el widget la usa para pedir sus datos, sin carpeta compartida ni enlace pegado.
enum ClaveDispositivo {
  static var valor: String? {
    guard let id = UIDevice.current.identifierForVendor?.uuidString else { return nil }
    let resumen = SHA256.hash(data: Data("agenda-widget-v1:\(id)".utf8))
    return resumen.map { String(format: "%02x", $0) }.joined()
  }
}
