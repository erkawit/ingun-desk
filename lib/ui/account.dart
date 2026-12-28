import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/account.dart';
import '../core/link.dart';
import '../i18n.dart';
import '../state.dart';

Future<void> showAccount(BuildContext context) {
  final page = app.account == null ? const _SignIn() : const _Signed();
  return showDialog<void>(context: context, builder: (_) => page);
}

/// A password box with an eye to look at what was typed.
class SecretField extends StatefulWidget {
  const SecretField({super.key, required this.controller, required this.label, this.autofocus = false, this.onChanged, this.onSubmitted, this.fresh = false});
  final TextEditingController controller;
  final String label;
  final bool autofocus;

  /// A new password, which password managers offer to make up.
  final bool fresh;
  final ValueChanged<String>? onChanged, onSubmitted;
  @override
  State<SecretField> createState() => _SecretFieldState();
}

class _SecretFieldState extends State<SecretField> {
  bool _seen = false;
  @override
  Widget build(BuildContext context) => TextField(
        controller: widget.controller,
        autofocus: widget.autofocus,
        obscureText: !_seen,
        autocorrect: false,
        enableSuggestions: false,
        autofillHints: [widget.fresh ? AutofillHints.newPassword : AutofillHints.password],
        onChanged: widget.onChanged,
        // Stays here, for another try if this one was wrong.
        onEditingComplete: () {},
        onSubmitted: widget.onSubmitted,
        decoration: InputDecoration(
          hintText: widget.label,
          suffixIcon: ExcludeFocus(
            child: IconButton(tooltip: tr(_seen ? 'hide' : 'show'), iconSize: 19, onPressed: () => setState(() => _seen = !_seen), icon: Icon(_seen ? Icons.visibility_off_outlined : Icons.visibility_outlined)),
          ),
        ),
      );
}

enum _Way { enter, create, forgot, code }

class _SignIn extends StatefulWidget {
  const _SignIn();
  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  final _email = TextEditingController(), _pw = TextEditingController(), _code = TextEditingController();
  var _way = _Way.enter;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _pw.dispose();
    _code.dispose();
    super.dispose();
  }

  bool get _full {
    if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(_email.text.trim())) return false;
    return switch (_way) {
      _Way.enter => _pw.text.isNotEmpty,
      _Way.create => _pw.text.length >= 8,
      _Way.forgot => true,
      _Way.code => _pw.text.length >= 8 && _code.text.trim().length >= 6,
    };
  }

  Future<void> _go() async {
    if (!_full || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final email = _email.text.trim(), pw = _pw.text;
    try {
      switch (_way) {
        case _Way.enter:
          await app.enter((at) => Account.signIn(at, email, pw));
        case _Way.create:
          await app.enter((at) => Account.signUp(at, email, pw));
        case _Way.code:
          await app.enter((at) => Account.useCode(at, email, _code.text.trim(), pw));
        case _Way.forgot:
          await Account.forgot(app.config.account!, email);
          if (mounted) {
            setState(() {
              _busy = false;
              _way = _Way.code;
            });
          }
          return;
      }
      if (mounted) Navigator.pop(context);
      app.say('a.in');
    } on LinkError catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = tr(e.why);
        });
      }
    }
  }

  void _turn(_Way w) => setState(() {
        _way = w;
        _error = null;
      });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final small = TextStyle(fontSize: 13, height: 1.45, color: cs.onSurfaceVariant);
    void typed(String _) => setState(() {});
    return AlertDialog(
      title: Text(tr('a.${_way.name}'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: AutofillGroup(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr(_way == _Way.forgot ? 'a.forgotHint' : _way == _Way.code ? 'a.codeHint' : 'a.why'), style: small),
              const SizedBox(height: 16),
              TextField(
                controller: _email,
                autofocus: true,
                autocorrect: false,
                enableSuggestions: false,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: _way == _Way.forgot ? TextInputAction.done : TextInputAction.next,
                onChanged: typed,
                onSubmitted: _way == _Way.forgot ? (_) => unawaited(_go()) : null,
                decoration: InputDecoration(hintText: tr('a.mail')),
              ),
              if (_way == _Way.code) ...[
                const SizedBox(height: 10),
                TextField(controller: _code, keyboardType: TextInputType.number, onChanged: typed, textInputAction: TextInputAction.next, decoration: InputDecoration(hintText: tr('a.codeBox'))),
              ],
              if (_way != _Way.forgot) ...[
                const SizedBox(height: 10),
                SecretField(controller: _pw, label: tr(_way == _Way.enter ? 'password' : 'a.newPw'), fresh: _way != _Way.enter, onChanged: typed, onSubmitted: (_) => unawaited(_go())),
              ],
              if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: TextStyle(color: cs.error))),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _full && !_busy ? _go : null,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 46)),
                child: _busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)) : Text(tr('a.${_way.name}')),
              ),
              const SizedBox(height: 6),
              Wrap(alignment: WrapAlignment.center, children: [
                TextButton(onPressed: _busy ? null : () => _turn(_way == _Way.enter ? _Way.create : _Way.enter), child: Text(tr(_way == _Way.enter ? 'a.toCreate' : 'a.toEnter'))),
                if (_way == _Way.enter && app.config.account?.mail == true) TextButton(onPressed: _busy ? null : () => _turn(_Way.forgot), child: Text(tr('a.toForgot'))),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Signed extends StatelessWidget {
  const _Signed();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final a = app.account;
          if (a == null) return const SizedBox();
          return AlertDialog(
            title: Text(tr('a.title'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
            content: SizedBox(
              width: 380,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(a.email, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Text(tr('a.keeps'), style: TextStyle(fontSize: 13, height: 1.45, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 12),
                _row(context, Icons.sync, 'a.syncNow', () async => app.say(await app.sync() ? 'a.synced' : 'a.offline')),
                _row(context, Icons.password, 'a.change', () => showDialog<void>(context: context, builder: (_) => const _Ask(_Asked.change))),
                _row(context, Icons.logout, 'a.out', () => showDialog<void>(context: context, builder: (_) => const _Ask(_Asked.out))),
                _row(context, Icons.delete_outline, 'a.delete', () => showDialog<void>(context: context, builder: (_) => const _Ask(_Asked.delete))),
              ]),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('close')))],
          );
        },
      );

  Widget _row(BuildContext context, IconData i, String key, Future<void> Function() f) =>
      ListTile(contentPadding: EdgeInsets.zero, dense: true, leading: Icon(i, size: 21), title: Text(tr(key), style: const TextStyle(fontSize: 14.5)), onTap: () => unawaited(f()));
}

