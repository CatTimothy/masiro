#ifndef MASIRO_NO_WEBVIEW
#include <webview_cef/webview_cef_plugin.h>
#endif
#include "my_application.h"

int main(int argc, char** argv) {
#ifndef MASIRO_NO_WEBVIEW
  int exit_code = initCEFProcesses(argc, argv);
  if (exit_code >= 0) {
    return exit_code;
  }
#endif
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
