import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'text.dart';

/// Small moving pictures of what the app does, drawn with its own colors so
/// they follow the language and the light or dark theme. [t] runs from 0 to 1.
class Scene extends StatelessWidget {
  const Scene(this.index, this.t, {super.key});
  final int index;
  final double t;

  @override
  Widget build(BuildContext context) => switch (index) {
        0 => _Control(t),
        1 => _Every(t),
        2 => _Safe(t),
        _ => _Send(t),
      };
}

/// How far [t] is between [a] and [b], eased.
double _part(double t, double a, double b) => Curves.easeInOutCubic.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

const _folder = (Icons.folder_rounded, Color(0xFFE5A93C));
const _photo = (Icons.image_outlined, Color(0xFF3B9E6E));
const _pdf = (Icons.picture_as_pdf_outlined, Color(0xFFD64545));
const _doc = (Icons.article_outlined, Color(0xFF3F7FD1));
const _film = (Icons.movie_outlined, Color(0xFFB45BC4));

class _Box extends StatelessWidget {
  const _Box({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      clipBehavior: Clip.antiAlias,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: child,
    );
  }
}

/// Someone else's desktop: a window, a mouse that moves, and what it opens.
class _Control extends StatelessWidget {
  const _Control(this.t);
  final double t;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final go = _part(t, 0.12, 0.38), open = _part(t, 0.42, 0.56), back = _part(t, 0.66, 0.84);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      final x = w * (0.72 - 0.58 * go + 0.40 * back), y = h * (0.72 - 0.44 * go + 0.26 * back);
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Stack(children: [
          const Positioned.fill(child: CustomPaint(painter: _Wall())),
          for (final (i, icon) in [_folder, _photo, _doc].indexed)
            Positioned(
              left: 14,
              top: 14 + i * 50,
              child: Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: i == 1 && go == 1 ? 0.95 : 0.8), borderRadius: BorderRadius.circular(9)),
                child: Icon(icon.$1, color: icon.$2, size: 23),
              ),
            ),
          Positioned(
            left: w * 0.26,
            top: h * 0.12,
            width: w * 0.66,
            height: h * 0.66,
            child: Opacity(
              opacity: open,
              child: Transform.scale(
                scale: 0.85 + 0.15 * open,
                alignment: Alignment.centerLeft,
                child: Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(8), boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 18, offset: Offset(0, 8))]),
                  child: Column(children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Row(children: [
                        Expanded(child: Text('${st('demoBeach')}.jpg', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600))),
                        Icon(Icons.close, size: 13, color: cs.onSurfaceVariant),
                      ]),
                    ),
                    const Expanded(child: SizedBox.expand(child: CustomPaint(painter: _View(1)))),
                  ]),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: 26,
            child: ColoredBox(
              color: const Color(0xCC0B1530),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (final c in const [Color(0xFF3FE39A), Color(0xFFE5A93C), Color(0xFFB45BC4), Color(0xFF3B9E6E)])
                  Container(width: 13, height: 13, margin: const EdgeInsets.symmetric(horizontal: 5), decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3.5))),
              ]),
            ),
          ),
          Positioned(left: x, top: y, child: const Icon(Icons.near_me, size: 24, color: Colors.white, shadows: [Shadow(blurRadius: 5)])),
        ]),
      );
    });
  }
}

class _Wall extends CustomPainter {
  const _Wall();
  @override
  void paint(Canvas c, Size s) {
    c.drawRect(Offset.zero & s, Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF7A3FE0), Color(0xFF08804F), Color(0xFF12C5EE)]).createShader(Offset.zero & s));
  }

  @override
  bool shouldRepaint(_Wall old) => false;
}

/// One device in the middle, reaching every other kind.
class _Every extends StatelessWidget {
  const _Every(this.t);
  final double t;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const all = [(Icons.desktop_windows_outlined, 'Windows'), (Icons.laptop_mac, 'macOS'), (Icons.computer, 'Linux'), (Icons.phone_android, 'Android')];
    final at = min(3, (t * 4).floor());
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      Offset spot(int i) => Offset(i.isEven ? w * 0.17 : w * 0.83, i < 2 ? h * 0.24 : h * 0.76);
      final mid = Offset(w / 2, h / 2);
      return Stack(children: [
        Positioned.fill(child: CustomPaint(painter: _Lines([for (var i = 0; i < 4; i++) spot(i)], mid, at, (t * 4) % 1, cs.outlineVariant, cs.primary))),
        for (final (i, (icon, name)) in all.indexed)
          Positioned(
            left: spot(i).dx - 46,
            top: spot(i).dy - 38,
            width: 92,
            height: 76,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: i == at ? cs.primary : cs.outlineVariant, width: i == at ? 2 : 1)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Icon(icon, size: 28, color: i == at ? cs.primary : cs.onSurfaceVariant),
                const SizedBox(height: 4),
                Text(name, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
        Positioned(left: mid.dx - 38, top: mid.dy - 38, child: Image.asset('assets/icon.png', width: 76, height: 76, filterQuality: FilterQuality.medium)),
      ]);
    });
  }
}

class _Lines extends CustomPainter {
  const _Lines(this.ends, this.mid, this.at, this.t, this.quiet, this.lit);
  final List<Offset> ends;
  final Offset mid;
  final int at;
  final double t;
  final Color quiet, lit;
  @override
  void paint(Canvas c, Size s) {
    for (final (i, e) in ends.indexed) {
      c.drawLine(mid, e, Paint()..color = i == at ? lit : quiet..strokeWidth = 2);
    }
    for (final k in [0.0, 0.33, 0.66]) {
      c.drawCircle(Offset.lerp(mid, ends[at], (t * 1.5 + k) % 1)!, 4.5, Paint()..color = lit);
    }
  }

