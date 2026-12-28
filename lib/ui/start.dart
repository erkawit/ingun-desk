import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/input/injector.dart';
import '../core/input/mac.dart';
import '../core/lan.dart';
import '../core/link.dart';
import '../core/meet.dart';
import '../core/pake.dart' show easyPassword;
import '../core/session.dart';
import '../desktop.dart';
import '../i18n.dart';
import '../state.dart';
import 'account.dart';
import 'home.dart';
import 'theme.dart';

/// This device's ID, the box to reach another one, and the known devices.
class StartPage extends StatelessWidget {
  const StartPage({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 24), children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 980),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final h in app.hosts)
                  if (h.phase != Phase.waiting)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Panel(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4), child: HostRow(h)),
                    ),
                _SystemPermissions(),
                LayoutBuilder(builder: (context, box) {
                  if (!canHost) return _Control();
                  final a = _ThisDevice(), b = _Control();
                  if (box.maxWidth < 640) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [b, const SizedBox(height: 12), a]);
                  return IntrinsicHeight(
                    child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Expanded(child: a), const SizedBox(width: 12), Expanded(child: b)]),
                  );
                }),
                const SizedBox(height: 22),
                _Devices(),
              ]),
            ),
          ),
        ]),
      );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.padding = const EdgeInsets.all(20)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: cs.outlineVariant)),
      child: Material(type: MaterialType.transparency, child: Padding(padding: padding, child: child)),
    );
  }
}

class _ThisDevice extends StatefulWidget {
  @override
  State<_ThisDevice> createState() => _ThisDeviceState();
}

class _ThisDeviceState extends State<_ThisDevice> {
  bool _seen = true;

  void _copy(String text) {
    unawaited(Clipboard.setData(ClipboardData(text: text)));
    app.say('copied');
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final small = TextStyle(fontSize: 13, color: cs.onSurfaceVariant);
    final (color, text) = !app.open
        ? (cs.outline, tr('openOff'))
        : app.online
            ? (const Color(0xFF2FA36B), tr('openOn'))
            : (const Color(0xFFE0A030), tr('lanOnly'));
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: 48,
          child: Row(children: [
            Expanded(child: Text(tr('thisDevice'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))),
            Switch(value: app.open, onChanged: (v) => app.change(() => app.open = v)),
          ]),
        ),
        Row(children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: small)),
        ]),
        const SizedBox(height: 16),
        Text(tr('yourId'), style: small),
        Row(children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SelectableText(spaced(app.id), style: TextStyle(fontSize: 34, height: 1.25, fontWeight: FontWeight.w700, color: app.open ? cs.primary : cs.outline, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ),
          IconButton(tooltip: tr('copy'), iconSize: 19, onPressed: () => _copy(app.id), icon: const Icon(Icons.copy)),
        ]),
        const SizedBox(height: 10),
        Text(tr('oncePassword'), style: small),
        Row(children: [
          Flexible(child: SelectableText(_seen ? app.oncePassword : '••••••', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600, letterSpacing: 1.5))),
          const SizedBox(width: 6),
          IconButton(tooltip: tr(_seen ? 'hide' : 'show'), iconSize: 19, onPressed: () => setState(() => _seen = !_seen), icon: Icon(_seen ? Icons.visibility_off_outlined : Icons.visibility_outlined)),
          IconButton(tooltip: tr('newPassword'), iconSize: 19, onPressed: () => unawaited(app.freshPassword()), icon: const Icon(Icons.refresh)),
        ]),
        const SizedBox(height: 10),
        Text(tr('ownPassword'), style: small),
        Row(children: [
          if (app.alwaysKey != null) const Padding(padding: EdgeInsets.only(right: 8), child: Icon(Icons.check_circle, size: 19, color: Color(0xFF2FA36B))),
          Expanded(child: Text(tr(app.alwaysKey == null ? 'ownPasswordOff' : 'ownPasswordOn'), style: const TextStyle(fontSize: 14))),
          const SizedBox(width: 8),
          FilledButton.tonal(onPressed: () => unawaited(choosePassword(context)), child: Text(tr(app.alwaysKey == null ? 's.set' : 's.changePw'))),
        ]),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: () => _copy('IngUn Desk\nID: ${spaced(app.id)}\n${tr('password')}: ${app.oncePassword}'),
          icon: const Icon(Icons.ios_share, size: 18),
          label: Text(tr('copyBoth')),
        ),
      ]),
    );
  }
}

