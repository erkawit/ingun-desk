import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:material_ui/material_ui.dart';

import '../core/client.dart';
import '../core/injector_keys.dart';
import '../core/session.dart';
import '../desktop.dart';
import '../i18n.dart';
import '../state.dart';
import 'files.dart';
import 'knock.dart';
import 'theme.dart';

/// The screen of another device with a bar of tools above it.
class Viewer extends StatefulWidget {
  const Viewer(this.c, {super.key, this.side});
  final ClientSession c;

  /// The app's own column, where there is room for it.
  final Widget? side;
  @override
  State<Viewer> createState() => _ViewerState();
}

enum _Panel { none, files, chat }

class _ViewerState extends State<Viewer> {
  ClientSession get c => widget.c;
  var _panel = _Panel.none;
  bool _full = false, _original = false, _typing = false, _bar = true;

  /// The screen of this phone moves the mouse there, as a touchpad does.
  bool _pad = false;
  final _picture = GlobalKey<_PictureState>();

  @override
  void dispose() {
    if (_full) _setFull(false);
    super.dispose();
  }

  void _setFull(bool v) {
    _full = v;
    if (isDesktop) {
      Desktop.instance?.full = v;
    } else {
      SystemChrome.setEnabledSystemUIMode(v ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: c,
        builder: (context, _) {
          if (_panel == _Panel.chat) c.unread = 0;
          final body = switch (c.phase) {
            Phase.waiting => _Waiting(c),
            Phase.connecting => _Preparing(c),
            _ when c.filesOnly => FilesPage(c),
            _ => LayoutBuilder(builder: (context, box) => _live(context, box.maxWidth)),
          };
          if (widget.side == null || _full) return body;
          return Row(children: [widget.side!, Expanded(child: body)]);
        },
      );

  Widget _live(BuildContext context, double width) {
    final cs = Theme.of(context).colorScheme;
    final beside = width >= 900;
    final panel = switch (_panel) {
      _Panel.none => null,
      _Panel.files => FilesPage(c, onClose: () => setState(() => _panel = _Panel.none)),
      _Panel.chat => Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 8, 12),
          child: Column(children: [
            Row(children: [
              Expanded(child: Text(tr('chat'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600))),
              IconButton(tooltip: tr('close'), onPressed: () => setState(() => _panel = _Panel.none), icon: const Icon(Icons.close, size: 20)),
            ]),
            Expanded(child: ChatBox(c)),
          ]),
        ),
    };
    return Column(children: [
      if (_bar || !_full) _tools(context, width),
      Expanded(
        child: Stack(children: [
          Row(children: [
            Expanded(
              child: ColoredBox(
                color: const Color(0xFF05070D),
                child: Stack(children: [
                  Positioned.fill(child: _Picture(c, key: _picture, original: _original, pad: _pad, typing: _typing, onTyping: (v) => setState(() => _typing = v))),
                  if (c.phase == Phase.lost) Center(child: _Note(tr('again'), busy: true)),
                  if (c.phase == Phase.live && !c.perms.control) Positioned(top: 10, left: 10, right: 10, child: Center(child: _Note(tr('noControl')))),
                  if (_full && !_bar)
                    Positioned(
                      top: 0,
                      right: 24,
                      child: Material(
                        color: cs.surface.withValues(alpha: 0.8),
                        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(10)),
                        child: IconButton(tooltip: tr('menu'), onPressed: () => setState(() => _bar = true), icon: const Icon(Icons.expand_more)),
                      ),
                    ),
                ]),
              ),
            ),
            if (panel != null && beside) ...[const VerticalDivider(), SizedBox(width: _panel == _Panel.files ? min(560, width * 0.5) : 320, child: Material(color: cs.surface, child: panel))],
          ]),
          if (panel != null && !beside) Positioned.fill(child: Material(color: cs.surface, child: panel)),
        ]),
      ),
      if (_typing) _KeyBar(c),
    ]);
  }

  Widget _tools(BuildContext context, double width) {
    final cs = Theme.of(context).colorScheme;
    final s = c.stats;
    final control = c.canControl;
    final wide = width >= 760;
    Widget button(IconData i, String key, VoidCallback? f, {bool on = false}) => IconButton(tooltip: tr(key), isSelected: on, onPressed: f, icon: Icon(i, size: 21), color: on ? cs.primary : null);
    return Material(
      color: cs.surface,
      child: SizedBox(
        height: 48,
        child: Row(children: [
          if (widget.side == null) IconButton(tooltip: tr('start'), onPressed: () => app.show(null), icon: const Icon(Icons.arrow_back, size: 21)) else const SizedBox(width: 14),
          if (wide) ...[
            Icon(systemIcon(c.peerOs), size: 19, color: cs.onSurfaceVariant),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: width * 0.2),
              child: Text(app.peerFor(c.peerId).label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            const SizedBox(width: 12),
            Tooltip(
              message: '${tr(s.direct ? 'direct' : 'relayed')} · ${s.width}×${s.height} ${s.codec}',
              child: Text('${s.ms} ms · ${s.fps} fps · ${(s.kbps / 1000).toStringAsFixed(1)} Mbps', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant, fontFeatures: const [FontFeature.tabularFigures()])),
            ),
          ],
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(children: [
                if (c.screens.length > 1) _screenMenu(),
                _qualityMenu(),
                if (isDesktop) button(_original ? Icons.fit_screen_outlined : Icons.crop_free, _original ? 'fit' : 'original', () => setState(() => _original = !_original)),
                if (!isDesktop) ...[
                  button(Icons.keyboard_outlined, 'keyboard', control ? () => _picture.currentState?.toggleKeyboard() : null, on: _typing),
                  button(_pad ? Icons.touch_app_outlined : Icons.mouse_outlined, _pad ? 'touchMode' : 'padMode', () => setState(() => _pad = !_pad)),
                ],
                _keysMenu(control),
                button(Icons.folder_copy_outlined, 'files', c.perms.files ? () => _show(_Panel.files) : null, on: _panel == _Panel.files),
                Badge(isLabelVisible: c.unread > 0, label: Text('${c.unread}'), offset: const Offset(-4, 4), child: button(Icons.chat_bubble_outline, 'chat', () => _show(_Panel.chat), on: _panel == _Panel.chat)),
                if (c.perms.audio && c.peerOs != 'macos' && c.peerOs != 'android') button(c.muted ? Icons.volume_off_outlined : Icons.volume_up_outlined, c.muted ? 'unmute' : 'mute', () => c.mute(!c.muted)),
                button(c.viewOnly ? Icons.visibility : Icons.visibility_outlined, c.viewOnly ? 'viewOff' : 'viewOnly', () => setState(() {
                      if (!c.viewOnly) c.releaseKeys();
                      c.viewOnly = !c.viewOnly;
                    }), on: c.viewOnly),
                button(_full ? Icons.fullscreen_exit : Icons.fullscreen, _full ? 'unfull' : 'full', () => setState(() {
                      _setFull(!_full);
                      _bar = !_full;
                    })),
                if (_full) button(Icons.expand_less, 'hide', () => setState(() => _bar = false)),
              ]),
            ),
          ),
          IconButton(tooltip: tr('stop'), onPressed: () => unawaited(c.end('stopped')), icon: Icon(Icons.close, size: 22, color: cs.error)),
          const SizedBox(width: 4),
        ]),
      ),
    );
  }

  void _show(_Panel p) => setState(() => _panel = _panel == p ? _Panel.none : p);

  Widget _screenMenu() => PopupMenuButton<String>(
        tooltip: tr('screens'),
        icon: const Icon(Icons.monitor, size: 21),
        onSelected: (id) => c.set(screen: id),
        itemBuilder: (_) => [
          for (final (i, s) in c.screens.indexed)
            CheckedPopupMenuItem(value: s.id, checked: s.id == c.screenId, child: Text('${tr('screenN', ['${i + 1}'])}  ${s.width}×${s.height}')),
        ],
      );

  Widget _qualityMenu() => PopupMenuButton<Quality>(
        tooltip: tr('quality'),
        icon: const Icon(Icons.high_quality_outlined, size: 21),
        onSelected: (q) {
          c.set(quality: q);
          app.change(() => app.quality = q);
        },
        itemBuilder: (_) => [
          for (final q in Quality.values)
            CheckedPopupMenuItem(
              value: q,
              checked: q == c.quality,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(tr('q.${q.name}')),
                Text(tr('q.${q.name}.hint'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ]),
            ),
        ],
      );

  Widget _keysMenu(bool control) {
    final mac = c.peerOs == 'macos';
    final all = <(String, VoidCallback)>[
      if (c.peerOs == 'android') ...[
        for (final a in ['home', 'back', 'recents', 'notifications']) (tr('k.$a'), () => c.act(a)),
      ] else ...[
        (tr('k.meta'), () => c.chord(const [Usb.meta])),
        (tr('k.switch'), () => c.chord([mac ? Usb.meta : Usb.alt, Usb.tab])),
        (tr('k.tasks'), c.taskManager),
        if (!mac) (tr('k.shot'), () => c.chord(const [Usb.printScreen])),
        ('Esc', () => c.chord(const [Usb.escape])),
      ],
      (tr('k.paste'), () async => c.typeText((await Clipboard.getData('text/plain'))?.text ?? '')),
      (tr('k.lock'), () => c.act('lock')),
    ];
    return PopupMenuButton<int>(
      tooltip: tr('keys'),
      enabled: control,
      icon: const Icon(Icons.keyboard_command_key, size: 20),
      onSelected: (i) => all[i].$2(),
      itemBuilder: (_) => [for (final (i, (t, _)) in all.indexed) PopupMenuItem(value: i, child: Text(t))],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text, {this.busy = false});
  final String text;
  final bool busy;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(color: const Color(0xE6101626), borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (busy) const Padding(padding: EdgeInsets.only(right: 12), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))),
          Flexible(child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 13.5))),
        ]),
      );
}

