#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include "flutter_window.h"
#ifndef MASIRO_NO_WEBVIEW
#include "webview_cef/webview_cef_plugin_c_api.h"
#endif
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
#ifndef MASIRO_NO_WEBVIEW
  // CEF sub-processes must be dispatched before the Flutter runner starts.
  int cef_exit_code = initCEFProcesses(instance);
  if (cef_exit_code >= 0) {
    return cef_exit_code;
  }
#endif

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

  FlutterWindow window(project);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  // The window title is the app name written as universal character names so
  // it does not depend on the source file encoding.
  if (!window.Create(L"\u771f\u767d\u840c", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
#ifndef MASIRO_NO_WEBVIEW
    handleWndProcForCEF(msg.hwnd, msg.message, msg.wParam, msg.lParam);
#endif
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
