import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'l10n.dart';
import 'store.dart';

const Color kR = Color(0xFFD4568C);
const Color kO = Color(0xFFEC9A63);
const Color kV = Color(0xFF8B6FD8);
const Color kBg = Color(0xFFFBF0F5);
const Color kTop = Color(0xFFFFF7FA);
const Color kMid = Color(0xFFFBE7F0);
const Color kBot = Color(0xFFF6D5E4);

/// Light-theme ink scale (replaces the old white-alpha text colours).
const Color kInk = Color(0xFF3B2334);
const Color kInk2 = Color(0xB33B2334);
const Color kInk3 = Color(0x8A3B2334);
const Color kInk4 = Color(0x593B2334);
const Color kLine = Color(0x143B2334);
const Color kCard = Color(0xFFFFFFFF);

LinearGradient get kBgGradient => const LinearGradient(
    begin: Alignment.topLeft, end: Alignment.bottomRight,
    colors: [kTop, kMid, kBot], stops: [0, .55, 1]);

/// Band metadata: (labelKey resolved via S.t, color, descriptionKey).
({String label, Color color, String desc}) bandInfo(String band) => switch (band) {
      'high' => (label: S.t('higherRisk'), color: const Color(0xFFF87171), desc: S.t('higherRiskD')),
      'moderate' => (label: S.t('moderateRisk'), color: const Color(0xFFFBBF24), desc: S.t('moderateRiskD')),
      _ => (label: S.t('lowerRisk'), color: const Color(0xFF3ECF8E), desc: S.t('lowerRiskD')),
    };

class FHScaffold extends StatefulWidget {
  final Widget child;
  final bool particles;
  final VoidCallback? onBurst;
  const FHScaffold({super.key, required this.child, this.particles = false, this.onBurst});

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
                child: _blob(280, const Color(0x5CE88BBE))),
            Positioned(top: 120 + 18 * math.cos(t * .7), right: -90 + 12 * math.sin(t * .8),
                child: _blob(300, const Color(0x5CB7A5F2))),
            Positioned(bottom: -100 + 16 * math.sin(t * .9 + 2), left: 40 + 10 * math.cos(t),
                child: _blob(280, const Color(0x55F5C6A4))),
          ]);
        }),
        Positioned.fill(child: Container(decoration: BoxDecoration(gradient: kBgGradient))),
        // main gradient content — pinned to the top so back buttons and step
        // bars always sit at the top-left of the screen.
        SafeArea(child: LayoutBuilder(builder: (context, c) {
          final content = Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: widget.child);
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 430), child: content),
          );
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
    final paint = Paint()..color = kInk4..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    for (final p in ps) {
      canvas.drawCircle(Offset(p.x, p.y), p.r, paint..color = kInk4);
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
          rnd.nextDouble() < .33 ? widget.color : (rnd.nextDouble() < .5 ? kO : kInk));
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
/// Top-left back control. A large, clearly visible arrow in a soft pill so it
/// reads instantly on every screen, and can be dropped into a Row with [inline].
class FHBack extends StatelessWidget {
  final VoidCallback onTap;
  final String? label;
  final bool inline;
  const FHBack({super.key, required this.onTap, this.label, this.inline = false});

  @override
  Widget build(BuildContext context) {
    final button = GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: const Padding(
        padding: EdgeInsets.only(top: 10, bottom: 8, left: 4, right: 10),
        child: Icon(Icons.arrow_back_rounded, size: 22, color: kO),
      ),
    );
    return inline ? button : Align(alignment: Alignment.topLeft, child: button);
  }
}

/// Section heading used by the richer dashboard and insight screens.
class FHSectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  const FHSectionTitle(this.title, {super.key, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Row(children: [
          Expanded(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: kInk, fontFamily: 'Poppins'))),
          if (action != null && onAction != null) ... [
            const SizedBox(width: 10),
            Flexible(
              child: GestureDetector(
                onTap: onAction,
                child: Text(action!, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, color: kO, fontFamily: 'Poppins')),
              ),
            ),
          ],
        ]),
      );
}

