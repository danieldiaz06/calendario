#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>
#include <flutter/encodable_value.h>

#include <memory>

#include "win32_window.h"

// Ventana de Calendario. Se queda en segundo plano (icono junto al reloj) para que
// los avisos de eventos y recordatorios lleguen aunque la ventana esté cerrada.
class FlutterWindow : public Win32Window {
 public:
  // |oculta|: arranca sin enseñar la ventana (al iniciar Windows).
  FlutterWindow(const flutter::DartProject& project, bool oculta);
  virtual ~FlutterWindow();

  // Mensaje que manda otra copia de la app para que esta se enseñe.
  static UINT MensajeMostrar();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void Mostrar();
  void Ocultar();
  void PonerIconoBandeja();
  void QuitarIconoBandeja();
  void MenuBandeja();

  flutter::DartProject project_;
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> canal_;
  bool oculta_;
  bool icono_puesto_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
