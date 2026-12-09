import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'l10n.dart';
import 'store.dart';

const Color kR = Color(0xFFFF5D8F);
const Color kO = Color(0xFFFFB07C);
const Color kBg = Color(0xFF1A0A26);
const Color kTop = Color(0xFF2D1240);
const Color kMid = Color(0xFF5B2A76);
const Color kBot = Color(0xFFA1457F);

LinearGradient get kBgGradient => const LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [kTop, kMid, kBot], stops: [0, .55, 1]);

/// Band metadata: (labelKey resolved via S.t, color, descriptionKey).
({String label, Color color, String desc}) bandInfo(String band) => switch (band) {
      'high' => (label: S.t('higherRisk'), color: const Color(0xFFFF5D8F), desc: S.t('higherRiskD')),
      'moderate' => (label: S.t('moderateRisk'), color: const Color(0xFFFFB020), desc: S.t('moderateRiskD')),
      _ => (label: S.t('lowerRisk'), color: const Color(0xFF3ECF8E), desc: S.t('lowerRiskD')),
    };

class FHScaffold extends StatefulWidget {
  final Widget child;
  final bool particles;
  final VoidCallback? onBurst;
  const FHScaffold({super.key, required this.child, this.particles = true, this.onBurst});

  @override
  State<FHScaffold> createState() => FHScaffoldState();
}

class FHScaffoldState extends State<FHScaffold> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 16))..repeat();

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      body: Stack(children: [
        // aurora blobs
        AnimatedBuilder(animation: _c, builder: (_, __) {
          final t = _c.value * 2 * math.pi;
          return Stack(children: [
            Positioned(top: -80 + 20 * math.sin(t), left: -60 + 14 * math.cos(t),
                child: _blob(280, const Color(0x66FF5D8F))),
            Positioned(top: 120 + 18 * math.cos(t * .7), right: -90 + 12 * math.sin(t * .8),
                child: _blob(300, const Color(0x667B5CFF))),
            Positioned(bottom: -100 + 16 * math.sin(t * .9 + 2), left: 40 + 10 * math.cos(t),
                child: _blob(280, const Color(0x55FFB07C))),
          ]);
        }),
        Positioned.fill(child: Container(decoration: BoxDecoration(gradient: kBgGradient))),
        // main gradient content
        SafeArea(child: LayoutBuilder(builder: (context, c) {
          final content = Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: widget.child);
          return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 430), child: content));
        })),
        if (widget.particles) const Positioned.fill(child: IgnorePointer(child: _ParticleField())),
      ]),
    );
  }

  Widget _blob(double size, Color color) => Container(
      width: size, height: size,
      decoration: BoxDecoration(shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, Colors.transparent], stops: const [0, .7])));
}

/// Ambient floating particles (like the web canvas).
class _ParticleField extends StatefulWidget {
  const _ParticleField();
  @override
  State<_ParticleField> createState() => _ParticleFieldState();
}

class _P {
  double x, y, r, v, a;
  _P(this.x, this.y, this.r, this.v, this.a);
}

class _ParticleFieldState extends State<_ParticleField> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late List<_P> _ps;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
    _ps = List.generate(30, (_) => _P(0, 0, 0, 0, 0));
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      _size = c.biggest;
      if (_ps.first.x == 0 && _size.width > 0) {
        final rnd = math.Random();
        for (var i = 0; i < _ps.length; i++) {
          _ps[i] = _P(rnd.nextDouble() * _size.width, rnd.nextDouble() * _size.height,
              rnd.nextDouble() * 1.8 + .8, rnd.nextDouble() * .4 + .1, rnd.nextDouble() * 6.3);
        }
      }
      return AnimatedBuilder(animation: _c, builder: (_, __) {
        final dt = _c.value; // seconds-ish tick
        for (final p in _ps) {
          p.y -= p.v * 8 * dt; p.x += math.sin(p.a += .012) * .35;
          if (p.y < -5) { p.y = _size.height + 5; p.x = (_ps.indexOf(p) * 37.0) % _size.width; }
        }
        return CustomPaint(painter: _ParticlePainter(_ps));
      });
    });
  }
}