  @override
  bool shouldRepaint(_Lines old) => old.t != t || old.at != at || old.quiet != quiet;
}

/// Both people see the same number, and one of them agrees.
class _Safe extends StatelessWidget {
  const _Safe(this.t);
  final double t;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final come = _part(t, 0.04, 0.16), code = _part(t, 0.22, 0.36), press = _part(t, 0.56, 0.62), yes = _part(t, 0.66, 0.76);
    return Center(
      child: Opacity(
        opacity: come,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - come)),
          child: Container(
            width: 300,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: cs.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: cs.outlineVariant)),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.laptop_mac, color: cs.primary, size: 24),
                const SizedBox(width: 10),
                Expanded(child: Text(st('demoAsk'), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
              ]),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(8)),
                child: Opacity(opacity: code, child: const Text('482 913', textAlign: TextAlign.center, style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700))),
              ),
              const SizedBox(height: 12),
              Transform.scale(
                scale: 1 - 0.05 * sin(pi * press),
                child: Container(
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: Color.lerp(cs.primary, const Color(0xFF2FA36B), yes), borderRadius: BorderRadius.circular(20)),
                  child: yes > 0.5
                      ? const Icon(Icons.check, color: Colors.white, size: 22)
                      : Text(st('demoYes'), style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w600, fontSize: 14)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Three seaside views: noon, sunset, and night.
class _View extends CustomPainter {
  const _View(this.i);
  final int i;
  @override
  void paint(Canvas c, Size s) {
    final (sky, sun, far, sea, sand) = const [
      (Color(0xFFBFE6F2), Color(0xFFFFF3C4), Color(0xFF6FA98C), Color(0xFF3FA7B8), Color(0xFFF0DDB2)),
      (Color(0xFFF7B27A), Color(0xFFFFE3A0), Color(0xFF8A5A6B), Color(0xFFC96F5A), Color(0xFF6B4552)),
      (Color(0xFF16283F), Color(0xFFF3F1E2), Color(0xFF0E1C2D), Color(0xFF1F4460), Color(0xFF2B3A48)),
    ][i];
    final w = s.width, h = s.height;
    final f = Paint()..color = sky;
    c.drawRect(Offset.zero & s, f);
    c.drawCircle(Offset(w * (i == 1 ? 0.55 : 0.74), h * (i == 1 ? 0.50 : 0.24)), h * 0.10, f..color = sun);
    c.drawPath(
        Path()
          ..moveTo(0, h * 0.58)
          ..quadraticBezierTo(w * 0.16, h * (0.30 + i * 0.05), w * 0.36, h * 0.50)
          ..quadraticBezierTo(w * 0.46, h * 0.42, w * 0.62, h * 0.58)
          ..close(),
        f..color = far);
    c.drawRect(Rect.fromLTRB(0, h * 0.57, w, h), f..color = sea);
    c.drawPath(
        Path()
          ..moveTo(0, h * 0.86)
          ..quadraticBezierTo(w * 0.4, h * 0.72, w, h * 0.88)
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
        f..color = sand);
    // A small sailing boat.
    final x = w * 0.70, y = h * 0.66, k = h * 0.09;
    c.drawPath(Path()..moveTo(x, y - k * 1.6)..lineTo(x + k, y - k * 0.2)..lineTo(x, y - k * 0.2)..close(), f..color = sun);
    c.drawPath(Path()..moveTo(x - k * 0.8, y)..lineTo(x + k * 1.2, y)..lineTo(x + k * 0.8, y + k * 0.45)..lineTo(x - k * 0.4, y + k * 0.45)..close(), f..color = sun);
  }

  @override
  bool shouldRepaint(_View old) => old.i != i;
}

class _Send extends StatelessWidget {
  const _Send(this.t);
  final double t;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget machine(IconData i) => Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(color: cs.surface, shape: BoxShape.circle, border: Border.all(color: cs.outlineVariant)),
          child: Icon(i, size: 30, color: cs.primary),
        );
    final files = [(_film, '${st('demoTrip')}.mp4', 0.06, 0.78), (_photo, '${st('demoBeach')}.jpg', 0.10, 0.40), (_pdf, '${st('demoPlan')}.pdf', 0.30, 0.62)];
    return Column(children: [
      SizedBox(
        height: 92,
        child: Row(children: [
          const SizedBox(width: 24),
          machine(Icons.laptop_mac_outlined),
          Expanded(
            child: LayoutBuilder(
              builder: (_, box) => Stack(alignment: Alignment.centerLeft, children: [
                const SizedBox(height: 10, width: double.infinity),
                Container(height: 2, color: cs.outlineVariant),
                for (var i = 0; i < 3; i++)
                  if (t < 0.80)
                    Positioned(
                      left: ((t * 3 + i / 3) % 1) * (box.maxWidth - 10),
                      child: Container(width: 10, height: 10, decoration: BoxDecoration(color: cs.primary, shape: BoxShape.circle)),
                    ),
              ]),
            ),
          ),
          machine(Icons.phone_android),
          const SizedBox(width: 24),
        ]),
      ),
      Expanded(
        child: _Box(
          child: Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            for (final (icon, name, a, b) in files)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(children: [
                  Icon(icon.$1, color: icon.$2, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
                      const SizedBox(height: 4),
                      ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: LinearProgressIndicator(value: ((t - a) / (b - a)).clamp(0, 1), minHeight: 4, backgroundColor: cs.surfaceContainerHighest)),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Icon(Icons.check_circle, size: 18, color: cs.primary.withValues(alpha: _part(t, b, b + 0.04))),
                ]),
              ),
          ]),
        ),
      ),
    ]);
  }
}
