import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/host.dart';
import '../core/session.dart';
import '../i18n.dart';
import '../state.dart';
import 'theme.dart';

/// Shows whoever asks to connect, on top of [child].
class KnockPrompts extends StatefulWidget {
  const KnockPrompts({super.key, required this.child});
  final Widget child;
  @override
  State<KnockPrompts> createState() => _KnockPromptsState();
}

class _KnockPromptsState extends State<KnockPrompts> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    app.addListener(_look);
  }

  @override
  void dispose() {
    app.removeListener(_look);
    super.dispose();
  }

  void _look() {
    if (_open || app.asking.isEmpty) return;
    _open = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      while (mounted && app.asking.isNotEmpty) {
        final h = app.asking.first;
        if (!mounted) return;
        await showDialog<void>(context: context, barrierDismissible: false, builder: (_) => _Knock(h));
        // The answer is on its way.
        if (app.asking.contains(h)) await h.refuse();
      }
      _open = false;
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _Knock extends StatefulWidget {
  const _Knock(this.h);
  final HostSession h;
  @override
  State<_Knock> createState() => _KnockState();
}

class _KnockState extends State<_Knock> {
  HostSession get h => widget.h;

  @override
  void initState() {
    super.initState();
    h.addListener(_gone);
  }

  @override
  void dispose() {
    h.removeListener(_gone);
    super.dispose();
  }

  /// The caller gave up.
  void _gone() {
    if (h.phase != Phase.waiting && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final soft = TextStyle(fontSize: 13, height: 1.45, color: cs.onSurfaceVariant);
    return AlertDialog(
      icon: Icon(systemIcon(h.peerOs), size: 34, color: cs.primary),
      title: Text(tr(h.filesOnly ? 'knockFiles' : 'knock', [h.peerName]), textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('fromId', [spaced(h.peerId)]), textAlign: TextAlign.center, style: soft),
            const SizedBox(height: 14),
            CodeBox(h.link.code),
            const SizedBox(height: 14),
            if (!h.filesOnly) PermSwitches(h.perms, (p) => setState(() => h.perms = p)),
            const SizedBox(height: 8),
            Text(tr('knockWarn'), style: soft),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => unawaited(h.refuse()), child: Text(tr('refuse'))),
        FilledButton(onPressed: () => unawaited(h.accept()), child: Text(tr('accept'))),
      ],
    );
  }
}

/// Six digits that both people see.
class CodeBox extends StatelessWidget {
  const CodeBox(this.code, {super.key});
  final String code;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(10), border: Border.all(color: cs.outlineVariant)),
      child: Column(children: [
        Text(spaced(code), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, fontFeatures: [FontFeature.tabularFigures()])),
        Text(tr('compare'), textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
      ]),
    );
  }
}

class PermSwitches extends StatelessWidget {
  const PermSwitches(this.perms, this.onChanged, {super.key});
  final Perms perms;
  final void Function(Perms) onChanged;
  @override
  Widget build(BuildContext context) {
    Widget one(IconData i, String key, bool v, Perms Function(bool) f) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          secondary: Icon(i, size: 20),
          title: Text(tr(key), style: const TextStyle(fontSize: 14)),
          value: v,
          onChanged: (x) => onChanged(f(x)),
        );
    return Column(children: [
      one(Icons.mouse_outlined, 'mayControl', perms.control, (v) => perms.copy(control: v)),
      one(Icons.content_paste, 'mayClipboard', perms.clipboard, (v) => perms.copy(clipboard: v)),
      one(Icons.folder_copy_outlined, 'mayFiles', perms.files, (v) => perms.copy(files: v)),
      one(Icons.volume_up_outlined, 'mayAudio', perms.audio, (v) => perms.copy(audio: v)),
    ]);
  }
}

/// What somebody who is connected may do, their messages, and the way out.
Future<void> showHost(BuildContext context, HostSession h) => showDialog<void>(context: context, builder: (_) => _HostDialog(h));

class _HostDialog extends StatelessWidget {
  const _HostDialog(this.h);
  final HostSession h;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: h,
        builder: (context, _) {
          h.unread = 0;
          return AlertDialog(
            title: Text(tr(h.filesOnly ? 'watchingFiles' : 'watching', [h.peerName]), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  PermSwitches(h.perms, h.allow),
                  const SizedBox(height: 8),
                  SizedBox(height: 220, child: ChatBox(h)),
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('close'))),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error, foregroundColor: Theme.of(context).colorScheme.onError),
                onPressed: h.phase == Phase.ended
                    ? null
                    : () {
                        unawaited(h.end('stopped'));
                        Navigator.pop(context);
                      },
                child: Text(tr('stop')),
              ),
            ],
          );
        },
      );
}

/// The messages of a connection.
class ChatBox extends StatefulWidget {
  const ChatBox(this.s, {super.key});
  final Session s;
  @override
  State<ChatBox> createState() => _ChatBoxState();
}

class _ChatBoxState extends State<ChatBox> {
  final _text = TextEditingController(), _focus = FocusNode();
  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    widget.s.say(_text.text);
    _text.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.s,
      builder: (context, _) => Column(children: [
        Expanded(
          child: widget.s.chat.isEmpty
              ? Center(child: Text(tr('chatEmpty'), textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)))
              : ListView(reverse: true, children: [
                  for (final l in widget.s.chat.reversed)
                    Align(
                      alignment: l.mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: EdgeInsets.fromLTRB(l.mine ? 32 : 0, 3, l.mine ? 0 : 32, 3),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(color: l.mine ? cs.primary.withValues(alpha: 0.16) : cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(12)),
                        child: SelectableText(l.text, style: const TextStyle(fontSize: 14)),
                      ),
                    ),
                ]),
        ),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: TextField(controller: _text, focusNode: _focus, onSubmitted: (_) => _send(), decoration: InputDecoration(hintText: tr('chatHint')))),
          const SizedBox(width: 6),
          IconButton(tooltip: tr('send'), onPressed: _send, icon: const Icon(Icons.send)),
        ]),
      ]),
    );
  }
}