class _ParticlePainter extends CustomPainter {
  final List<_P> ps;
  _ParticlePainter(this.ps);
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = const Color(0x66FFFFFF)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    for (final p in ps) {
      canvas.drawCircle(Offset(p.x, p.y), p.r, paint..color = const Color(0x66FFFFFF));
    }
  }

  @override
  bool shouldRepaint(_) => true;
}

/// One-shot confetti burst on the result screen.
class BurstOverlay extends StatefulWidget {
  final Color color;
  final Widget child;
  const BurstOverlay({super.key, required this.color, required this.child});
  @override
  State<BurstOverlay> createState() => _BurstOverlayState();
}

class _BurstOverlayState extends State<BurstOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
    ..addStatusListener((s) { if (s == AnimationStatus.completed) _c.stop(); });
  late final List<_B> _parts;

  @override
  void initState() {
    super.initState();
    final rnd = math.Random();
    _parts = List.generate(90, (_) {
      final a = rnd.nextDouble() * 2 * math.pi, s = rnd.nextDouble() * 7 + 2;
      return _B(math.cos(a) * s, math.sin(a) * s - 3, rnd.nextDouble() * 3 + 1.4, rnd.nextDouble() * 6.3,
          rnd.nextDouble() < .33 ? widget.color : (rnd.nextDouble() < .5 ? const Color(0xFFFFB07C) : Colors.white));
    });
    _c.forward();
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      widget.child,
      Positioned.fill(child: IgnorePointer(child: AnimatedBuilder(
        animation: _c, builder: (_, __) => CustomPaint(painter: _BurstPainter(_parts, _c.value))))),
    ]);
  }
}

class _B { double vx, vy, r, rot; Color c; _B(this.vx, this.vy, this.r, this.rot, this.c); }

class _BurstPainter extends CustomPainter {
  final List<_B> parts; final double t;
  _BurstPainter(this.parts, this.t);
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2, cy = size.height * .3;
    final paint = Paint();
    for (final p in parts) {
      final life = (1 - t * 1.4).clamp(0.0, 1.0);
      if (life <= 0) continue;
      final x = cx + p.vx * t * 60, y = cy + (p.vy * t * 60 + 130 * t * t);
      paint.color = p.c.withOpacity(life);
      canvas.save();
      canvas.translate(x, y); canvas.rotate(p.rot + t * 4);
      canvas.drawCircle(Offset.zero, p.r, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _BurstPainter old) => old.t != t;
}

// ---------- basic components ----------
class FHButton extends StatelessWidget {
  final String text; final VoidCallback? onTap; final Color? bg; final bool loading;
  const FHButton(this.text, {super.key, this.onTap, this.bg, this.loading = false});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(duration: const Duration(milliseconds: 150),
        width: double.infinity, padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(colors: bg != null ? [bg!, bg!] : const [kR, kO], begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: [BoxShadow(color: kR.withOpacity(.33), blurRadius: 30, offset: const Offset(0, 10))]),
        child: Center(child: loading
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
            : Text(text, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600, fontFamily: 'Poppins'))),
      ),
    );
  }
}

class FHCard extends StatelessWidget {
  final Widget child; final EdgeInsetsGeometry? padding; final VoidCallback? onTap;
  const FHCard({super.key, required this.child, this.padding, this.onTap});
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: padding ?? const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0x24FFFFFF),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0x22FFFFFF)),
          boxShadow: [BoxShadow(color: const Color(0x551A0A26), blurRadius: 40, offset: const Offset(0, 12))]),
        child: child,
      ),
    );
  }
}

