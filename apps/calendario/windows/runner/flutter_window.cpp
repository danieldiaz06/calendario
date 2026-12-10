#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <shellapi.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {
constexpr UINT kMensajeBandeja = WM_APP + 1;
constexpr UINT kIdIcono = 1;
constexpr UINT kOrdenAbrir = 1001;
constexpr UINT kOrdenSalir = 1002;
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

  PonerIconoBandeja();
  return true;
}

void FlutterWindow::OnDestroy() {
  QuitarIconoBandeja();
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
}

void FlutterWindow::PonerIconoBandeja() {
  HWND w = GetHandle();
  if (!w) return;
  NOTIFYICONDATAW datos = {};
  datos.cbSize = sizeof(datos);
  datos.hWnd = w;
  datos.uID = kIdIcono;
  datos.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  datos.uCallbackMessage = kMensajeBandeja;
  datos.hIcon = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandle(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON), 0));
  wcscpy_s(datos.szTip, L"Calendario: avisos activos");
  icono_puesto_ = ::Shell_NotifyIconW(NIM_ADD, &datos) == TRUE;
}

void FlutterWindow::QuitarIconoBandeja() {
  if (!icono_puesto_) return;
  NOTIFYICONDATAW datos = {};
  datos.cbSize = sizeof(datos);
  datos.hWnd = GetHandle();
  datos.uID = kIdIcono;
  ::Shell_NotifyIconW(NIM_DELETE, &datos);
  icono_puesto_ = false;
}

void FlutterWindow::MenuBandeja() {
  HWND w = GetHandle();
  HMENU menu = ::CreatePopupMenu();
  if (!menu) return;
  ::AppendMenuW(menu, MF_STRING, kOrdenAbrir, L"Abrir Calendario");
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kOrdenSalir, L"Salir (sin avisos en el PC)");
  ::SetMenuDefaultItem(menu, kOrdenAbrir, FALSE);
  POINT p;
  ::GetCursorPos(&p);
  // Necesario para que el menú se cierre al pulsar fuera.
  ::SetForegroundWindow(w);
  const UINT orden = ::TrackPopupMenu(menu, TPM_RETURNCMD | TPM_RIGHTBUTTON | TPM_NONOTIFY,
                                      p.x, p.y, 0, w, nullptr);
  ::DestroyMenu(menu);
  if (orden == kOrdenAbrir) {
    Mostrar();
  } else if (orden == kOrdenSalir) {
    ::DestroyWindow(w);
  }
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  static const UINT barra_creada = ::RegisterWindowMessageW(L"TaskbarCreated");

  if (message == MensajeMostrar()) {
    Mostrar();
    return 0;
  }
  if (message == barra_creada) {
    // El explorador se ha reiniciado: hay que volver a poner el icono.
    icono_puesto_ = false;
    PonerIconoBandeja();
    return 0;
  }
  switch (message) {
    case WM_ENDSESSION:
      // Apagar, cerrar sesión o un instalador que necesita cerrarla: sí se cierra.
      if (wparam) ::DestroyWindow(hwnd);
      return 0;
    case WM_CLOSE:
      // Cerrar la ventana no cierra la app: sigue avisando desde la bandeja.
      Ocultar();
      return 0;
    case kMensajeBandeja:
      switch (LOWORD(lparam)) {
        case WM_LBUTTONUP:
        case WM_LBUTTONDBLCLK:
          Mostrar();
          return 0;
        case WM_RBUTTONUP:
        case WM_CONTEXTMENU:
          MenuBandeja();
          return 0;
      }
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
