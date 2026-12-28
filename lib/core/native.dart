import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';

/// What only the system's own language can do: Android's screen service and
/// gestures, and the Wayland portal.
abstract final class Native {
  static const _c = MethodChannel('ingun/native');

  /// Calls that come from the system.
  static final _events = StreamController<(String, Map<Object?, Object?>)>.broadcast();
  static Stream<(String, Map<Object?, Object?>)> get events => _events.stream;

  static void init() => _c.setMethodCallHandler((m) async => _events.add((m.method, (m.arguments as Map<Object?, Object?>?) ?? const {})));

  static Future<T?> call<T>(String what, [Map<String, Object?>? args]) async {
    try {
      return await _c.invokeMethod<T>(what, args);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (e) {
      debugPrint('native $what: ${e.message}');
      return null;
    }
  }

  /// Without waiting for it.
  static void send(String what, [Map<String, Object?>? args]) => unawaited(call<void>(what, args));
}