class FHInput extends StatelessWidget {
  final TextEditingController? controller; final String? hint; final bool obscure; final TextInputType? keyboard;
  final ValueChanged<String>? onChanged; final Widget? suffix; final int maxLines;
  const FHInput({super.key, this.controller, this.hint, this.obscure = false, this.keyboard, this.onChanged, this.suffix, this.maxLines = 1});
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x2EFFFFFF))),
      child: TextField(
        controller: controller, obscureText: obscure, keyboardType: keyboard, onChanged: onChanged,
        maxLines: maxLines,
        style: const TextStyle(color: Colors.white, fontSize: 15, fontFamily: 'Poppins'),
        decoration: InputDecoration(
          hintText: hint, hintStyle: const TextStyle(color: Color(0x80FFFFFF)),
          border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          suffixIcon: suffix,
        ),
      ),
    );
  }
}

class FHLabel extends StatelessWidget {
  final String text; final Widget? trailing;
  const FHLabel(this.text, {super.key, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6, bottom: 6),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [Text(text, style: const TextStyle(fontSize: 13, color: Color(0xCCFFFFFF), fontFamily: 'Poppins')),
                if (trailing != null) trailing!]),
      );
}

/// Yes/No segmented buttons used across the quiz.
class YesNo extends StatelessWidget {
  final String label; final int? value; final ValueChanged<int> onPick;
  const YesNo(this.label, {super.key, this.value, required this.onPick});
  @override
  Widget build(BuildContext context) {
    Widget btn(String txt, int v) {
      final on = value == v;
      return Expanded(child: GestureDetector(
        onTap: () => onPick(v),
        child: AnimatedContainer(duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: on ? const LinearGradient(colors: [kR, kO], begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
            border: Border.all(color: on ? Colors.transparent : const Color(0x2EFFFFFF)),
            color: on ? null : Colors.transparent,
            boxShadow: on ? [BoxShadow(color: kR.withOpacity(.4), blurRadius: 16)] : null),
          child: Center(child: Text(txt, style: const TextStyle(color: Colors.white, fontSize: 15, fontFamily: 'Poppins'))),
        ),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(label, style: const TextStyle(fontSize: 13, color: Color(0xCCFFFFFF), fontFamily: 'Poppins'))),
      Row(children: [btn(S.t('yes'), 1), const SizedBox(width: 10), btn(S.t('no'), 0)]),
      const SizedBox(height: 14),
    ]);
  }
}

class FHSlider extends StatelessWidget {
  final String label; final double value; final ValueChanged<double> onChanged;
  const FHSlider(this.label, {super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(padding: const EdgeInsets.only(bottom: 4),
          child: RichText(text: TextSpan(children: [
            TextSpan(text: '$label: ', style: const TextStyle(fontSize: 13, color: Color(0xCCFFFFFF), fontFamily: 'Poppins')),
            TextSpan(text: '${value.round()}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kO, fontFamily: 'Poppins')),
          ]))),
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          activeTrackColor: kR, inactiveTrackColor: const Color(0x24FFFFFF),
          thumbColor: Colors.white, overlayColor: kR.withOpacity(.2), trackHeight: 8,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 14)),
        child: Slider(min: 0, max: 10, divisions: 10, value: value, onChanged: onChanged),
      ),
      const SizedBox(height: 6),
    ]);
  }
}

class StepBar extends StatelessWidget {
  final int step, total;
  const StepBar(this.step, this.total, {super.key});
  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < total; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: AnimatedContainer(duration: const Duration(milliseconds: 500),
            height: 5, decoration: BoxDecoration(borderRadius: BorderRadius.circular(5),
              gradient: i <= step ? const LinearGradient(colors: [kR, kO]) : null,
              color: i <= step ? null : const Color(0x2EFFFFFF)))),
        ],
      ]);
}

