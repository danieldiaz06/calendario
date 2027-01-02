#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"

namespace {
// Si Dart no terminara a tiempo, la app oculta se cierra igualmente.
constexpr UINT_PTR kTemporizadorCierre = 0xCA1E;
constexpr UINT kMaximoAlCerrar = 30 * 1000;
constexpr UINT kMaximoSegundoPlano = 4 * 60 * 1000;
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project, bool oculta)
    : project_(project), oculta_(oculta) {}

FlutterWindow::~FlutterWindow() {}

UINT FlutterWindow::MensajeMostrar() {
  static const UINT mensaje = ::RegisterWindowMessageW(L"MisApps.Calendario.Mostrar");
  return mensaje;
}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // Desde Dart: «mostrar» (al tocar un aviso) enseña la ventana.
  canal_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "misapps/ventana",
      &flutter::StandardMethodCodec::GetInstance());
  canal_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& llamada,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> resultado) {
        if (llamada.method_name() == "mostrar") {
          Mostrar();
          resultado->Success();
        } else if (llamada.method_name() == "terminarSiOculta") {
          resultado->Success();
          // Fuera de esta llamada: cerrar la ventana destruye el motor de Flutter.
          if (oculta_) ::PostMessageW(GetHandle(), WM_TIMER, kTemporizadorCierre, 0);
        } else {
          resultado->NotImplemented();
        }
      });

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!oculta_) this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  if (oculta_) ::SetTimer(GetHandle(), kTemporizadorCierre, kMaximoSegundoPlano, nullptr);
  return true;
}

void FlutterWindow::OnDestroy() {
  canal_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::Mostrar() {
  HWND w = GetHandle();
  if (!w) return;
  oculta_ = false;
  ::KillTimer(w, kTemporizadorCierre);
  if (::IsIconic(w)) {
    ::ShowWindow(w, SW_RESTORE);
  } else {
    ::ShowWindow(w, SW_SHOW);
  }
  ::SetForegroundWindow(w);
  if (flutter_controller_) flutter_controller_->ForceRedraw();
}

void FlutterWindow::Ocultar() {
  HWND w = GetHandle();
  if (!w) return;
  oculta_ = true;
  ::ShowWindow(w, SW_HIDE);
  ::SetTimer(w, kTemporizadorCierre, kMaximoAlCerrar, nullptr);
  if (canal_) canal_->InvokeMethod("oculta", nullptr);
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == MensajeMostrar()) {
    Mostrar();
    return 0;
  }
  switch (message) {
    case WM_ENDSESSION:
      // Apagar, cerrar sesión o un instalador que necesita cerrarla: sí se cierra.
      if (wparam) ::DestroyWindow(hwnd);
      return 0;
    case WM_CLOSE:
      // Se oculta al momento y termina en cuanto sube los cambios y deja los avisos programados.
      Ocultar();
      return 0;
    case WM_TIMER:
      if (wparam != kTemporizadorCierre) break;
      ::KillTimer(hwnd, kTemporizadorCierre);
      if (oculta_) ::DestroyWindow(hwnd);
      return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