/// Small rounded icon + title + subtitle tile, used for quick actions.
class FHQuickAction extends StatelessWidget {
  final String emoji;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;
  const FHQuickAction({super.key, required this.emoji, required this.title, required this.subtitle, required this.color, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: kLine),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 38, height: 38,
              decoration: BoxDecoration(color: color.withOpacity(.18), borderRadius: BorderRadius.circular(12)),
              child: Center(child: Icon(fhIcon(emoji), size: 20, color: color)),
            ),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: kInk, fontFamily: 'Poppins')),
            const SizedBox(height: 2),
            Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, color: kInk3, height: 1.35, fontFamily: 'Poppins')),
          ]),
        ),
      );
}

/// Compact stat tile for insights.
class FHStatTile extends StatelessWidget {
  final String label;
  final String value;
  final String emoji;
  final Color color;
  const FHStatTile({super.key, required this.label, required this.value, required this.emoji, this.color = kO});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x1A3B2334))),
        child: Column(children: [
          Text(emoji, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 4),
          Text(value, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: pillInk(color), fontFamily: 'Poppins')),
          const SizedBox(height: 2),
          Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: kInk3, fontFamily: 'Poppins')),
        ]),
      );
}

/// Horizontal progress bar used for symptom severity.
class FHSeverityBar extends StatelessWidget {
  final String label;
  final double value; // 0..1
  final Color color;
  final String? trailing;
  const FHSeverityBar({super.key, required this.label, required this.value, required this.color, this.trailing});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(label, style: const TextStyle(fontSize: 12.5, color: kInk, fontFamily: 'Poppins')),
            Text(trailing ?? '', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: pillInk(color), fontFamily: 'Poppins')),
          ]),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              minHeight: 8,
              value: value.clamp(0.0, 1.0),
              backgroundColor: const Color(0x1A3B2334),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ]),
      );
}

/// Minimal sparkline (no external chart package).
class FHSparkline extends StatelessWidget {
  final List<double> values;
  final Color color;
  final double height, width;
  const FHSparkline(this.values, {super.key, required this.color, this.height = 42, this.width = double.infinity});
  @override
  Widget build(BuildContext context) => SizedBox(
        width: width == double.infinity ? null : width,
        height: height,
        child: CustomPaint(painter: _SparkPainter(values, color)),
      );
}

class _SparkPainter extends CustomPainter {
  final List<double> v; final Color c;
  _SparkPainter(this.v, this.c);
  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final min = v.reduce(math.min), max = v.reduce(math.max), r = (max - min).abs() < 0.001 ? 1.0 : max - min;
    final path = Path();
    for (var i = 0; i < v.length; i++) {
      final x = (i / (v.length - 1)) * size.width;
      final y = size.height - 4 - ((v[i] - min) / r) * (size.height - 8);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
        colors: [c.withOpacity(.28), c.withOpacity(0)]).createShader(Offset.zero & size));
    canvas.drawPath(path, Paint()..color = c..style = PaintingStyle.stroke..strokeWidth = 2.2..strokeCap = StrokeCap.round);
    final last = v.last;
    final ly = size.height - 4 - ((last - min) / r) * (size.height - 8);
    canvas.drawCircle(Offset(size.width, ly), 3.5, Paint()..color = c);
  }
  @override
  bool shouldRepaint(covariant _SparkPainter old) => old.v != v || old.c != c;
}

/// Circular progress ring with a centre label — used by the cycle tracker.
class FHProgressRing extends StatelessWidget {
  final double value; // 0..1
  final String top;
  final String bottom;
  final Color color;
  final double size;
  const FHProgressRing({super.key, required this.value, required this.top, required this.bottom, this.color = kR, this.size = 170});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: Stack(alignment: Alignment.center, children: [
        SizedBox(
          width: size, height: size,
          child: CircularProgressIndicator(
            value: value.clamp(0.0, 1.0),
            strokeWidth: 12,
            backgroundColor: kInk,
            valueColor: AlwaysStoppedAnimation(color),
            strokeCap: StrokeCap.round,
          ),
        ),
        SizedBox(
          width: size - 44, height: size - 44,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(top, style: TextStyle(fontSize: size < 120 ? 22 : 30, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
              Text(bottom, style: TextStyle(fontSize: size < 120 ? 9 : 11.5, color: kInk2, fontFamily: 'Poppins')),
            ]),
          ),
        ),
      ]));
}