/// Bottom navigation with sliding gradient indicator (patient or clinician variant).
class FHNav extends StatelessWidget {
  final int selected; final bool clinician; final Store store;
  const FHNav({super.key, required this.selected, required this.clinician, required this.store});
  @override
  Widget build(BuildContext context) {
    final items = clinician
        ? [('📊', S.t('overview'), () => store.go(Screen.clinicianHome)),
           ('🧑‍⚕️', S.t('patients'), () => store.go(Screen.patients)),
           ('👤', S.t('profile'), () => store.go(Screen.profile))]
        : [('🏠', S.t('home'), () => store.go(Screen.patientHome, d: -1)),
           ('✨', S.t('checkin'), () { store.answers = {}; store.quizStep = 1; store.go(Screen.quiz); }),
           ('👤', S.t('profile'), () => store.go(Screen.profile))];
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xD92D1240), borderRadius: BorderRadius.circular(28),
        border: Border.all(color: const Color(0x22FFFFFF)),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(.6), blurRadius: 40, offset: const Offset(0, 14))]),
      child: Row(children: [
        for (var i = 0; i < items.length; i++)
          Expanded(child: GestureDetector(
            onTap: items[i].$3,
            child: AnimatedContainer(duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutBack,
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: i == selected ? const LinearGradient(colors: [kR, kO], begin: Alignment.topLeft, end: Alignment.bottomRight) : null),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(items[i].$1, style: const TextStyle(fontSize: 20)),
                const SizedBox(height: 2),
                Text(items[i].$2, style: TextStyle(fontSize: 11, color: i == selected ? Colors.white : const Color(0x99FFFFFF), fontFamily: 'Poppins')),
              ]),
            ),
          )),
      ]),
    );
  }
}

class FHAvatar extends StatelessWidget {
  final String? name; final double size;
  const FHAvatar(this.name, {super.key, this.size = 44});
  @override
  Widget build(BuildContext context) => Container(
        width: size, height: size,
        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [kR, kO])),
        child: Center(child: Text(((name ?? '?').isEmpty ? '?' : name![0]).toUpperCase(),
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * .45, fontFamily: 'Poppins'))),
      );
}

/// Circular risk gauge with animated sweep + count-up percentage.
class RingGauge extends StatelessWidget {
  final double probability; final String band;
  const RingGauge(this.probability, this.band, {super.key});
  @override
  Widget build(BuildContext context) {
    final info = bandInfo(band);
    final pct = (probability * 100).round();
    return SizedBox(width: 200, height: 200, child: Stack(alignment: Alignment.center, children: [
      CustomPaint(size: const Size(200, 200), painter: _RingPainter(probability, info.color)),
      Column(mainAxisSize: MainAxisSize.min, children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: pct.toDouble()), duration: const Duration(milliseconds: 900),
          builder: (_, v, __) => Text('${v.round()}%', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins'))),
        Text(info.label, style: TextStyle(fontSize: 13, color: Colors.white.withOpacity(.7), fontFamily: 'Poppins')),
      ]),
    ]));
  }
}

class _RingPainter extends CustomPainter {
  final double p; final Color color;
  _RingPainter(this.p, this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2 - 10;
    final bg = Paint()..color = const Color(0x22FFFFFF)..style = PaintingStyle.stroke..strokeWidth = 12;
    canvas.drawCircle(c, r, bg);
    final fg = Paint()
      ..color = color..style = PaintingStyle.stroke..strokeWidth = 12..strokeCap = StrokeCap.round
      ..shader = SweepGradient(colors: [color, color.withOpacity(.4)], startAngle: 0, endAngle: math.pi * 2)
          .createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * p.clamp(0, 1), false, fg);
  }

  @override
  bool shouldRepaint(cov) => true;
}

class FHChips extends StatelessWidget {
  final List<String> items;
  const FHChips(this.items, {super.key});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final x in items)
          Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0x1AFFFFFF))),
            child: Text(x, style: const TextStyle(fontSize: 12.5, color: Colors.white, fontFamily: 'Poppins'))),
      ]);
}

