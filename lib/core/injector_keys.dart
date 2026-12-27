/// USB codes of the keys that the app names itself.
abstract final class Usb {
  static const control = 0x700e0, shift = 0x700e1, alt = 0x700e2, meta = 0x700e3;
  static const escape = 0x70029, tab = 0x7002b, enter = 0x70028, backspace = 0x7002a, delete = 0x7004c, space = 0x7002c, printScreen = 0x70046;
  static const left = 0x70050, right = 0x7004f, up = 0x70052, down = 0x70051, home = 0x7004a, end = 0x7004d, pageUp = 0x7004b, pageDown = 0x7004e;

  /// A to Z.
  static int letter(String c) => 0x70004 + c.toLowerCase().codeUnitAt(0) - 97;

  /// F1 to F12.
  static int f(int n) => 0x70039 + n;
}