class _Control extends StatefulWidget {
  @override
  State<_Control> createState() => _ControlState();
}

class _ControlState extends State<_Control> {
  final _text = TextEditingController(), _pw = TextEditingController();
  @override
  void dispose() {
    _text.dispose();
    _pw.dispose();
    super.dispose();
  }

  void _go({bool files = false}) {
    if (readTarget(_text.text) == null) return app.say('badTarget');
    unawaited(startConnection(context, _text.text, files: files, password: _pw.text.trim()));
    _pw.clear();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(height: 48, child: Align(alignment: Alignment.centerLeft, child: Text(tr('control'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)))),
        Text(tr('controlHint'), style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
        const SizedBox(height: 18),
        TextField(
          controller: _text,
          onSubmitted: (_) => _go(),
          autocorrect: false,
          enableSuggestions: false,
          inputFormatters: [_Spaces()],
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
          decoration: InputDecoration(hintText: tr('target'), contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14)),
        ),
        const SizedBox(height: 10),
        SecretField(controller: _pw, label: tr('passwordOr'), onSubmitted: (_) => _go()),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _go,
          style: FilledButton.styleFrom(minimumSize: const Size(0, 50), textStyle: const TextStyle(fontFamily: 'Anuphan', fontSize: 16, fontWeight: FontWeight.w600)),
          icon: const Icon(Icons.screen_share_outlined, size: 20),
          label: Text(tr('connect')),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => _go(files: true),
          style: TextButton.styleFrom(minimumSize: const Size(0, 46)),
          icon: const Icon(Icons.folder_copy_outlined, size: 19),
          label: Text(tr('filesOnly')),
        ),
      ]),
    );
  }
}

/// Groups the digits of an ID while it is typed.
class _Spaces extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue now) {
    final digits = now.text.replaceAll(' ', '');
    if (!RegExp(r'^\d{1,10}$').hasMatch(digits) || now.selection.end != now.text.length) return now;
    final t = spaced(digits);
    return TextEditingValue(text: t, selection: TextSelection.collapsed(offset: t.length));
  }
}

/// What macOS, Android or a Linux desktop wants the person to allow first.
class _SystemPermissions extends StatefulWidget {
  @override
  State<_SystemPermissions> createState() => _SystemPermissionsState();
}

class _SystemPermissionsState extends State<_SystemPermissions> with WidgetsBindingObserver {
  bool _screen = true, _control = true;
  Injector? _input;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    if (!Platform.isMacOS && !Platform.isLinux) return;
    WidgetsBinding.instance.addObserver(this);
    try {
      _input = Injector.create();
    } catch (_) {
      // Nothing to ask for.
    }
    unawaited(_look());
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => unawaited(_look()));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) unawaited(_look());
  }

  Future<void> _look() async {
    final c = await _input?.allowed ?? true, s = !Platform.isMacOS || MacInjector.canSee();
    if (mounted && (c != _control || s != _screen)) {
      setState(() {
        _control = c;
        _screen = s;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _input?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!app.open || (_screen && _control)) return const SizedBox();
    final cs = Theme.of(context).colorScheme;
    Widget one(IconData i, String title, String hint, VoidCallback f) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Panel(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(children: [
              Icon(i, color: const Color(0xFFE0A030)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(hint, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
                ]),
              ),
              const SizedBox(width: 10),
              FilledButton.tonal(onPressed: f, child: Text(tr('allow'))),
            ]),
          ),
        );
    return Column(children: [
      if (!_screen)
        one(Icons.monitor, tr('needScreen'), tr('needScreenHint'), () {
          MacInjector.canSee(ask: true);
          unawaited(Process.run('/usr/bin/open', ['x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture']));
        }),
      if (!_control) one(Icons.mouse_outlined, tr('needControl'), tr('needControl.$systemName'), () => unawaited(_input!.ask().then((_) => _look()))),
    ]);
  }
}

