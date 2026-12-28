import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;

import 'account.dart';
import 'meet.dart';

/// Product site. It also tells the app where the meeting server is, so that
/// it can move without a new version of the app.
const website = 'https://ingun-desk.vercel.app';
const repository = 'https://github.com/erkawit/ingun-desk';

/// How devices reach each other. What passes through the meeting server is
/// sealed between the two devices. The account server sees the password of the
/// account, so only the website may name another one, over a safe line.
class Config {
  const Config(this.meet, this.ice, [this.account]);
  final MeetServer meet;

  /// STUN tells a device its own address; TURN passes pictures on where two
  /// networks do not allow a direct way.
  final List<Map<String, dynamic>> ice;

  /// Accounts and the register of numbers; null = not offered.
  final AccountServer? account;

  static const standard = Config(
    MeetServer('https://daflasetwiuabuqmjprn.supabase.co', 'sb_publishable_52kgVYKLmhk_bJwV7hZspQ_DzjDO6mC'),
    [
      {'urls': ['stun:stun.cloudflare.com:3478', 'stun:stun.l.google.com:19302']},
    ],
    AccountServer('https://jyqzeqbldhkpquamxilg.supabase.co', 'sb_publishable_mhwahpWUvKDYvfcFXMjRnQ_7LAoDBcB'),
  );

  Map<String, Object?> toJson() => {'url': meet.url, 'key': meet.key, 'ice': ice, 'account': ?account?.toJson()};

  /// Null unless [j] is complete.
  static Config? of(Object? j) {
    if (j is! Map) return null;
    final url = j['url'], key = j['key'], ice = j['ice'];
    if (url is! String || key is! String || ice is! List || Uri.tryParse(url)?.host.isEmpty != false) return null;
    return Config(MeetServer(url, key), [for (final i in ice.whereType<Map<dynamic, dynamic>>()) i.cast<String, dynamic>()], AccountServer.of(j['account']) ?? standard.account);
  }

  /// What the website says now; null without an answer.
  static Future<Config?> fetch([String site = website]) async {
    final c = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..userAgent = 'IngUn-Desk';
    try {
      final r = await (await c.getUrl(Uri.parse('$site/api/config'))).close().timeout(const Duration(seconds: 8));
      if (r.statusCode != 200) return null;
      final said = of(jsonDecode(await utf8.decodeStream(r).timeout(const Duration(seconds: 8))));
      return said == null || !said.meet.url.startsWith('https://') || said.account?.url.startsWith('https://') == false ? null : said;
    } catch (e) {
      debugPrint('config: $e');
      return null;
    } finally {
      c.close(force: true);
    }
  }
}
