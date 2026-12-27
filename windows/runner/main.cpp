#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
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

  // Started with the computer: only the icon beside the clock shows.
  const bool hidden = std::find(command_line_arguments.begin(), command_line_arguments.end(), "--hidden") != command_line_arguments.end();
  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, !hidden);
  // In the middle, and never larger than the screen has room for.
  RECT area{0, 0, 1080, 720};
  ::SystemParametersInfo(SPI_GETWORKAREA, 0, &area, 0);
  const double scale = ::GetDpiForSystem() / 96.0;
  const int room_x = static_cast<int>((area.right - area.left) / scale);
  const int room_y = static_cast<int>((area.bottom - area.top) / scale);
  const int width = std::min(1080, room_x), height = std::min(720, room_y);
  Win32Window::Point origin(static_cast<int>(area.left / scale) + (room_x - width) / 2,
                            static_cast<int>(area.top / scale) + (room_y - height) / 2);
  Win32Window::Size size(width, height);
  if (!window.Create(L"IngUn Desk", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