class _Waiting extends StatelessWidget {
  const _Waiting(this.c);
  final ClientSession c;
  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('waiting', [c.peerName.isEmpty ? tr('there') : c.peerName]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              const SizedBox(height: 20),
              const LinearProgressIndicator(),
              const SizedBox(height: 20),
              CodeBox(c.link.code),
              const SizedBox(height: 20),
              Center(child: TextButton(onPressed: () => unawaited(c.end('stopped')), child: Text(tr('cancel')))),
            ]),
          ),
        ),
      );
}

class _Preparing extends StatelessWidget {
  const _Preparing(this.c);
  final ClientSession c;
  @override
  Widget build(BuildContext context) => Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 18),
          Text(tr(c.filesOnly ? 'calling' : 'preparing', [c.peerName])),
          const SizedBox(height: 14),
          TextButton(onPressed: () => unawaited(c.end('stopped')), child: Text(tr('cancel'))),
        ]),
      );
}

/// The picture itself, with mouse, touch and keyboard going the other way.
class _Picture extends StatefulWidget {
  const _Picture(this.c, {super.key, required this.original, required this.pad, required this.typing, required this.onTyping});
  final ClientSession c;
  final bool original, pad, typing;
  final void Function(bool) onTyping;
  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> {
  ClientSession get c => widget.c;
  final _focus = FocusNode(debugLabel: 'remote'), _soft = FocusNode(debugLabel: 'soft keyboard');
  Size _box = Size.zero;

  /// Touch: how far the picture is zoomed in, and which part is in the middle.
  double _zoom = 1;
  Offset _middle = const Offset(0.5, 0.5);

  @override
  void initState() {
    super.initState();
    _focus.addListener(_left);
    _soft.addListener(_softChanged);
    c.renderer.addListener(_size);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _hold?.cancel();
    c.renderer.removeListener(_size);
    if (!c.over) c.releaseKeys();
    _focus.dispose();
    _soft.dispose();
    _typed.dispose();
    super.dispose();
  }

  void _size() {
    if (mounted) setState(() {});
  }

  /// Keys held while another window comes to the front would stay down there.
  void _left() {
    if (!_focus.hasFocus) {
      _down.clear();
      c.releaseKeys();
    }
  }

  Size get _video {
    final v = c.renderer.value;
    if (v.width > 0 && v.height > 0) return v.rotation % 180 == 0 ? Size(v.width, v.height) : Size(v.height, v.width);
    return const Size(16, 9);
  }

  /// Where the whole picture is, which may be larger than what is seen.
  Rect get _rect {
    final v = _video;
    final fit = min(_box.width / v.width, _box.height / v.height);
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final scale = widget.original ? 1 / ratio : fit * _zoom;
    final s = v * scale;
    final at = widget.original ? Offset(c.at.$1, c.at.$2) : _middle;
    double place(double box, double size, double at) => size <= box ? (box - size) / 2 : (widget.original ? (box - size) * at : (box / 2 - size * at).clamp(box - size, 0));
    return Offset(place(_box.width, s.width, at.dx), place(_box.height, s.height, at.dy)) & s;
  }

  void _moveTo(Offset p) {
    final r = _rect;
    if (widget.original) {
      // The edges of the window show the edges of the screen.
      double f(double p, double box, double size, double left) => size <= box ? (p - left) / size : p / box;
      setState(() => c.move(f(p.dx, _box.width, r.width, r.left), f(p.dy, _box.height, r.height, r.top)));
    } else {
      c.move((p.dx - r.left) / r.width, (p.dy - r.top) / r.height);
    }
  }

  // ---- Mouse

  int _buttons = 0;
  void _mouse(PointerEvent e) {
    _moveTo(e.localPosition);
    const order = [kPrimaryButton, kSecondaryButton, kMiddleMouseButton, kBackMouseButton, kForwardMouseButton];
    for (final (i, b) in order.indexed) {
      if ((e.buttons & b) != (_buttons & b)) c.press(i, e.buttons & b != 0);
    }
    _buttons = e.buttons;
  }

  // ---- Touch

  final _fingers = <int, Offset>{};
  Offset _start = Offset.zero;
  int _most = 0;
  bool _moved = false, _dragging = false, _pinching = false;
  double _spread = 0;
  Timer? _hold;

  void _touchDown(PointerDownEvent e) {
    _focusKeys();
    _fingers[e.pointer] = e.localPosition;
    _most = max(_most, _fingers.length);
    if (_fingers.length == 1) {
      _start = e.localPosition;
      _moved = _dragging = _pinching = false;
      if (!widget.pad) _moveTo(e.localPosition);
      _hold = Timer(const Duration(milliseconds: 450), () {
        if (_moved || _fingers.length != 1) return;
        unawaited(HapticFeedback.mediumImpact());
        if (widget.pad) {
          // Hold, then move: drags what is under the mouse.
          _dragging = true;
          c.press(0, true);
        } else if (c.peerOs == 'android') {
          _dragging = true;
          c.press(0, true);
        } else {
          _most = 9;
          c.click(1);
        }
      });
    } else {
      _hold?.cancel();
      if (_dragging) c.press(0, false);
      _dragging = false;
      _spread = _distance();
    }
  }

  double _distance() {
    final l = _fingers.values.toList();
    return l.length < 2 ? 0 : (l[0] - l[1]).distance;
  }

  void _touchMove(PointerMoveEvent e) {
    final old = _fingers[e.pointer];
    if (old == null) return;
    _fingers[e.pointer] = e.localPosition;
    final d = e.localPosition - old;
    if (!_moved && (e.localPosition - _start).distance < 10 && _fingers.length == 1) return;
    final first = !_moved;
    _moved = true;
    if (_fingers.length == 1 && _most == 1) {
      _hold?.cancel();
      if (widget.pad) {
        final r = _rect;
        c.move(c.at.$1 + d.dx * 1.4 / r.width, c.at.$2 + d.dy * 1.4 / r.height);
        // The part around the mouse stays in view.
        setState(() => _middle = Offset(c.at.$1, c.at.$2));
        return;
      }
      if (first && !_dragging) {
        _dragging = true;
        c.press(0, true);
      }
      return _moveTo(e.localPosition);
    }
    if (_fingers.length != 2) return;
    final now = _distance();
    if (!_pinching && (now - _spread).abs() > 28) _pinching = true;
    if (_pinching && _spread > 0) {
      setState(() => _zoom = (_zoom * now / _spread).clamp(1, 6));
      _spread = now;
    } else if (_zoom > 1.02 && !widget.pad) {
      final r = _rect;
      double keep(double v, double box, double size) => size <= box ? 0.5 : v.clamp(box / 2 / size, 1 - box / 2 / size);
      setState(() => _middle = Offset(keep(_middle.dx - d.dx / 2 / r.width, _box.width, r.width), keep(_middle.dy - d.dy / 2 / r.height, _box.height, r.height)));
    } else {
      c.wheel(-d.dx * 1.5, -d.dy * 1.5);
    }
  }

  void _touchUp(PointerEvent e, {bool cancelled = false}) {
    _fingers.remove(e.pointer);
    _hold?.cancel();
    if (_fingers.isNotEmpty) return;
    if (_dragging) {
      c.press(0, false);
    } else if (!_moved && !cancelled) {
      if (_most == 1) c.click(0);
      if (_most == 2) c.click(1);
      if (_most == 3) c.click(2);
    }
    _dragging = false;
    _most = 0;
  }

  void _focusKeys() {
    if (!_soft.hasFocus) _focus.requestFocus();
  }

  // ---- Keyboard

  final _down = <int>{};
  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (!c.canControl) return KeyEventResult.ignored;
    final u = e.physicalKey.usbHidUsage;
    if (u >> 16 != 7) return KeyEventResult.ignored;
    // A phone takes text; it has no keys.
    final t = e.character;
    final held = _down.any((k) => k >= 0x700e0 && k != Usb.shift && k != 0x700e5);
    if (c.peerOs == 'android' && !held && e is! KeyUpEvent && t != null && t.codeUnitAt(0) >= 32 && t.codeUnitAt(0) != 127) {
      c.typeText(t);
      return KeyEventResult.handled;
    }
    if (e is KeyUpEvent) {
      _down.remove(u);
      c.key(u, false);
    } else {
      _down.add(u);
      c.key(u, true);
    }
    return KeyEventResult.handled;
  }