/// Seven-day pain strip used by the home screen and insights.
class FHWeekStrip extends StatelessWidget {
  final Map<String, double?> painByDay; // yyyy-mm-dd -> pain (null = no entry)
  final List<DateTime> days;
  const FHWeekStrip({super.key, required this.painByDay, required this.days});
  @override
  Widget build(BuildContext context) {
    const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    return Row(
      children: [
        for (var i = 0; i < days.length; i++)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(children: [
                Container(
                  height: 54,
                  alignment: Alignment.bottomCenter,
                  decoration: BoxDecoration(color: const Color(0x12D4568C), borderRadius: BorderRadius.circular(8)),
                  child: FractionallySizedBox(
                    heightFactor: (painByDay[_key(days[i])] ?? 0) / 10,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        gradient: const LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [kR, kO]),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text('${days[i].day}', style: const TextStyle(fontSize: 9, color: kInk3, fontFamily: 'Poppins')),
                Text(labels[i], style: const TextStyle(fontSize: 9, color: kInk4, fontFamily: 'Poppins')),
              ]),
            ),
          ),
      ],
    );
  }
  String _key(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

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
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: kInk))
            : Text(text, style: const TextStyle(color: kInk, fontSize: 16, fontWeight: FontWeight.w600, fontFamily: 'Poppins'))),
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
          color: kCard,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0x223B2334)),
          boxShadow: [BoxShadow(color: const Color(0x551A0A26), blurRadius: 40, offset: const Offset(0, 12))]),
        child: child,
      ),
    );
  }
}

class FHInput extends StatefulWidget {
  final TextEditingController? controller; final String? hint; final bool obscure; final TextInputType? keyboard;
  final ValueChanged<String>? onChanged; final Widget? suffix; final int maxLines;
  const FHInput({super.key, this.controller, this.hint, this.obscure = false, this.keyboard, this.onChanged, this.suffix, this.maxLines = 1});
  @override
  State<FHInput> createState() => _FHInputState();
}

class _FHInputState extends State<FHInput> {
  bool _show = false;
  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: kCard, borderRadius: BorderRadius.circular(16),
        border: Border.all(color: kInk4)),
      child: TextField(
        controller: widget.controller, obscureText: widget.obscure && !_show, keyboardType: widget.keyboard, onChanged: widget.onChanged,
        maxLines: widget.maxLines,
        style: const TextStyle(color: kInk, fontSize: 15, fontFamily: 'Poppins'),
        decoration: InputDecoration(
          hintText: widget.hint, hintStyle: const TextStyle(color: kInk3),
          border: InputBorder.none, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
          suffixIcon: widget.obscure
              ? IconButton(
                  icon: Icon(_show ? Icons.visibility_off : Icons.visibility, size: 20, color: kInk3),
                  onPressed: () => setState(() => _show = !_show))
              : widget.suffix,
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
            children: [Text(text, style: const TextStyle(fontSize: 13, color: kInk, fontFamily: 'Poppins')),
                if (trailing != null) trailing!]),
      );
}

