import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n.dart';
import 'store.dart';
import 'widgets.dart';

/// Splash — logo, staggered letter animation, tagline, loading bar; routes after ~3.4s.
class SplashScreen extends StatefulWidget {
  final Store store;
  const SplashScreen({super.key, required this.store});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3100))..forward();
  bool _routed = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 3400), () async {
      if (!mounted || _routed) return;
      _routed = true;
      final s = widget.store;
      if (s.token.isNotEmpty) {
        await s.restore(); // routes home or back to login
      } else {
        final prefs = await SharedPreferences.getInstance();
        s.go(prefs.getBool('fh_seen') == true ? Screen.login : Screen.onboarding);
      }
    });
  }

  @override
  void dispose() { _c.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final name = S.t('appName');
    return FHScaffold(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      const FHLogo(width: 110),
      const SizedBox(height: 22),
      AnimatedBuilder(animation: _c, builder: (_, __) => Opacity(
          opacity: ((_c.value - .3) / .3).clamp(0.0, 1.0),
          child: Text(name, style: const TextStyle(fontSize: 32, letterSpacing: 1, fontWeight: FontWeight.w600, color: Colors.white, fontFamily: 'Poppins')))),
      const SizedBox(height: 10),
      AnimatedBuilder(animation: _c, builder: (_, __) => Opacity(
          opacity: (_c.value - .68).clamp(0.0, 1.0),
          child: Text(S.t('tagline'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')))),
      const SizedBox(height: 30),
      SizedBox(
        width: 150, height: 4,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, __) => Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: _c.value, heightFactor: 1,
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(colors: [kR, kO]))),
                ),
              ),
            ),
          ),
        ),
    ]));
  }
}

// ---- auth screens ----
class OnboardingScreen extends StatefulWidget {
  final Store store;
  const OnboardingScreen({super.key, required this.store});
  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _i = 0;
  static const _slides = [
    ('🌸', 'onb1t', 'onb1d'), ('📝', 'onb2t', 'onb2d'), ('🛡️', 'onb3t', 'onb3d'),
  ];

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('fh_seen', true);
    if (mounted) widget.store.go(Screen.login, d: -1);
  }

  @override
  Widget build(BuildContext context) {
    final (e, tk, dk) = _slides[_i];
    return FHScaffold(child: Column(children: [
      Align(alignment: Alignment.centerRight, child: TextButton(onPressed: _finish, child: Text(S.t('skip'), style: const TextStyle(color: Color(0xB3FFFFFF), fontFamily: 'Poppins')))),
      Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        _Orb(emoji: e),
        const SizedBox(height: 30),
        Text(S.t(tk), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
        const SizedBox(height: 10),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 30),
            child: Text(S.t(dk), textAlign: TextAlign.center, style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, height: 1.6, fontFamily: 'Poppins'))),
      ])),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          AnimatedContainer(duration: const Duration(milliseconds: 400),
            width: i == _i ? 28 : 8, height: 8,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), color: i == _i ? kO : const Color(0x44FFFFFF))),
        ],
      ]),
      const SizedBox(height: 18),
      FHButton(_i < 2 ? S.t('next') : S.t('getStarted'), onTap: () {
        if (_i < 2) setState(() => _i++); else _finish();
      }),
      const SizedBox(height: 20),
    ]));
  }
}

/// Gradient orb with emoji and orbiting dots.
class _Orb extends StatefulWidget {
  final String emoji;
  const _Orb({required this.emoji});
  @override
  State<_Orb> createState() => _OrbState();
}

class _OrbState extends State<_Orb> {
  @override
  Widget build(BuildContext context) => SizedBox(width: 210, height: 210, child: Stack(alignment: Alignment.center, children: [
    Container(width: 210, height: 210,
        decoration: BoxDecoration(shape: BoxShape.circle,
            gradient: RadialGradient(colors: [kO, kR, const Color(0xFF3A2A55)], stops: [0, .6, 1], center: Alignment(-.3, -.3)),
            boxShadow: [BoxShadow(color: kR.withOpacity(.4), blurRadius: 90)]),
        child: Center(child: Text(widget.emoji, style: const TextStyle(fontSize: 84)))),
  ]));
}