// ---- Known devices and those on the network

class _Devices extends StatefulWidget {
  @override
  State<_Devices> createState() => _DevicesState();
}

class _DevicesState extends State<_Devices> {
  var _near = <LanDevice>[];
  bool _looking = false;
  final _online = <String>{};

  @override
  void initState() {
    super.initState();
    unawaited(_look());
    app.meet.addListener(_askAll);
    _askAll();
  }

  @override
  void dispose() {
    app.meet.removeListener(_askAll);
    super.dispose();
  }

  bool _asked = false;

  /// Marks the devices that can be reached; only a few, to go easy on the
  /// meeting server.
  void _askAll() {
    if (_asked || !app.meet.online) return;
    _asked = true;
    final l = [...app.peers.where((x) => x.favorite), ...app.peers.where((x) => !x.favorite)].take(8).toList();
    unawaited(() async {
      for (final x in l) {
        if (!mounted) return;
        if (x.address == null && await isOnline(app.meet, x.id) && mounted) setState(() => _online.add(x.id));
      }
    }());
  }

  Future<void> _look() async {
    if (_looking) return;
    setState(() => _looking = true);
    final found = <LanDevice>[];
    await for (final d in findLan()) {
      if (d.id == app.id || d.os == 'android') continue;
      found.add(d);
      if (mounted) setState(() => _near = List.of(found));
    }
    if (mounted) {
      setState(() {
        _looking = false;
        _near = found;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget title(String t, [Widget? action]) => SizedBox(
          height: 44,
          child: Row(children: [Expanded(child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))), ?action]),
        );
    Widget empty(String t) => Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(t, style: TextStyle(fontSize: 13.5, color: cs.onSurfaceVariant)));
    // Phones were reached with version 1.0.0; now they only control others.
    final known = app.peers.where((x) => x.os != 'android');
    final fav = known.where((x) => x.favorite).toList(), recent = known.where((x) => !x.favorite).where((x) => !app.mine.any((m) => m.id == x.id)).take(24).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (fav.isNotEmpty) ...[title(tr('favorites')), _grid([for (final x in fav) _peer(x)])],
      if (app.mine.isNotEmpty) ...[title(tr('a.mine')), _grid([for (final x in app.mine) _peer(app.peerFor(x.id), listed: app.peers.any((p) => p.id == x.id))])],
      title(
        tr('nearby'),
        _looking
            ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.5)))
            : IconButton(tooltip: tr('search'), onPressed: _look, icon: const Icon(Icons.refresh, size: 20)),
      ),
      if (_near.isEmpty)
        empty(tr(_looking ? 'looking' : 'noNearby'))
      else
        _grid([
          for (final d in _near)
            _Tile(icon: systemIcon(d.os), title: app.peerFor(d.id).alias.isNotEmpty ? app.peerFor(d.id).alias : d.name, line: spaced(d.id), online: true, onTap: () => unawaited(startConnection(context, d.id, name: d.name))),
        ]),
      title(tr('recent')),
      if (recent.isEmpty) empty(tr('noRecent')) else _grid([for (final x in recent) _peer(x)]),
    ]);
  }

  Widget _grid(List<Widget> l) => LayoutBuilder(builder: (context, box) {
        final n = (box.maxWidth / 290).floor().clamp(1, 4);
        final w = (box.maxWidth - 10 * (n - 1)) / n;
        return Padding(padding: const EdgeInsets.only(bottom: 14), child: Wrap(spacing: 10, runSpacing: 10, children: [for (final x in l) SizedBox(width: w, child: x)]));
      });

  /// [listed]: among those connected to, so that it can leave the list.
  Widget _peer(Peer x, {bool listed = true}) => _Tile(
        icon: systemIcon(x.os),
        title: x.label,
        line: x.address ?? spaced(x.id),
        online: _online.contains(x.id) || _near.any((d) => d.id == x.id),
        onTap: () => unawaited(startConnection(context, x.address ?? x.id, name: x.label)),
        menu: [
          (Icons.folder_copy_outlined, 'filesOnly', () => unawaited(startConnection(context, x.address ?? x.id, name: x.label, files: true))),
          (x.favorite ? Icons.star : Icons.star_outline, x.favorite ? 'unfavorite' : 'favorite', () => app.editPeer(x, () => x.favorite = !x.favorite)),
          (Icons.edit_outlined, 'rename', () => unawaited(_rename(x))),
          if (x.key != null) (Icons.key_off_outlined, 'forgetPassword', () => app.change(() => x.key = null)),
          if (listed) (Icons.delete_outline, 'remove', () => app.forget(x)),
        ],
      );

  Future<void> _rename(Peer x) async {
    final t = await askText(context, title: tr('rename'), hint: tr('renameHint'), value: x.alias.isEmpty ? x.name : x.alias);
    if (t != null) app.editPeer(x, () => x.alias = t == x.name ? '' : t);
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, required this.line, required this.online, required this.onTap, this.menu = const []});
  final IconData icon;
  final String title, line;
  final bool online;
  final VoidCallback onTap;
  final List<(IconData, String, VoidCallback)> menu;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: cs.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
          child: Row(children: [
            Badge(isLabelVisible: online, smallSize: 9, backgroundColor: const Color(0xFF2FA36B), child: Icon(icon, size: 28, color: cs.onSurfaceVariant)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
              ]),
            ),
            if (menu.isNotEmpty)
              PopupMenuButton<int>(
                tooltip: tr('menu'),
                icon: const Icon(Icons.more_vert, size: 20),
                onSelected: (i) => menu[i].$3(),
                itemBuilder: (_) => [
                  for (final (i, (icon, key, _)) in menu.indexed)
                    PopupMenuItem(value: i, child: Row(children: [Icon(icon, size: 19), const SizedBox(width: 12), Flexible(child: Text(tr(key)))])),
                ],
              )
            else
              const SizedBox(width: 10, height: 48),
          ]),
        ),
      ),
    );
  }
}