enum _Asked { change, out, delete }

/// What an account asks before it does something for good.
class _Ask extends StatefulWidget {
  const _Ask(this.what);
  final _Asked what;
  @override
  State<_Ask> createState() => _AskState();
}

class _AskState extends State<_Ask> {
  final _pw = TextEditingController();
  bool _busy = false, _clear = false;
  String? _error;

  @override
  void dispose() {
    _pw.dispose();
    super.dispose();
  }

  bool get _full => switch (widget.what) { _Asked.change => _pw.text.length >= 8, _Asked.delete => _pw.text.isNotEmpty, _Asked.out => true };

  Future<void> _go() async {
    if (!_full || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      switch (widget.what) {
        case _Asked.change:
          await app.account!.setPassword(app.config.account!, _pw.text);
        case _Asked.delete:
          await app.deleteAccount(_pw.text);
        case _Asked.out:
          if (!await app.leaveAccount(clear: _clear)) throw const LinkError('a.offline');
      }
      if (!mounted) return;
      nav.pop();
      // The account's own window has nothing left to show.
      if (widget.what != _Asked.change) nav.pop();
      app.say(switch (widget.what) { _Asked.change => 'a.changed', _Asked.delete => 'a.deleted', _Asked.out => 'a.left' });
    } on LinkError catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = tr(e.why);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme, w = widget.what;
    return AlertDialog(
      title: Text(tr('a.${w.name}'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
      content: SizedBox(
        width: 360,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('a.${w.name}Hint'), style: TextStyle(fontSize: 13.5, height: 1.45, color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          if (w == _Asked.out)
            CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, dense: true, title: Text(tr('a.clear'), style: const TextStyle(fontSize: 14)), value: _clear, onChanged: (v) => setState(() => _clear = v!))
          else
            SecretField(controller: _pw, label: tr(w == _Asked.change ? 'a.newPw' : 'password'), fresh: w == _Asked.change, autofocus: true, onChanged: (_) => setState(() {}), onSubmitted: (_) => unawaited(_go())),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: TextStyle(color: cs.error))),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('cancel'))),
        FilledButton(
          style: w == _Asked.delete ? FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError) : null,
          onPressed: _full && !_busy ? _go : null,
          child: Text(tr('a.${w.name}')),
        ),
      ],
    );
  }
}
