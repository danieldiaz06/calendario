#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // «--segundo-plano»: al iniciar Windows, sin ventana: sincroniza, programa los avisos y termina.
  // «-Embedding»: la abre Windows al tocar un aviso; se enseña solo si se ha tocado el aviso.
  const bool segundo_plano =
      command_line != nullptr && (wcsstr(command_line, L"--segundo-plano") != nullptr ||
                                  wcsstr(command_line, L"-Embedding") != nullptr);

  // Una sola copia: si ya está abierta (quizá oculta), se enseña esa y esta termina.
  HANDLE instancia = ::CreateMutexW(nullptr, TRUE, L"Local\\MisApps.Calendario");
  if (instancia != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    if (!segundo_plano) {
      HWND otra = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"Calendario");
      if (otra != nullptr) {
        ::AllowSetForegroundWindow(ASFW_ANY);
        ::PostMessageW(otra, FlutterWindow::MensajeMostrar(), 0, 0);
      }
    }
    ::CloseHandle(instancia);
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, segundo_plano);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1200, 800);
  if (!window.Create(L"Calendario", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  if (instancia != nullptr) ::CloseHandle(instancia);
  return EXIT_SUCCESS;
}