/// The person makes up the password that always opens this device.
Future<void> choosePassword(BuildContext context) => showDialog<void>(context: context, builder: (_) => const _Password());

class _Password extends StatefulWidget {
  const _Password();
  @override
  State<_Password> createState() => _PasswordState();
}

class _PasswordState extends State<_Password> {
  final _pw = TextEditingController();
  bool _auto = true, _busy = false;

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = _pw.text.trim();
    if (easyPassword(t) || _busy) return;
    setState(() => _busy = true);
    await app.setAlways(t);
    if (isDesktop && _auto && !Desktop.autostart) Desktop.setAutostart(true);
    if (mounted) Navigator.pop(context);
    app.say('ownPasswordOn');
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(tr('s.always'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
        content: SizedBox(
          width: 380,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            SecretField(controller: _pw, label: tr('password'), fresh: true, autofocus: true, onChanged: (_) => setState(() {}), onSubmitted: (_) => unawaited(_save())),
            Padding(padding: const EdgeInsets.only(top: 8, bottom: 6), child: Text(tr('s.alwaysRule'), style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant))),
            if (isDesktop && !Desktop.autostart)
              CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, dense: true, title: Text(tr('alsoStart'), style: const TextStyle(fontSize: 14)), value: _auto, onChanged: (v) => setState(() => _auto = v!)),
          ]),
        ),
        actions: [
          if (app.alwaysKey != null)
            TextButton(
              onPressed: () {
                unawaited(app.setAlways(null));
                Navigator.pop(context);
              },
              child: Text(tr('turnOff')),
            ),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel'))),
          FilledButton(onPressed: !easyPassword(_pw.text.trim()) && !_busy ? _save : null, child: Text(tr('save'))),
        ],
      );
}