/// Yes/No segmented buttons used across the quiz.
class YesNo extends StatelessWidget {
  final String label; final int? value; final ValueChanged<int> onPick; final bool bare;
  const YesNo(this.label, {super.key, this.value, required this.onPick, this.bare = false});
  @override
  Widget build(BuildContext context) {
    Widget btn(String txt, int v) {
      final on = value == v;
      return Expanded(child: GestureDetector(
        onTap: () => onPick(v),
        child: AnimatedContainer(duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(vertical: 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: on ? const LinearGradient(colors: [kR, kO], begin: Alignment.topLeft, end: Alignment.bottomRight) : null,
            border: Border.all(color: on ? Colors.transparent : kInk4),
            color: on ? null : kCard,
            boxShadow: on ? [BoxShadow(color: kR.withOpacity(.4), blurRadius: 16)] : null),
          child: Center(child: Text(txt, style: TextStyle(color: on ? kInk : kInk2, fontSize: 16, fontWeight: FontWeight.w600, fontFamily: 'Poppins'))),
        ),
      ));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!bare) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(label, style: const TextStyle(fontSize: 13, color: kInk, fontFamily: 'Poppins'))),
      Row(children: [btn(S.t('yes'), 1), const SizedBox(width: 10), btn(S.t('no'), 0)]),
      const SizedBox(height: 14),
    ]);
  }
}

class FHSlider extends StatelessWidget {
  final String label; final double value; final ValueChanged<double> onChanged; final bool bare;
  const FHSlider(this.label, {super.key, required this.value, required this.onChanged, this.bare = false});
  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (bare)
        Padding(padding: const EdgeInsets.only(bottom: 10),
            child: Text('${value.round()}', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: pillInk(kO), fontFamily: 'Poppins')))
      else
      Padding(padding: const EdgeInsets.only(bottom: 4),
          child: RichText(text: TextSpan(children: [
            TextSpan(text: '$label: ', style: const TextStyle(fontSize: 13, color: kInk, fontFamily: 'Poppins')),
            TextSpan(text: '${value.round()}', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: pillInk(kO), fontFamily: 'Poppins')),
          ]))),
      SliderTheme(
        data: SliderTheme.of(context).copyWith(
          activeTrackColor: kR, inactiveTrackColor: const Color(0x22EC9A63),
          thumbColor: kR, overlayColor: kR.withOpacity(.2), trackHeight: 8,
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
              color: i <= step ? null : kInk4))),
        ],
      ]);
}

/// Maps the emoji short-cuts used across the app to Material icons.
IconData fhIcon(String e) => const <String, IconData>{
  '🏠': Icons.home_rounded, '🌙': Icons.calendar_month_rounded, '✨': Icons.auto_awesome,
  '📈': Icons.insights_rounded, '👤': Icons.person_rounded, '📊': Icons.dashboard_rounded,
  '🧑‍⚕️': Icons.groups_rounded, '📝': Icons.edit_note_rounded, '🏥': Icons.local_hospital_rounded,
  '🩺': Icons.monitor_heart_rounded, '💬': Icons.chat_bubble_rounded, '📚': Icons.menu_book_rounded,
  '🤝': Icons.volunteer_activism_rounded, 'ℹ️': Icons.info_rounded, '🔍': Icons.search_rounded,
  '🌸': Icons.eco_rounded, '➕': Icons.add_circle_rounded,
}[e] ?? Icons.circle;

/// Bottom navigation with sliding gradient indicator (patient or clinician variant).
class FHNav extends StatelessWidget {
  final int selected; final bool clinician; final Store store;
  const FHNav({super.key, required this.selected, required this.clinician, required this.store});
  @override
  Widget build(BuildContext context) {
    final items = clinician
        ? [('📊', S.t('overview'), () => store.go(Screen.clinicianHome, tab: true)),
           ('🧑‍⚕️', S.t('patients'), () => store.go(Screen.patients, tab: true)),
           ('👤', S.t('profile'), () => store.go(Screen.profile, tab: true))]
        : [('🏠', S.t('home'), () => store.go(Screen.patientHome, d: -1, tab: true)),
           ('🌙', S.t('cycle'), () => store.go(Screen.cycle, tab: true)),
           ('✨', S.t('checkin'), store.startCheckin),
           ('📈', S.t('insights'), () => store.go(Screen.insights, tab: true)),
           ('👤', S.t('profile'), () => store.go(Screen.profile, tab: true))];
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: kCard, borderRadius: BorderRadius.circular(28),
        border: Border.all(color: kLine),
        boxShadow: [BoxShadow(color: kInk.withOpacity(.12), blurRadius: 30, offset: const Offset(0, 10))]),
      child: Row(children: [
        for (var i = 0; i < items.length; i++)
          Expanded(child: GestureDetector(
            onTap: items[i].$3,
            child: AnimatedContainer(duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutBack,
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                gradient: i == selected ? const LinearGradient(colors: [kR, kO], begin: Alignment.topLeft, end: Alignment.bottomRight) : null),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(fhIcon(items[i].$1), size: 21, color: i == selected ? kInk : kInk3),
                const SizedBox(height: 1),
                Text(items[i].$2, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: clinician ? 11 : 9.5, color: i == selected ? kInk : kInk3, fontFamily: 'Poppins')),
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
            style: TextStyle(color: kInk, fontWeight: FontWeight.w700, fontSize: size * .45, fontFamily: 'Poppins'))),
      );
}

