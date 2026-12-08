import Flutter
import UIKit
import UserNotifications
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