Future<String?> askText(BuildContext context, {required String title, String? hint, String value = ''}) {
  final c = TextEditingController(text: value);
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(builder: (context, set) {
      final ok = c.text.trim().isNotEmpty;
      void done() {
        if (ok) Navigator.pop(context, c.text.trim());
      }

      return AlertDialog(
        title: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
        content: SizedBox(
          width: 360,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(controller: c, autofocus: true, onChanged: (_) => set(() {}), onSubmitted: (_) => done()),
            if (hint != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(hint, style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel'))),
          FilledButton(onPressed: ok ? done : null, child: Text(tr('save'))),
        ],
      );
    }),
  );
}

// ---- Making a connection

/// Connects with [password]. An empty one takes the saved password, or has the
/// person there asked; null lets the person here choose.
Future<void> startConnection(BuildContext context, String target, {String? name, bool files = false, String? password}) async {
  final t = readTarget(target);
  if (t == null) return app.say('badTarget');
  final known = t.id == null ? app.peers.where((x) => x.address == target.trim()).firstOrNull : app.peerFor(t.id!);
  final saved = known?.key != null;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _Dial(target, name ?? (known?.name.isNotEmpty == true ? known!.label : target.trim()), files, password: password == null || password.isEmpty && saved ? null : password, saved: saved),
  );
}

class _Dial extends StatefulWidget {
  const _Dial(this.target, this.name, this.files, {required this.password, required this.saved});
  final String target, name;
  final String? password;
  final bool files, saved;
  @override
  State<_Dial> createState() => _DialState();
}

class _DialState extends State<_Dial> {
  final _pw = TextEditingController();
  bool _busy = false, _remember = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pw.text = widget.password ?? '';
    if (widget.password != null || widget.saved) unawaited(_go(widget.password));
  }

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  /// [password] '' has the person asked; null takes the saved one.
  Future<void> _go(String? password) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final s = await app.connect(widget.target, password: password, remember: _remember, filesOnly: widget.files);
      if (mounted) {
        Navigator.pop(context);
      } else {
        // Cancelled while it was on its way.
        await s.end('stopped');
      }
    } on LinkError catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = tr(e.why == 'password' ? 'wrong' : e.why);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    void enter() {
      if (_pw.text.trim().isNotEmpty) unawaited(_go(_pw.text.trim()));
    }

    return AlertDialog(
      title: Text(tr(_busy ? 'calling' : 'enterPassword', [widget.name]), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
      content: SizedBox(
        width: 380,
        child: _busy
            ? const Padding(padding: EdgeInsets.symmetric(vertical: 24), child: LinearProgressIndicator())
            : SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SecretField(controller: _pw, label: tr('password'), autofocus: true, onSubmitted: (_) => enter()),
                  if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: TextStyle(color: cs.error))),
                  const SizedBox(height: 10),
                  Text(tr('passwordHint'), style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    title: Text(tr('remember'), style: const TextStyle(fontSize: 14)),
                    value: _remember,
                    onChanged: (v) => setState(() => _remember = v!),
                  ),
                ]),
              ),
      ),
      actions: _busy
          ? [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel')))]
          : [
              TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel'))),
              TextButton(onPressed: () => unawaited(_go('')), child: Text(tr('askInstead'))),
              FilledButton(onPressed: enter, child: Text(tr('connect'))),
            ],
    );
  }
}