/// Circular icon chip for symptom/discharge pickers — icon in a soft
/// coloured circle with a check badge when selected.
class FHSymptom extends StatelessWidget {
  final IconData icon; final String label; final bool on; final VoidCallback onTap; final Color color;
  const FHSymptom({super.key, required this.icon, required this.label, required this.on, required this.onTap, this.color = kR});
  @override
  Widget build(BuildContext context) => GestureDetector(onTap: onTap, child: SizedBox(width: 72, child: Column(children: [
    Stack(clipBehavior: Clip.none, children: [
      Container(width: 54, height: 54,
        decoration: BoxDecoration(shape: BoxShape.circle,
          color: on ? color.withOpacity(.28) : const Color(0x123B2334),
          border: Border.all(color: on ? color : kInk4, width: on ? 2 : 1)),
        child: Icon(icon, size: 25, color: on ? color : kInk2)),
      if (on) Positioned(right: -1, bottom: -1, child: CircleAvatar(radius: 9, backgroundColor: color,
        child: const Icon(Icons.check, size: 12, color: kInk))),
    ]),
    const SizedBox(height: 5),
    Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 9.5, height: 1.15, color: kInk, fontFamily: 'Poppins')),
  ])));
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
          builder: (_, v, __) => Text('${v.round()}%', style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins'))),
        Text(info.label, style: TextStyle(fontSize: 13, color: kInk.withOpacity(.7), fontFamily: 'Poppins')),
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
    final bg = Paint()..color = const Color(0x223B2334)..style = PaintingStyle.stroke..strokeWidth = 12;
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
            decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0x1A3B2334))),
            child: Text(x, style: const TextStyle(fontSize: 12.5, color: kInk, fontFamily: 'Poppins'))),
      ]);
}

/// Darken a bright accent colour into a readable text shade for light cards.
Color pillInk(Color c) {
  final h = HSLColor.fromColor(c);
  return h.withLightness(h.lightness.clamp(0.26, 0.40))
      .withSaturation(h.saturation.clamp(0.45, 0.80))
      .toColor();
}

class FHPill extends StatelessWidget {
  final String text; final Color? color;
  const FHPill(this.text, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    final c = color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: c == null ? const Color(0x143B2334) : c.withOpacity(.15),
        borderRadius: BorderRadius.circular(12),
        border: c == null ? null : Border.all(color: c.withOpacity(.35)),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, color: c == null ? kInk2 : pillInk(c), fontFamily: 'Poppins')));
  }
}

