#ifndef RUNNER_PORTAL_H_
#define RUNNER_PORTAL_H_

#include <flutter_linux/flutter_linux.h>

// The other half of lib/core/input/portal.dart: mouse and keyboard on Wayland
// through org.freedesktop.portal.RemoteDesktop.
void portal_register(FlBinaryMessenger* messenger);

#endif  // RUNNER_PORTAL_H_
