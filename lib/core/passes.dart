import 'pake.dart';
import 'session.dart';

/// Lets one controller come back by itself when its connection breaks, to
/// what it was allowed before and nothing more.
class Pass {
  Pass(this.text, this.key, this.session, this.before);

  /// What the controller is told, and the same as [passwordKey].
  final String text;
  final BigInt key;

  /// The connection that it belongs to.
  final Session session;

  /// The one that this connection itself came with.
  final Pass? before;
  DateTime _until = DateTime.now().add(const Duration(hours: 24));
}

class Passes {
  final _all = <Pass>[];

  void add(Pass p) => _all.add(p);

  /// The one that opens the door now. One at a time; the newest is the one
  /// that may be needed.
  Pass? get newest {
    _all.removeWhere((p) => DateTime.now().isAfter(p._until));
    return _all.lastOrNull;
  }

  Pass? find(BigInt? key) => _all.where((p) => p.key == key).firstOrNull;

  /// The controller has its new pass by now.
  void arrived(Pass p) => _all.remove(p.before);

  /// The connection broke: there is a little time to come back.
  void broke(Pass p) => p._until = DateTime.now().add(const Duration(minutes: 3));

  /// Somebody ended it, so neither this pass nor an earlier one opens again.
  void ended(Pass p) {
    for (Pass? x = p; x != null; x = x.before) {
      _all.remove(x);
    }
  }
}
