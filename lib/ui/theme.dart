// The layout rules are IngUn Explorer's; the colours come from this app's logo.
import 'package:material_ui/material_ui.dart';

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final accent = dark ? const Color(0xFF3FE39A) : const Color(0xFF08804F);
  final cs = ColorScheme.fromSeed(seedColor: const Color(0xFF08804F), brightness: b).copyWith(
    primary: accent,
    onPrimary: dark ? const Color(0xFF03261A) : Colors.white,
    surface: dark ? const Color(0xFF141D24) : Colors.white,
    surfaceContainerLow: dark ? const Color(0xFF0D141A) : const Color(0xFFF3F8F5),
    surfaceContainer: dark ? const Color(0xFF1A252D) : const Color(0xFFF3F8F5),
    surfaceContainerHigh: dark ? const Color(0xFF202D36) : Colors.white,
    surfaceContainerHighest: dark ? const Color(0xFF2A3942) : const Color(0xFFE3EEE8),
    onSurface: dark ? const Color(0xFFE6F0EC) : const Color(0xFF0B1433),
    onSurfaceVariant: dark ? const Color(0xFF9DB1AC) : const Color(0xFF50635E),
    outlineVariant: dark ? const Color(0xFF283740) : const Color(0xFFD5E4DC),
  );
  return ThemeData(
    colorScheme: cs,
    fontFamily: 'Anuphan',
    brightness: b,
    scaffoldBackgroundColor: cs.surfaceContainerLow,
    splashFactory: NoSplash.splashFactory,
    dividerTheme: DividerThemeData(color: cs.outlineVariant, space: 1, thickness: 1),
    tooltipTheme: const TooltipThemeData(waitDuration: Duration(milliseconds: 500)),
    popupMenuTheme: PopupMenuThemeData(
      color: cs.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: cs.outlineVariant)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: cs.surfaceContainerHigh,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating, width: 420),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: cs.surfaceContainerLow,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: cs.outlineVariant)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: cs.outlineVariant)),
    ),
  );
}


/// The panel beside the installer's text, in the logo's green.
const stageLight = Color(0xFF0B7F57), stageDark = Color(0xFF0A2B3A);

IconData systemIcon(String os) => switch (os) {
      'windows' => Icons.desktop_windows_outlined,
      'macos' => Icons.laptop_mac,
      'linux' => Icons.computer,
      'android' => Icons.phone_android,
      _ => Icons.devices_other,
    };