  /// A phone's keyboard writes into a field that nobody sees. Two marks stay
  /// in it, so that deleting is noticed.
  static const _mark = '\u200b\u200b';
  final _typed = TextEditingController(text: _mark);

  void toggleKeyboard() {
    if (_soft.hasFocus) {
      _soft.unfocus();
      _focus.requestFocus();
    } else {
      _reset();
      _soft.requestFocus();
      unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.show'));
    }
  }

  void _softChanged() => widget.onTyping(_soft.hasFocus);

  String _before = _mark;
  void _reset() {
    _typed.value = const TextEditingValue(text: _mark, selection: TextSelection.collapsed(offset: _mark.length));
    _before = _mark;
  }

  void _onTyped(String now) {
    var same = 0;
    while (same < now.length && same < _before.length && now[same] == _before[same]) {
      same++;
    }
    for (final _ in _before.substring(same).characters) {
      c.chord(const [Usb.backspace]);
    }
    final fresh = now.substring(same);
    for (final (i, line) in fresh.split('\n').indexed) {
      if (i > 0) c.chord(const [Usb.enter]);
      _keyBarText(c, line);
    }
    _before = now;
    // Words in progress must stay until the keyboard is done with them.
    if (!_typed.value.composing.isValid && (now.length > 200 || now.length < _mark.length || fresh.contains('\n'))) _reset();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        _box = box.biggest;
        final r = _rect;
        return Focus(
          focusNode: _focus,
          onKeyEvent: _key,
          child: MouseRegion(
            // The picture already holds the mouse of the other device.
            cursor: c.canControl && c.peerOs != 'android' && isDesktop && !Platform.isLinux ? SystemMouseCursors.precise : MouseCursor.defer,
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerHover: (e) {
                if (e.kind == PointerDeviceKind.mouse) _moveTo(e.localPosition);
              },
              onPointerDown: (e) {
                if (e.kind == PointerDeviceKind.touch) return _touchDown(e);
                _focusKeys();
                _mouse(e);
              },
              onPointerMove: (e) => e.kind == PointerDeviceKind.touch ? _touchMove(e) : _mouse(e),
              onPointerUp: (e) => e.kind == PointerDeviceKind.touch ? _touchUp(e) : _mouse(e),
              onPointerCancel: (e) => _touchUp(e, cancelled: true),
              onPointerSignal: (e) {
                if (e is PointerScrollEvent) c.wheel(e.scrollDelta.dx, e.scrollDelta.dy);
              },
              onPointerPanZoomUpdate: (e) => c.wheel(-e.panDelta.dx, -e.panDelta.dy),
              child: ClipRect(
                child: Stack(children: [
                  Positioned.fromRect(rect: r, child: RTCVideoView(c.renderer, filterQuality: FilterQuality.medium)),
                  if (widget.pad && c.canControl)
                    Positioned(left: r.left + c.at.$1 * r.width, top: r.top + c.at.$2 * r.height, child: const IgnorePointer(child: Icon(Icons.near_me, size: 22, color: Color(0xCC3FE39A)))),
                  if (!isDesktop)
                    Positioned(
                      left: 0,
                      bottom: 0,
                      width: 1,
                      height: 1,
                      child: Opacity(
                        opacity: 0,
                        child: TextField(
                          controller: _typed,
                          focusNode: _soft,
                          onChanged: _onTyped,
                          maxLines: null,
                          keyboardType: TextInputType.multiline,
                          textInputAction: TextInputAction.newline,
                          autocorrect: false,
                          enableSuggestions: false,
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        );
      });
}

/// Control, Alt and the others that are held for the next key.
final _held = ValueNotifier<Set<int>>(const {});

void _keyBarText(ClientSession c, String s) {
  if (s.isEmpty) return;
  final held = _held.value;
  if (held.isEmpty) return c.typeText(s);
  final u = RegExp(r'^[A-Za-z]$').hasMatch(s) ? Usb.letter(s) : (RegExp(r'^[1-9]$').hasMatch(s) ? 0x7001d + int.parse(s) : (s == '0' ? 0x70027 : null));
  u == null ? c.typeText(s) : c.chord([...held, u]);
  _held.value = const {};
}

/// The keys that a phone's keyboard does not have.
class _KeyBar extends StatelessWidget {
  const _KeyBar(this.c);
  final ClientSession c;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final mac = c.peerOs == 'macos';
    Widget key(Object face, VoidCallback f, {bool on = false}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Material(
            color: on ? cs.primary : cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              onTap: f,
              canRequestFocus: false,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                constraints: const BoxConstraints(minWidth: 46),
                height: 40,
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: face is IconData ? Icon(face, size: 19, color: on ? cs.onPrimary : null) : Text('$face', style: TextStyle(fontSize: 14, color: on ? cs.onPrimary : null)),
              ),
            ),
          ),
        );
    return ValueListenableBuilder(
      valueListenable: _held,
      builder: (context, held, _) {
        Widget hold(String face, int u) => key(face, () => _held.value = held.contains(u) ? ({...held}..remove(u)) : {...held, u}, on: held.contains(u));
        Widget press(Object face, int u) => key(face, () {
              c.chord([...held, u]);
              _held.value = const {};
            });
        return Material(
          color: cs.surface,
          child: SizedBox(
            height: 50,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5), children: [
              press('Esc', Usb.escape),
              press('Tab', Usb.tab),
              hold(mac ? '⌃' : 'Ctrl', Usb.control),
              hold(mac ? '⌥' : 'Alt', Usb.alt),
              hold(mac ? '⌘' : 'Win', Usb.meta),
              hold('Shift', Usb.shift),
              press(Icons.arrow_back, Usb.left),
              press(Icons.arrow_upward, Usb.up),
              press(Icons.arrow_downward, Usb.down),
              press(Icons.arrow_forward, Usb.right),
              press('Del', Usb.delete),
              press('Home', Usb.home),
              press('End', Usb.end),
              press('PgUp', Usb.pageUp),
              press('PgDn', Usb.pageDown),
              for (var i = 1; i <= 12; i++) press('F$i', Usb.f(i)),
            ]),
          ),
        );
      },
    );
  }
}
