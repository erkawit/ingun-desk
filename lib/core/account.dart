import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;

import 'link.dart';

/// Where IngUn accounts live: a Supabase project with server/account.sql.
class AccountServer {
  const AccountServer(this.url, this.key, {this.mail = false});
  final String url, key;

  /// The server can send letters, so a forgotten password can be replaced.
  final bool mail;
  Map<String, Object?> toJson() => {'url': url, 'key': key, 'mail': mail};
  static AccountServer? of(Object? j) => j is Map && j['url'] is String && j['key'] is String && Uri.tryParse('${j['url']}')?.host.isNotEmpty == true
      ? AccountServer(j['url'] as String, j['key'] as String, mail: j['mail'] == true)
      : null;
}

/// Something an app remembers for the person. For each [kind] and [key] the
/// newest one counts.
class Item {
  const Item(this.kind, this.key, this.value, this.changed, {this.gone = false});
  final String kind, key;
  final Map<String, dynamic> value;

  /// Milliseconds since 1970.
  final int changed;
  final bool gone;
  Map<String, Object?> toJson() => {'kind': kind, 'key': key, 'value': value, 'changed': changed, 'gone': gone};
  static Item? of(Object? j) => j is Map && j['kind'] is String && j['key'] is String && j['changed'] is int
      ? Item(j['kind'] as String, j['key'] as String, j['value'] is Map ? (j['value'] as Map).cast<String, dynamic>() : const {}, j['changed'] as int, gone: j['gone'] == true)
      : null;
}

/// The person who signed in. The same account serves every IngUn app; each
/// keeps its own things there under its own name.
class Account {
  Account(this.email, this._refresh);
  final String email;
  String _refresh;
  String? _access;
  DateTime _until = DateTime(0);

  Map<String, Object?> toJson() => {'email': email, 'refresh': _refresh};
  static Account? of(Object? j) => j is Map && j['email'] is String && j['refresh'] is String ? Account(j['email'] as String, j['refresh'] as String) : null;

  void _take(Map<String, dynamic> s) {
    _access = s['access_token'] as String;
    _refresh = s['refresh_token'] as String;
    _until = DateTime.now().add(Duration(seconds: (s['expires_in'] as int? ?? 3600) - 60));
  }

  static Future<Account> _enter(AccountServer at, String path, Map<String, Object?> body) async {
    final j = await _post(at, path, body) as Map<String, dynamic>;
    // The server wants the address confirmed first.
    if (j['access_token'] is! String) throw const LinkError('a.confirm');
    return Account('${(j['user'] as Map?)?['email'] ?? body['email']}', '').._take(j);
  }

  static Future<Account> signIn(AccountServer at, String email, String password) => _enter(at, 'auth/v1/token?grant_type=password', {'email': email, 'password': password});
  /// A server that sends letters has the address confirmed; the other one
  /// creates the account at once, see server/functions/signup.
  static Future<Account> signUp(AccountServer at, String email, String password) async {
    final who = {'email': email, 'password': password};
    if (at.mail) return _enter(at, 'auth/v1/signup', who);
    await _post(at, 'functions/v1/signup', who);
    return signIn(at, email, password);
  }

  /// Sends a letter with a code, for [useCode].
  static Future<void> forgot(AccountServer at, String email) => _post(at, 'auth/v1/recover', {'email': email});
  static Future<Account> useCode(AccountServer at, String email, String code, String password) async {
    final a = await _enter(at, 'auth/v1/verify', {'type': 'recovery', 'email': email, 'token': code});
    await a.setPassword(at, password);
    return a;
  }

  /// Called with every new key, which must be kept: the old one is used up.
  void Function()? onKey;
  Future<void>? _renewing;
  Future<String> _token(AccountServer at) async {
    if (_access == null || DateTime.now().isAfter(_until)) {
      await (_renewing ??= () async {
        try {
          _take(await _post(at, 'auth/v1/token?grant_type=refresh_token', {'refresh_token': _refresh}) as Map<String, dynamic>);
          onKey?.call();
        } on LinkError catch (e) {
          // Used up or taken back, for instance after a new password.
          throw LinkError(e.why == 'a.offline' || e.why == 'a.busy' ? e.why : 'a.again');
        } finally {
          _renewing = null;
        }
      }());
    }
    return _access!;
  }

  Future<List<Item>> sync(AccountServer at, String app, List<Item> mine) async {
    final j = await _post(at, 'rest/v1/rpc/sync', {'p_app': app, 'p_items': mine}, token: await _token(at));
    return [for (final x in j as List) ?Item.of(x)];
  }

  Future<void> setPassword(AccountServer at, String password) async => _post(at, 'auth/v1/user', {'password': password}, token: await _token(at), method: 'PUT');
  Future<void> delete(AccountServer at) async => _post(at, 'rest/v1/rpc/delete_account', const {}, token: await _token(at));
  Future<void> signOut(AccountServer at) async => _post(at, 'auth/v1/logout?scope=local', const {}, token: await _token(at));

  /// The number of this machine, see desk_claim in server/account.sql.
  static Future<String> claim(AccountServer at, {required String proof, required String wanted}) async =>
      '${await _post(at, 'rest/v1/rpc/desk_claim', {'p_proof': proof, 'p_want': int.parse(wanted)})}';

  static Future<Object?> _post(AccountServer at, String path, Map<String, Object?> body, {String? token, String method = 'POST'}) async {
    final c = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = 'IngUn-Desk';
    try {
      final q = await c.openUrl(method, Uri.parse('${at.url}/$path'));
      q.headers
        ..set('apikey', at.key)
        ..contentType = ContentType.json;
      if (token != null) q.headers.set('Authorization', 'Bearer $token');
      final bytes = utf8.encode(jsonEncode(body));
      q
        ..contentLength = bytes.length
        ..add(bytes);
      final r = await q.close().timeout(const Duration(seconds: 20));
      final text = await utf8.decodeStream(r).timeout(const Duration(seconds: 20));
      if (r.statusCode < 300) return text.isEmpty ? null : jsonDecode(text);
      throw LinkError(_why(r.statusCode, text));
    } on LinkError {
      rethrow;
    } catch (e) {
      debugPrint('account: $e');
      throw const LinkError('a.offline');
    } finally {
      c.close(force: true);
    }
  }

  static String _why(int status, String text) {
    var code = '';
    try {
      if (jsonDecode(text) case final Map<dynamic, dynamic> j) code = '${j['error_code'] ?? j['code'] ?? ''}';
    } on FormatException {
      // Not from Supabase itself.
    }
    debugPrint('account: $status $code');
    return switch (code) {
      'invalid_credentials' => 'a.wrong',
      'user_already_exists' || 'email_exists' => 'a.exists',
      'email_not_confirmed' => 'a.confirm',
      'weak_password' => 'a.weak',
      'same_password' => 'a.same',
      'email_address_invalid' || 'validation_failed' => 'a.email',
      'otp_expired' => 'a.badCode',
      _ => status == 429 || status >= 500 ? 'a.busy' : 'a.failed',
    };
  }
}
