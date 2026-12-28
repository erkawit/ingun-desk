import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:ffi/ffi.dart';

import 'native.dart';

/// What this computer or phone is known by, best first. It lives in the
/// hardware or the system and not with the app, so a new installation finds
/// the same again:
///   Windows  the main board's number, else the one of this Windows
///   macOS    the hardware UUID
///   Linux    the board's serial number where there is one, else machine-id
///   Android  ANDROID_ID, the same for as long as the app has the same signer
/// Tests give their own with INGUN_DESK_MACHINE.
Future<List<Machine>> findMachine() async {
  final given = Platform.environment['INGUN_DESK_MACHINE'];
  if (given != null) return [Machine(given)];
  final l = switch (Platform.operatingSystem) {
    'windows' => [boardNumber(_firmware()), await _run('reg', ['query', r'HKLM\SOFTWARE\Microsoft\Cryptography', '/v', 'MachineGuid', '/reg:64'], RegExp(r'REG_SZ\s+(\S+)'))],
    'macos' => [await _run('/usr/sbin/ioreg', ['-rd1', '-c', 'IOPlatformExpertDevice'], RegExp(r'"IOPlatformUUID" = "([^"]+)"'))],
    'linux' => [_text('/sys/firmware/devicetree/base/serial-number'), _text('/etc/machine-id') ?? _text('/var/lib/dbus/machine-id')],
    'android' => [await Native.call<String>('machine')],
    _ => const <String?>[],
  };
  return [
    for (final x in l)
      if (x != null && x.length >= 8) Machine(x),
  ];
}

/// One such number. Only what is computed from it is ever kept or sent.
class Machine {
  Machine(String number) : _number = number.trim().toLowerCase();
  final String _number;
  String _hash(String use) => '${sha256.convert(utf8.encode('ingun-desk:$use:$_number'))}';

  /// Tells whether kept settings belong to this machine or were copied.
  late final String mark = _hash('mark').substring(0, 32);

  /// Shows the register that this machine is the one it knows.
  late final String proof = _hash('proof');

  /// Ten digits, always the same ones for this machine.
  late final String id = '${1000000000 + (BigInt.parse(_hash('id'), radix: 16) % BigInt.from(9000000000)).toInt()}';
}

String? _text(String path) {
  try {
    final s = File(path).readAsStringSync().replaceAll(RegExp(r'[\x00\s]'), '');
    return RegExp(r'^0*$').hasMatch(s) || s == 'uninitialized' ? null : s;
  } on FileSystemException {
    return null;
  }
}

Future<String?> _run(String program, List<String> args, RegExp find) async {
  try {
    return find.firstMatch('${(await Process.run(program, args).timeout(const Duration(seconds: 5))).stdout}')?[1];
  } catch (_) {
    return null;
  }
}

/// The tables that the maker of the board wrote (SMBIOS).
Uint8List _firmware() {
  final get = DynamicLibrary.open('kernel32.dll')
      .lookupFunction<Uint32 Function(Uint32, Uint32, Pointer<Uint8>, Uint32), int Function(int, int, Pointer<Uint8>, int)>('GetSystemFirmwareTable');
  const smbios = 0x52534D42;
  final n = get(smbios, 0, nullptr, 0);
  if (n == 0) return Uint8List(0);
  final p = malloc<Uint8>(n);
  try {
    return Uint8List.fromList(p.asTypedList(get(smbios, 0, p, n).clamp(0, n)));
  } finally {
    malloc.free(p);
  }
}

/// The UUID with the serial numbers of the computer and its board, as cheap
/// boards share one UUID; null if the maker left the UUID out.
String? boardNumber(Uint8List raw) {
  String? uuid;
  final serials = <String>[];
  // After eight bytes of its own, Windows gives one structure after another.
  for (var at = 8; at + 4 <= raw.length;) {
    final type = raw[at], length = raw[at + 1];
    if (length < 4 || at + length > raw.length) break;
    final words = <String>[];
    var end = at + length;
    while (end < raw.length && raw[end] != 0) {
      final from = end;
      while (end < raw.length && raw[end] != 0) {
        end++;
      }
      words.add(latin1.decode(raw.sublist(from, end)).trim());
      end++;
    }
    if (words.isEmpty) end++;
    if ((type == 1 || type == 2) && length >= 8) {
      final n = raw[at + 7];
      serials.add(n > 0 && n <= words.length ? words[n - 1] : '');
    }
    if (type == 1 && length >= 24) uuid = [for (final b in raw.sublist(at + 8, at + 24)) b.toRadixString(16).padLeft(2, '0')].join();
    if (type == 127) break;
    at = end + 1;
  }
  // All alike means none; the other is what one maker of boards never changed.
  if (uuid == null || RegExp(r'^(..)\1*$').hasMatch(uuid) || uuid.contains('0006000700080009')) return null;
  return [uuid, ...serials].join('|');
}
