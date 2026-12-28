import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:nativeapi/nativeapi.dart' show UrlOpener;

import '../core/config.dart';
import '../core/meet.dart';
import '../desktop.dart';
import '../i18n.dart';
import '../state.dart';
import '../version.dart';
import 'knock.dart';
import 'start.dart' show choosePassword;
import 'update.dart';

void openUrl(String url) => UrlOpener.instance.open(url);

Future<void> showSettings(BuildContext context) => showDialog<void>(context: context, builder: (_) => const _Settings());

class _Settings extends StatefulWidget {
  const _Settings();
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  late final _name = TextEditingController(text: app.name);
  late bool _auto = isDesktop && Desktop.autostart;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _password() async {
    await choosePassword(context);
    if (mounted && isDesktop) setState(() => _auto = Desktop.autostart);
  }

  Future<void> _server() async {
    final url = TextEditingController(text: app.ownServer?.url), key = TextEditingController(text: app.ownServer?.key);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('s.server'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w600)),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('s.serverHint'), style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 14),
            TextField(controller: url, decoration: InputDecoration(labelText: tr('s.serverUrl'), hintText: 'https://….supabase.co')),
            const SizedBox(height: 10),
            TextField(controller: key, decoration: InputDecoration(labelText: tr('s.serverKey'))),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () {
                unawaited(app.useServer(null));
                Navigator.pop(context);
              },
              child: Text(tr('s.standard'))),
          FilledButton(
              onPressed: () {
                final s = MeetServer(url.text.trim().replaceFirst(RegExp(r'/+$'), ''), key.text.trim());
                if (!s.usable) return;
                unawaited(app.useServer(s));
                Navigator.pop(context);
              },
              child: Text(tr('save'))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final cs = Theme.of(context).colorScheme;
          Widget title(String k) => Padding(
                padding: const EdgeInsets.only(top: 18, bottom: 4),
                child: Text(tr(k), style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: cs.primary)),
              );
          Widget toggle(String k, bool v, void Function(bool) f, [String? hint]) =>
              SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(tr(k)), subtitle: hint == null ? null : Text(tr(hint)), value: v, onChanged: f);
          return Dialog(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 760),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 14, 10, 6),
                  child: Row(children: [
                    Expanded(child: Text(tr('settings'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600))),
                    IconButton(tooltip: tr('close'), onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
                  ]),
                ),
                Flexible(
                  child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(24, 0, 24, 20), children: [
                    title('s.device'),
                    const SizedBox(height: 8),
                    TextField(
                        controller: _name,
                        maxLength: 40,
                        decoration: InputDecoration(labelText: tr('s.name'), counterText: ''),
                        onChanged: (v) {
                          if (v.trim().isNotEmpty) app.change(() => app.name = v.trim());
                          app.syncSoon();
                        }),
                    const SizedBox(height: 6),
                    if (canHost) ...[
                      toggle('s.open', app.open, (v) => app.change(() => app.open = v)),
                      toggle('s.ask', app.askOpen, (v) => app.change(() => app.askOpen = v), 's.askHint'),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr('s.always')),
                        subtitle: Text(tr(app.alwaysKey == null ? 's.alwaysOff' : 's.alwaysOn')),
                        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                          if (app.alwaysKey != null) IconButton(tooltip: tr('delete'), onPressed: () => unawaited(app.setAlways(null)), icon: const Icon(Icons.delete_outline)),
                          FilledButton.tonal(onPressed: _password, child: Text(tr(app.alwaysKey == null ? 's.set' : 's.changePw'))),
                        ]),
                      ),
                    ],
                    if (isDesktop) ...[
                      toggle('s.autostart', _auto, (v) {
                        Desktop.setAutostart(v);
                        setState(() => _auto = Desktop.autostart);
                      }),
                      toggle('s.stay', app.stay, (v) => app.change(() => app.stay = v), 's.stayHint'),
                    ],
                    if (canHost) ...[
                      title('s.allowed'),
                      PermSwitches(app.allowed, (p) => app.change(() => app.allowed = p)),
                    ],
                    title('s.look'),
                    const SizedBox(height: 6),
                    SegmentedButton<ThemeMode>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: ThemeMode.system, icon: const Icon(Icons.brightness_auto_outlined, size: 18), label: Text(tr('s.system'))),
                        ButtonSegment(value: ThemeMode.light, icon: const Icon(Icons.light_mode_outlined, size: 18), label: Text(tr('s.light'))),
                        ButtonSegment(value: ThemeMode.dark, icon: const Icon(Icons.dark_mode_outlined, size: 18), label: Text(tr('s.dark'))),
                      ],
                      selected: {app.theme},
                      onSelectionChanged: (s) => app.change(() => app.theme = s.first),
                    ),
                    const SizedBox(height: 14),
                    Row(children: [
                      Expanded(child: Text(tr('s.language'))),
                      DropdownButton<String?>(
                        value: app.language,
                        underline: const SizedBox(),
                        items: [
                          DropdownMenuItem(child: Text(tr('s.system'))),
                          for (final e in languageNames.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
                        ],
                        onChanged: (v) => app.change(() => app.language = v),
                      ),
                    ]),
                    Row(children: [
                      Text(tr('s.size')),
                      Expanded(child: Slider(value: app.textScale, min: 0.8, max: 1.6, divisions: 8, label: '${(app.textScale * 100).round()}%', onChanged: (v) => app.change(() => app.textScale = v))),
                      Text('${(app.textScale * 100).round()}%'),
                    ]),
                    toggle('s.bold', app.bold, (v) => app.change(() => app.bold = v)),
                    if (canHost) ...[
                      title('s.control'),
                      toggle('s.swap', app.swapCommand, (v) => app.change(() => app.swapCommand = v)),
                    ],
                    title('s.net'),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.hub_outlined),
                      title: Text(tr('s.server')),
                      subtitle: Text(app.ownServer == null ? tr('s.serverStd') : tr('s.serverOwn', [Uri.parse(app.ownServer!.url).host])),
                      onTap: _server,
                    ),
                    title('s.about'),
                    ListTile(contentPadding: EdgeInsets.zero, leading: Image.asset('assets/icon.png', width: 28), title: const Text('IngUn Desk'), subtitle: Text('$appBuild')),
                    const UpdateSettings(),
                    ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.public), title: Text(tr('s.site')), onTap: () => openUrl(website)),
                    ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.description_outlined), title: Text(tr('s.licenses')), onTap: () => showLicensePage(context: context, applicationName: 'IngUn Desk', applicationVersion: '$appBuild')),
                  ]),
                ),
              ]),
            ),
          );
        },
      );
}