// ---- auth screens ----

class LoginScreen extends StatefulWidget {
  final Store store;
  const LoginScreen({super.key, required this.store});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _e = TextEditingController(), _p = TextEditingController();
  String _err = ''; bool _busy = false;

  Future<void> _go() async {
    setState(() { _err = ''; _busy = true; });
    try {
      await widget.store.login(_e.text.trim(), _p.text);
    } on ApiError catch (x) {
      setState(() => _err = x.message);
    } on ApiOffline {
      setState(() => _err = S.t('somethingWrong'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _social(String provider, String token) async {
    setState(() { _err = ''; _busy = true; });
    try {
      await widget.store.socialLogin(provider, token);
    } on ApiError catch (x) {
      setState(() => _err = x.message);
    } on ApiOffline {
      setState(() => _err = S.t('somethingWrong'));
    } catch (_) {
      setState(() => _err = S.t('somethingWrong'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    try {
      final g = GoogleSignIn.instance;
      await g.initialize(serverClientId: const String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID'));
      final acct = await g.authenticate();
      final idToken = acct.authentication.idToken;
      if (idToken == null) throw StateError('no token');
      await _social('google', idToken);
    } catch (_) {
      if (mounted) setState(() => _err = 'Google sign-in is not configured yet');
    }
  }

  Future<void> _apple() async {
    try {
      final cred = await SignInWithApple.getAppleIDCredential(scopes: [AppleIDAuthorizationScopes.email, AppleIDAuthorizationScopes.fullName]);
      if (cred.identityToken == null) return;
      await _social('apple', cred.identityToken!);
    } catch (_) {
      if (mounted) setState(() => _err = 'Apple sign-in is not available on this device');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return FHScaffold(child: FHScroll(children: [
      const SizedBox(height: 24),
      Center(child: const FHLogo(width: 84)),
      const SizedBox(height: 18),
      Text(S.t('welcomeBack'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 6),
      Text(S.t('loginSub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')),
      const SizedBox(height: 28),
      FHInput(controller: _e, hint: S.t('email'), keyboard: TextInputType.emailAddress),
      FHInput(controller: _p, hint: S.t('password'), obscure: true),
      SizedBox(height: 18, child: Text(_err, style: const TextStyle(color: Color(0xFFFFD0D8), fontSize: 13, fontFamily: 'Poppins'))),
      FHButton(S.t('login'), loading: _busy, onTap: _go),
      const SizedBox(height: 24),
      Row(children: [
        Expanded(child: Divider(color: Colors.white.withValues(alpha: 0.2))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(S.t('orContinueWith'), style: const TextStyle(color: Color(0x80FFFFFF), fontSize: 12, fontFamily: 'Poppins'))),
        Expanded(child: Divider(color: Colors.white.withValues(alpha: 0.2))),
      ]),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: _SocialBtn(icon: null, label: 'Google', google: true, onTap: _busy ? null : _google)),
        if (defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS) ...[
          const SizedBox(width: 10),
          Expanded(child: _SocialBtn(icon: Icons.apple, label: 'Apple', onTap: _busy ? null : _apple)),
        ],
      ]),
      const SizedBox(height: 22),
      GestureDetector(onTap: () => s.go(Screen.forgot), child: Center(child: Text(S.t('forgotPassword'), style: const TextStyle(color: kO, fontSize: 14, fontWeight: FontWeight.w500, fontFamily: 'Poppins')))),
      const SizedBox(height: 12),
      GestureDetector(onTap: () => s.go(Screen.choose), child: Text.rich(TextSpan(children: [
        TextSpan(text: '${S.t('newHere')} ', style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')),
        TextSpan(text: S.t('createAccount'), style: const TextStyle(color: kO, fontSize: 14, fontWeight: FontWeight.w500, fontFamily: 'Poppins')),
      ]), textAlign: TextAlign.center)),
      const SizedBox(height: 32),
    ]));
  }
}

class ForgotScreen extends StatefulWidget {
  final Store store;
  const ForgotScreen({super.key, required this.store});
  @override
  State<ForgotScreen> createState() => _ForgotScreenState();
}

class _ForgotScreenState extends State<ForgotScreen> {
  final _e = TextEditingController();
  String _msg = ''; bool _err = false, _busy = false;

  Future<void> _go() async {
    setState(() { _busy = true; _msg = ''; });
    try {
      await widget.store.forgot(_e.text.trim());
      if (mounted) setState(() { _msg = S.t('resetSent'); _err = false; });
    } on ApiError catch (x) {
      if (mounted) setState(() { _msg = x.message; _err = true; });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FHScaffold(child: FHScroll(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => widget.store.go(Screen.login, d: -1)),
      const SizedBox(height: 36),
      Text(S.t('forgotTitle'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 8),
      Text(S.t('enterEmailReset'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, height: 1.6, fontFamily: 'Poppins')),
      const SizedBox(height: 28),
      FHInput(controller: _e, hint: S.t('email'), keyboard: TextInputType.emailAddress),
      SizedBox(height: 18, child: Text(_msg, style: TextStyle(color: _err ? const Color(0xFFFFD0D8) : const Color(0xFFB6F5D8), fontSize: 13, fontFamily: 'Poppins'))),
      FHButton(S.t('sendResetLink'), loading: _busy, onTap: _go),
      const SizedBox(height: 40),
    ]));
  }
}

class ResetScreen extends StatefulWidget {
  final Store store; final String token;
  const ResetScreen({super.key, required this.store, this.token = ''});
  @override
  State<ResetScreen> createState() => _ResetScreenState();
}

class _ResetScreenState extends State<ResetScreen> {
  late final TextEditingController _t = TextEditingController(text: widget.token);
  final _p = TextEditingController();
  String _err = ''; bool _busy = false;

  Future<void> _go() async {
    setState(() { _busy = true; _err = ''; });
    try {
      await widget.store.reset(_t.text.trim(), _p.text);
      if (mounted) widget.store.go(Screen.login, d: -1);
    } on ApiError catch (x) {
      setState(() => _err = x.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FHScaffold(child: FHScroll(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => widget.store.go(Screen.login, d: -1)),
      const SizedBox(height: 36),
      Text(S.t('resetTitle'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 8),
      Text(S.t('resetSub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, height: 1.6, fontFamily: 'Poppins')),
      const SizedBox(height: 28),
      FHInput(controller: _t, hint: S.t('resetCode')),
      FHInput(controller: _p, hint: S.t('newPassword'), obscure: true),
      SizedBox(height: 18, child: Text(_err, style: const TextStyle(color: Color(0xFFFFD0D8), fontSize: 13, fontFamily: 'Poppins'))),
      FHButton(S.t('updatePassword'), loading: _busy, onTap: _go),
      const SizedBox(height: 40),
    ]));
  }
}

/// Choose role — patient or clinician cards.
class ChooseScreen extends StatelessWidget {
  final Store store;
  const ChooseScreen({super.key, required this.store});
  @override
  Widget build(BuildContext context) {
    Widget card(String emoji, String title, String desc, VoidCallback onTap) => FHCard(onTap: onTap, child: Column(children: [
      Text(emoji, style: const TextStyle(fontSize: 40)),
      const SizedBox(height: 8),
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 4),
      Text(desc, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
    ]));
    return FHScaffold(child: FHScroll(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => store.go(Screen.login, d: -1)),
      const SizedBox(height: 36),
      Text(S.t('joinTitle'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 6),
      Text(S.t('joinSub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')),
      const SizedBox(height: 36),
      card('🌸', S.t('patientCardT'), S.t('patientCardD'), () {
        store.answers = {}; store.quizStep = 0; store.go(Screen.quiz);
      }),
      const SizedBox(height: 18),
      card('🩺', S.t('clinicianCardT'), S.t('clinicianCardD'), () => store.go(Screen.clinReg, d: -1)),
      const SizedBox(height: 40),
    ]));
  }
}

/// Clinician registration — requires the clinic access code.
class ClinRegScreen extends StatefulWidget {
  final Store store;
  const ClinRegScreen({super.key, required this.store});
  @override
  State<ClinRegScreen> createState() => _ClinRegScreenState();
}

class _ClinRegScreenState extends State<ClinRegScreen> {
  final _n = TextEditingController(), _e = TextEditingController(), _p = TextEditingController(),
      _cl = TextEditingController(), _li = TextEditingController(), _cd = TextEditingController();
  String _err = ''; bool _busy = false;

  Future<void> _go() async {
    setState(() { _busy = true; _err = ''; });
    try {
      await widget.store.register({
        'role': 'clinician', 'name': _n.text, 'email': _e.text, 'password': _p.text,
        'clinic': _cl.text, 'license': _li.text, 'code': _cd.text,
      });
    } on ApiError catch (x) {
      setState(() => _err = x.message);
    } on ApiOffline {
      setState(() => _err = S.t('somethingWrong'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FHScaffold(child: FHScroll(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => widget.store.go(Screen.choose, d: -1)),
      const SizedBox(height: 36),
      Text(S.t('clinRegTitle'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 8),
      Text(S.t('clinRegSub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')),
      const SizedBox(height: 28),
      FHInput(controller: _n, hint: S.t('fullName')),
      FHInput(controller: _e, hint: S.t('workEmail'), keyboard: TextInputType.emailAddress),
      FHInput(controller: _p, hint: S.t('newPassword'), obscure: true),
      FHInput(controller: _cl, hint: S.t('clinicOrHospital')),
      FHInput(controller: _li, hint: S.t('licenceNumber')),
      FHInput(controller: _cd, hint: S.t('clinicAccessCode')),
      SizedBox(height: 18, child: Text(_err, style: const TextStyle(color: Color(0xFFFFD0D8), fontSize: 13, fontFamily: 'Poppins'))),
      FHButton(S.t('createClinicianAccount'), loading: _busy, onTap: _go),
      const SizedBox(height: 40),
    ]));
  }
}

class _SocialBtn extends StatelessWidget {
  final IconData? icon; final String label; final VoidCallback? onTap; final bool google;
  const _SocialBtn({this.icon, required this.label, this.onTap, this.google = false});
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: Container(
      height: 46, decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white.withValues(alpha: 0.15))),
      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        if (google) const _GoogleG(size: 20) else Icon(icon, color: Colors.white, size: 20),
        const SizedBox(width: 8),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, fontFamily: 'Poppins')),
      ]),
    ),
  );
}

/// Official-style multicolor Google "G" mark.
class _GoogleG extends StatelessWidget {
  final double size;
  const _GoogleG({this.size = 20});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: CustomPaint(painter: _GoogleGPainter()));
}

class _GoogleGPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final blue = Paint()..color = const Color(0xFF4285F4)..style = PaintingStyle.stroke..strokeWidth = r * .22;
    final green = Paint()..color = const Color(0xFF34A853)..style = PaintingStyle.stroke..strokeWidth = r * .22;
    final yellow = Paint()..color = const Color(0xFFFBBC05)..style = PaintingStyle.stroke..strokeWidth = r * .22;
    final red = Paint()..color = const Color(0xFFEA4335)..style = PaintingStyle.stroke..strokeWidth = r * .22;
    final bar = Paint()..color = const Color(0xFF4285F4);
    // blue top-left arc
    canvas.drawArc(Rect.fromCircle(center: c, radius: r * .78), -2.4, 1.5, false, blue);
    // green right arc
    canvas.drawArc(Rect.fromCircle(center: c, radius: r * .78), -0.9, 1.5, false, green);
    // yellow bottom arc
    canvas.drawArc(Rect.fromCircle(center: c, radius: r * .78), 0.6, 1.5, false, yellow);
    // red left arc
    canvas.drawArc(Rect.fromCircle(center: c, radius: r * .78), 2.1, 1.5, false, red);
    // blue horizontal bar
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(c.dx + r * .1, c.dy), width: r * .85, height: r * .24), Radius.circular(r * .12)), bar);
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