class FHPill extends StatelessWidget {
  final String text; final Color? color;
  const FHPill(this.text, {super.key, this.color});
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: const Color(0x22FFFFFF), borderRadius: BorderRadius.circular(12)),
      child: Text(text, style: TextStyle(fontSize: 11, color: color ?? Colors.white70, fontFamily: 'Poppins')));
}

class FHToggle extends StatelessWidget {
  final bool on; final VoidCallback onTap;
  const FHToggle(this.on, {super.key, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(duration: const Duration(milliseconds: 300),
          width: 52, height: 30, decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), color: on ? kR : const Color(0x33FFFFFF)),
          child: AnimatedAlign(duration: const Duration(milliseconds: 300), alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(margin: const EdgeInsets.symmetric(horizontal: 3), width: 24, height: 24,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white))),
        ),
      );
}

class FHSelect extends StatelessWidget {
  final String? value; final List<String> options; final ValueChanged<String?> onChanged; final String? hint;
  const FHSelect({super.key, this.value, required this.options, required this.onChanged, this.hint});
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x2EFFFFFF))),
      child: DropdownButtonHideUnderline(child: DropdownButton<String>(
        value: value, isExpanded: true, dropdownColor: const Color(0xFF2D1240),
        hint: Text(hint ?? '', style: const TextStyle(color: Color(0x80FFFFFF), fontFamily: 'Poppins')),
        style: const TextStyle(color: Colors.white, fontSize: 15, fontFamily: 'Poppins'),
        icon: const Icon(Icons.keyboard_arrow_down, color: Colors.white70),
        items: [for (final o in options) DropdownMenuItem(value: o, child: Text(o))],
        onChanged: onChanged,
      )),
    );
  }
}

/// Styled logo — same flame-in-ring mark as the web app.
class FHLogo extends StatelessWidget {
  final double width;
  const FHLogo({super.key, this.width = 110});
  static const svg = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#ffb07c"/><stop offset="1" stop-color="#ff5d8f"/></linearGradient></defs><circle cx="32" cy="32" r="30" fill="#ffffff14" stroke="url(#g)" stroke-width="2"/><path d="M32 10c4 10 15 15 15 29a15 15 0 0 1-30 0c0-8 4-12 8-16 0 6 3 9 6 9 2-8-2-13 1-22z" fill="url(#g)"/></svg>''';
  @override
  Widget build(BuildContext context) => SvgPicture.string(svg, width: width, height: width);
}

/// Toast overlay — call Store.toastController.listen in main.
class FHToastHost extends StatefulWidget {
  final Widget child;
  const FHToastHost({super.key, required this.child});
  @override
  State<FHToastHost> createState() => _FHToastHostState();
}

class _FHToastHostState extends State<FHToastHost> {
  final List<_T> _items = [];
  @override
  void initState() {
    super.initState();
    Store.toastController.listen((m) {
      setState(() => _items.add(_T(m)));
      Future.delayed(const Duration(milliseconds: 3300), () {
        if (mounted && _items.isNotEmpty) setState(() => _items.removeAt(0));
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      widget.child,
      Positioned(top: MediaQuery.of(context).padding.top + 16, left: 0, right: 0,
          child: IgnorePointer(child: Column(children: [
            for (final t in _items)
              Container(margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(color: const Color(0xF22D1240), borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0x33FFFFFF))),
                child: Text(t.msg, style: const TextStyle(fontSize: 13, color: Colors.white, fontFamily: 'Poppins'))),
          ]))),
    ]);
  }
}

class _T { final String msg; _T(this.msg); }

class FHSkeleton extends StatelessWidget {
  final double height, width;
  const FHSkeleton({super.key, required this.height, this.width = double.infinity});
  @override
  Widget build(BuildContext context) => Container(width: width == double.infinity ? null : width, height: height,
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(24)));
}

/// Simple date formatting matching the web `dt()`.
String fhDate(dynamic d) {
  final dt = d is DateTime ? d : DateTime.tryParse('$d') ?? DateTime.now();
  const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
}