class FHToggle extends StatelessWidget {
  final bool on; final VoidCallback onTap;
  const FHToggle(this.on, {super.key, required this.onTap});
  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(duration: const Duration(milliseconds: 300),
          width: 52, height: 30, decoration: BoxDecoration(borderRadius: BorderRadius.circular(30), color: on ? kR : kInk4),
          child: AnimatedAlign(duration: const Duration(milliseconds: 300), alignment: on ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(margin: const EdgeInsets.symmetric(horizontal: 3), width: 24, height: 24,
                decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white,
                    boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 2))]))),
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
      decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kInk4)),
      child: DropdownButtonHideUnderline(child: DropdownButton<String>(
        value: options.contains(value) ? value : null, isExpanded: true, dropdownColor: kCard,
        hint: Text(hint ?? '', style: const TextStyle(color: kInk3, fontFamily: 'Poppins')),
        style: const TextStyle(color: kInk, fontSize: 15, fontFamily: 'Poppins'),
        icon: const Icon(Icons.keyboard_arrow_down, color: kInk2),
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
  static const svg = '''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop stop-color="#8b6fd8"/><stop offset=".55" stop-color="#d4568c"/><stop offset="1" stop-color="#ec9a63"/></linearGradient></defs><circle cx="32" cy="32" r="30" fill="#3b233414" stroke="url(#g)" stroke-width="2"/><path d="M32 10c4 10 15 15 15 29a15 15 0 0 1-30 0c0-8 4-12 8-16 0 6 3 9 6 9 2-8-2-13 1-22z" fill="url(#g)"/></svg>''';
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
      decoration: BoxDecoration(color: const Color(0x143B2334), borderRadius: BorderRadius.circular(24)));
}

/// Simple date formatting matching the web `dt()`.
String fhDate(dynamic d) {
  final dt = d is DateTime ? d : DateTime.tryParse('$d') ?? DateTime.now();
  const months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
}

/// One-question-at-a-time page layout — progress bar, optional step header,
/// a single question widget, error line and an optional continue button.
/// Used by the onboarding quiz and the monthly check-in so users never
/// have to scroll through a long form.
class FHQuestionPage extends StatelessWidget {
  final int index;   // 1-based position
  final int total;
  final VoidCallback? onBack;
  final Widget child; // the single question widget (label included by caller)
  final String? error;
  final bool busy;
  final String? cta;
  final VoidCallback? onCta;
  final Widget? header;
  const FHQuestionPage({super.key, required this.index, required this.total, required this.child,
      this.onBack, this.error, this.busy = false, this.cta, this.onCta, this.header});

  @override
  Widget build(BuildContext context) => FHScaffold(child: FHScroll(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Row(children: [
      if (onBack != null)
        FHBack(inline: true, onTap: onBack!)
      else
        const SizedBox(width: 34, height: 40),
      const Spacer(),
      Text('$index / $total', style: const TextStyle(fontSize: 13, color: kInk2, fontFamily: 'Poppins')),
    ]),
    const SizedBox(height: 12),
    ClipRRect(borderRadius: BorderRadius.circular(4), child: SizedBox(height: 6, child: Stack(children: [
      Container(color: const Color(0x22EC9A63)),
      FractionallySizedBox(widthFactor: total > 0 ? (index / total).clamp(0.0, 1.0) : 0,
          child: Container(decoration: const BoxDecoration(gradient: LinearGradient(colors: [kR, kO])))),
    ]))),
    if (header != null) ...[const SizedBox(height: 24), header!],
    const Spacer(),
    child,
    if ((error ?? '').isNotEmpty)
      Padding(padding: const EdgeInsets.only(top: 12),
          child: Text(error!, style: const TextStyle(color: Color(0xFFD6336C), fontSize: 13, fontFamily: 'Poppins'))),
    if (onCta != null) ...[const SizedBox(height: 18), FHButton(cta ?? S.t('continue'), loading: busy, onTap: onCta)],
    const Spacer(),
    const SizedBox(height: 30),
  ]));
}

/// Scrollable column that stretches to fill the viewport height so children
/// can use Expanded spacers to spread content instead of clumping at the top.
class FHScroll extends StatelessWidget {
  final List<Widget> children;
  final CrossAxisAlignment crossAxisAlignment;
  const FHScroll({super.key, required this.children, this.crossAxisAlignment = CrossAxisAlignment.center});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) => SingleChildScrollView(
    child: ConstrainedBox(constraints: BoxConstraints(minHeight: c.maxHeight),
      child: IntrinsicHeight(child: Column(crossAxisAlignment: crossAxisAlignment, children: children)))));
}
