import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/export.dart' show ECCurve_secp256r1, ECPoint, HMac, KeyParameter, PBKDF2KeyDerivator, Pbkdf2Parameters, SHA256Digest, AEADParameters, GCMBlockCipher, AESEngine;

/// SPAKE2 over P-256 (RFC 9382): both sides prove that they know the same
/// password and get a shared key. Somebody in between learns nothing to guess
/// the password with, and gets one guess for each connection.
class Spake2 {
  Spake2(this.w, {required this.controller, BigInt? secret}) : _x = secret ?? _random() {
    final own = controller ? _m : _n;
    share = Uint8List.fromList((_mul(_g, _x) + _mul(own, w))!.getEncoded(false));
  }

  static final _curve = ECCurve_secp256r1();
  static final ECPoint _g = _curve.G;
  static final BigInt _order = _curve.n;
  static final ECPoint _m = _curve.curve.decodePoint(_hex('02886e2f97ace46e55ba9dd7242579f2993b64e16ef3dcab95afd497333d8fa12f'))!;
  static final ECPoint _n = _curve.curve.decodePoint(_hex('03d8bbd6c639c62937b04d997f38c3770719c629d7014d49a24b4f98baa1292b49'))!;

  /// The password as a number, see [passwordKey].
  final BigInt w;
  final bool controller;
  final BigInt _x;

  /// What the other side needs.
  late final Uint8List share;

  static ECPoint _mul(ECPoint p, BigInt k) => k == BigInt.zero ? _curve.curve.infinity! : (p * k)!;

  static BigInt _random() => _number(randomBytes(40)) % (_order - BigInt.one) + BigInt.one;

  /// The raw shared point; throws [FormatException] for a share that is none.
  Uint8List shared(Uint8List other) {
    ECPoint? p;
    try {
      if (other.length == 65) p = _curve.curve.decodePoint(other);
    } catch (_) {
      // Reported below.
    }
    if (p == null || p.isInfinity || !_onCurve(p)) throw const FormatException('Not a point');
    final k = (p + -_mul(controller ? _n : _m, w))!;
    if (k.isInfinity) throw const FormatException('Not a point');
    final out = _mul(k, _x);
    if (out.isInfinity) throw const FormatException('Not a point');
    return Uint8List.fromList(out.getEncoded(false));
  }

  static bool _onCurve(ECPoint p) {
    final x = p.x!, y = p.y!, c = _curve.curve;
    return y * y == x * x * x + c.a! * x + c.b!;
  }
}

BigInt _number(List<int> b) => b.fold(BigInt.zero, (n, x) => (n << 8) | BigInt.from(x));
Uint8List _hex(String s) => Uint8List.fromList([for (var i = 0; i < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);

final _secure = Random.secure();
Uint8List randomBytes(int n) => Uint8List.fromList(List.generate(n, (_) => _secure.nextInt(256)));
String randomToken([int bytes = 16]) => base64Url.encode(randomBytes(bytes)).replaceAll('=', '');

/// A password for the device [id] as SPAKE2 uses it. Slow on purpose, for
/// copies of the settings file; run it with compute.
String passwordKey((String password, String id) a) {
  final d = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))..init(Pbkdf2Parameters(utf8.encode('ingun-desk:${a.$2}'), 20000, 40));
  final n = _number(d.process(utf8.encode(a.$1))) % ECCurve_secp256r1().n;
  return n.toRadixString(16).padLeft(64, '0');
}

/// Whether a password that stays would be among the first that somebody tries.
bool easyPassword(String s) {
  final t = s.toLowerCase();
  if (t.length < 8 || t.split('').toSet().length < 5) return true;
  // Only digits are mostly a birthday or a telephone number.
  if (RegExp(r'^\d+$').hasMatch(t) && t.length < 14) return true;
  // A row on the keyboard or a common word, with a little around it.
  const known = ['password', 'passw0rd', 'p@ssw0rd', 'p@ssword', 'qwertyuiop', 'qwerty', 'asdfghjkl', 'asdf', 'zxcvbnm', 'abcdefgh', 'abcd', 'abc', 'iloveyou', 'welcome', 'admin', 'letmein', 'thailand', 'ingun', 'desk', '1234567890', '123456789', '12345678', '1234567', '123456', '12345', '1234', '123'];
  var left = t.replaceAll(RegExp(r'[^\p{L}\p{M}\d@]', unicode: true), '');
  for (final k in known) {
    left = left.replaceAll(k, '');
  }
  return left.length < 4;
}

/// No password: the person at the other device is asked instead.
final BigInt noPassword = _number(sha256.convert(utf8.encode('ingun-desk:ask')).bytes) % ECCurve_secp256r1().n;

Uint8List hkdf(List<int> key, String info, int length) {
  final prk = Hmac(sha256, List.filled(32, 0)).convert(key).bytes;
  final out = BytesBuilder();
  var t = <int>[];
  for (var i = 1; out.length < length; i++) {
    t = Hmac(sha256, prk).convert([...t, ...utf8.encode(info), i]).bytes;
    out.add(t);
  }
  return Uint8List.sublistView(out.takeBytes(), 0, length);
}

bool sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var d = 0;
  for (var i = 0; i < a.length; i++) {
    d |= a[i] ^ b[i];
  }
  return d == 0;
}

/// The keys that come out of one handshake.
class Keys {
  Keys(List<int> transcript, {required bool controller})
      : _out = hkdf(transcript, controller ? 'c2h' : 'h2c', 32),
        _in = hkdf(transcript, controller ? 'h2c' : 'c2h', 32),
        confirm = hkdf(transcript, 'confirm', 32),
        code = (_number(hkdf(transcript, 'code', 8)) % BigInt.from(1000000)).toString().padLeft(6, '0');

  final Uint8List _out, _in;

  /// The controller sends this to prove that it has the same keys.
  final Uint8List confirm;

  /// Six digits that both people can compare.
  final String code;
  int _sent = 0, _seen = 0;

  static Uint8List _crypt(bool seal, Uint8List key, int count, Uint8List data) {
    final nonce = Uint8List(12)..buffer.asByteData().setUint64(4, count);
    return (GCMBlockCipher(AESEngine())..init(seal, AEADParameters(KeyParameter(key), 128, nonce, Uint8List(0)))).process(data);
  }

  Map<String, Object?> seal(Map<String, Object?> m) {
    final n = ++_sent;
    return {'n': n, 'd': base64.encode(_crypt(true, _out, n, utf8.encode(jsonEncode(m))))};
  }

  /// Null for anything forged, repeated or out of order.
  Map<String, dynamic>? open(Map<dynamic, dynamic> m) {
    final n = m['n'], d = m['d'];
    if (n is! int || d is! String || n <= _seen) return null;
    try {
      final j = jsonDecode(utf8.decode(_crypt(false, _in, n, base64.decode(d))));
      _seen = n;
      return j is Map<String, dynamic> ? j : null;
    } catch (_) {
      return null;
    }
  }
}
