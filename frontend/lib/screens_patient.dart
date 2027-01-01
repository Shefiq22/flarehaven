import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'l10n.dart';
import 'store.dart';
import 'widgets.dart';
import 'report.dart';
import 'screens_chat.dart';
import 'tips.dart';
import 'states.dart';
import 'voice.dart';

/// Field descriptor: [key, labelKey, type, min, max]
/// types: text, email, password, num, yn, sl
const _steps = <Map<String, dynamic>>[
  {'t': 'createAccountT', 'e': '🌸', 'd': 'createAccountD', 'first': true, 'f': [
    ['name', 'fullName', 'text'], ['email', 'email', 'email'], ['password', 'newPassword', 'password'],
    ['state', 'yourState', 'state'], ['clinic', 'clinicFieldHint', 'text']]},
  {'t': 'aboutYouT', 'e': '🌿', 'd': 'aboutYouD', 'f': [
    ['Age', 'ageOrOlder', 'num', 18, 55], ['height', 'heightCm', 'num', 120, 210], ['weight', 'weightKg', 'num', 30, 200],
    ['Age_at_Menarche', 'ageFirstPeriod', 'num', 8, 18]]},
  {'t': 'cycleT', 'e': '🌙', 'd': 'cycleD', 'f': [
    ['Cycle_Length_Days', 'cycleLength', 'num', 18, 60], ['Parity', 'births', 'num', 0, 8],
    ['Menstrual_Irregularity', 'irregular', 'yn'], ['Heavy_Menstrual_Bleeding', 'heavyBleeding', 'yn'],
    ['Infertility_12m', 'conceiving', 'yn']]},
  {'t': 'painT', 'e': '🔥', 'd': 'painD', 'f': [
    ['Dysmenorrhea_Severity', 'periodPain', 'sl'], ['Chronic_Pelvic_Pain_Severity', 'pelvicPain', 'sl'],
    ['Dyspareunia', 'painDuringSex', 'yn'], ['Painful_Bowel_Movements', 'painfulBowel', 'yn'],
    ['Painful_Urination_Cyclic', 'painfulUrination', 'yn'], ['Leg_Back_Pain', 'legBackPain', 'yn']]},
  {'t': 'lifeT', 'e': '☀️', 'd': 'lifeD', 'f': [
    ['Fatigue', 'fatigueQ', 'yn'], ['Bloating_Nausea', 'bloatingQ', 'yn'], ['Missed_Work_School', 'missedWork', 'yn'],
    ['Symptom_Duration_Months', 'monthsSymptoms', 'num', 0, 240]]},
  {'t': 'historyT', 'e': '🛡️', 'd': 'historyD', 'f': [
    ['Family_History_Endometriosis', 'familyHx', 'yn'], ['Prior_Pelvic_Surgery', 'priorSurgery', 'yn'],
    ['Prior_PID', 'priorPID', 'yn'], ['Known_Cyst_History', 'cystHistory', 'yn'],
    ['consent', 'consentText', 'yn'], ['research', 'researchText', 'yn']]},
];

/// 6-step questionnaire — mirrors the web `quiz()`/`next()` flow.
class QuizScreen extends StatefulWidget {
  final Store store;
  const QuizScreen({super.key, required this.store});
  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  final _ctrl = <String, TextEditingController>{};
  int _qi = 0, _animDir = 1;
  bool _advancing = false, _busy = false;
  String _err = '';

  Store get s => widget.store;
  bool get guest => s.token.isEmpty;

  /// Flat [stepIndex, field] pages. Guests answer all 6 steps; signed-in
  /// users skip account creation (step 0) and the consent/research fields.
  List<List<dynamic>> get _pages {
    final out = <List<dynamic>>[];
    for (var i = guest ? 0 : 1; i < _steps.length; i++) {
      for (final f in _steps[i]['f'] as List) {
        if (!guest && (f[0] == 'consent' || f[0] == 'research')) continue;
        out.add([i, f]);
      }
    }
    return out;
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) { c.dispose(); }
    super.dispose();
  }

  TextEditingController _c(String k) =>
      _ctrl.putIfAbsent(k, () => TextEditingController(text: s.answers[k]?.toString() ?? ''));

  dynamic _val(List<dynamic> f) {
    final k = f[0] as String, t = f[2] as String;
    if (t == 'yn' || t == 'sl' || t == 'state') return s.answers[k];
    final txt = _c(k).text.trim();
    if (txt.isEmpty) return null;
    return t == 'num' ? double.tryParse(txt) : txt;
  }

  void _pick(String k, dynamic v) {
    setState(() { s.answers[k] = v; _err = ''; });
    // brief beat so the selection visibly registers, then slide to next
    if (_advancing) return;
    _advancing = true;
    Future.delayed(const Duration(milliseconds: 320), () {
      _advancing = false;
      if (mounted) _go(1);
    });
  }

  void _go(int d) {
    final pages = _pages;
    if (d > 0) {
      final e = _validate(pages[_qi][1] as List);
      if (e != null) { setState(() => _err = e); return; }
      if (_qi >= pages.length - 1) { _finish(); return; }
      setState(() { _qi++; _err = ''; _animDir = 1; });
    } else {
      if (_qi > 0) {
        setState(() { _qi--; _err = ''; _animDir = -1; });
      } else {
        s.backOr(guest ? Screen.login : Screen.patientHome);
      }
    }
  }

  String? _validate(List<dynamic> f) {
    final k = f[0] as String, label = S.t(f[1] as String), t = f[2] as String;
    dynamic v;
    if (t == 'yn' || t == 'sl' || t == 'state') {
      v = s.answers[k];
    } else {
      final txt = _c(k).text.trim();
      v = txt.isEmpty ? null : (t == 'num' ? double.tryParse(txt) : txt);
    }
    if (t != 'sl' && t != 'yn' && t != 'state' && (v == null || v == '')) {
      return S.t('pleaseAnswer', {'f': label});
    }
    if (t == 'num') {
      final vn = v is num ? v.toDouble() : double.tryParse('$v') ?? double.nan;
      if (vn < (f[3] as num) || vn > (f[4] as num)) {
        return S.t('between', {'f': label, 'a': '${f[3]}', 'b': '${f[4]}'});
      }
    }
    if (k == 'email' && !RegExp(r'^\S+@\S+\.\S+$').hasMatch(_c(k).text.trim())) return S.t('validEmail');
    if (k == 'password' && _c(k).text.length < 8) return S.t('password8');
    return null;
  }

  Future<void> _finish() async {
    final pages = _pages;
    if (guest && s.answers['consent'] != 1) {
      final ci = pages.indexWhere((p) => (p[1] as List)[0] == 'consent');
      setState(() { _qi = ci < 0 ? _qi : ci; _err = S.t('agreeContinue'); _animDir = -1; });
      return;
    }
    // collect every answered field into s.answers
    for (final p in pages) {
      final f = p[1] as List;
      final k = f[0] as String, t = f[2] as String;
      final v = _val(f);
      if (t == 'num') { if (v != null) s.answers[k] = v; }
      else if (t != 'yn' && t != 'sl') { if (v != null && v != '') s.answers[k] = v; }
    }
    final a = Map<String, dynamic>.from(s.answers);
    final height = (a['height'] as num?)?.toDouble(), weight = (a['weight'] as num?)?.toDouble();
    if (height != null && weight != null) a['BMI'] = double.parse((weight / ((height / 100) * (height / 100))).toStringAsFixed(1));
    setState(() { _busy = true; _err = ''; });
    try {
      if (guest) {
        await s.register({
          'name': a['name'], 'email': a['email'], 'password': a['password'], 'clinic': a['clinic'],
          'state': a['state'],
          'consent': a['consent'] == 1, 'research': a['research'] == 1,
          'answers': _modelAnswers(a),
        });
      } else {
        await s.submitCheckin(_modelAnswers(a));
      }
      if (mounted) s.go(Screen.result);
    } on ApiError catch (e) {
      setState(() => _err = e.message);
    } on ApiOffline {
      if (guest || s.model == null) {
        setState(() => _err = S.t('somethingWrong'));
      } else {
        await s.submitCheckin(_modelAnswers(a)); // queues + local score
        if (mounted) s.go(Screen.result);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Strip account/profile fields, keep only model answers.
  Map<String, dynamic> _modelAnswers(Map<String, dynamic> a) {
    final o = Map<String, dynamic>.from(a);
    for (final k in ['name', 'email', 'password', 'height', 'weight', 'clinic', 'state', 'consent', 'research']) {
      o.remove(k);
    }
    return o;
  }

  Widget _inputField(List<dynamic> f) {
    final k = f[0] as String, t = f[2] as String;
    return FHInput(
      controller: _c(k),
      obscure: t == 'password',
      keyboard: t == 'num' ? TextInputType.number : (t == 'email' ? TextInputType.emailAddress : TextInputType.text),
      onChanged: (v) => s.answers[k] = t == 'num' ? (v.isEmpty ? null : double.tryParse(v)) : v,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    if (_qi >= pages.length) _qi = pages.length - 1;
    final stepIdx = pages[_qi][0] as int;
    final f = pages[_qi][1] as List;
    final st = _steps[stepIdx];
    final k = f[0] as String, label = S.t(f[1] as String), t = f[2] as String;
    final isFirstOfStep = _qi == 0 || (pages[_qi - 1][0] as int) != stepIdx;
    final isLast = _qi == pages.length - 1;

    final header = isFirstOfStep
        ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(st['e'] as String, style: const TextStyle(fontSize: 40)),
            const SizedBox(height: 6),
            Text(S.t(st['t'] as String), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
            const SizedBox(height: 4),
            Text(S.t(st['d'] as String), style: const TextStyle(color: kInk2, fontSize: 13.5, height: 1.5, fontFamily: 'Poppins')),
          ])
        : null;

    // yes/no and state pick auto-advance on selection; sliders and text
    // fields get an explicit continue button.
    final Widget field;
    VoidCallback? cta;
    switch (t) {
      case 'yn':
        field = YesNo(label, bare: true, value: s.answers[k] as int?, onPick: (v) => _pick(k, v));
        break;
      case 'sl':
        field = FHSlider(label, bare: true,
            value: (s.answers[k] as num?)?.toDouble() ?? 0,
            onChanged: (v) => setState(() => s.answers[k] = v));
        cta = () => _go(1);
        break;
      case 'state':
        field = FHSelect(value: s.answers[k]?.toString(), options: kStates, hint: S.t('selectState'),
            onChanged: (v) { if (v != null) _pick(k, v); });
        break;
      default:
        field = _inputField(f);
        cta = () => _go(1);
    }

    final page = FHQuestionPage(
      index: _qi + 1, total: pages.length,
      onBack: () => _go(-1),
      header: header,
      error: _err,
      busy: _busy,
      cta: isLast ? S.t('seeResult') : S.t('continue'),
      // auto-advance pages have no button — but if the final submit failed,
      // surface a retry button so the user isn't stuck.
      onCta: (cta != null || _err.isNotEmpty)
          ? () { final cb = cta ?? () => _go(1); if (!_busy) cb(); }
          : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: kInk, height: 1.35, fontFamily: 'Poppins')),
        const SizedBox(height: 20),
        field,
      ]),
    );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => SlideTransition(
        position: Tween(begin: Offset(_animDir * .07, 0), end: Offset.zero).animate(anim),
        child: FadeTransition(opacity: anim, child: child)),
      child: KeyedSubtree(key: ValueKey(_qi), child: page),
    );
  }
}

/// Monthly check-in — a short update on symptoms only. Static facts (age, cycle
/// history, family history…) carry over from the last full assessment, so this
/// stays quick (~1 minute) and does not re-ask the onboarding questions.
class CheckInScreen extends StatefulWidget {
  final Store store;
  const CheckInScreen({super.key, required this.store});
  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends State<CheckInScreen> {
  final _ctrl = <String, TextEditingController>{};
  final _ans = <String, dynamic>{};
  int _qi = 0, _animDir = 1;
  bool _advancing = false, _busy = false;
  String _err = '';

  Store get s => widget.store;
  Map<String, dynamic> get _base => s.lastAnswers ?? {};

  /// [feature key, l10n label key, type] — type: sl = slider 0-10, yn = yes/no, num = number.
  static const _fields = <List<dynamic>>[
    ['Dysmenorrhea_Severity', 'periodPain', 'sl'],
    ['Chronic_Pelvic_Pain_Severity', 'pelvicPain', 'sl'],
    ['Dyspareunia', 'painDuringSex', 'yn'],
    ['Painful_Bowel_Movements', 'painfulBowel', 'yn'],
    ['Painful_Urination_Cyclic', 'painfulUrination', 'yn'],
    ['Leg_Back_Pain', 'legBackPain', 'yn'],
    ['Menstrual_Irregularity', 'irregular', 'yn'],
    ['Heavy_Menstrual_Bleeding', 'heavyBleeding', 'yn'],
    ['Fatigue', 'fatigueQ', 'yn'],
    ['Bloating_Nausea', 'bloatingQ', 'yn'],
    ['Missed_Work_School', 'missedWork', 'yn'],
    ['Symptom_Duration_Months', 'monthsSymptoms', 'num', 0, 600],
  ];

  @override
  void initState() {
    super.initState();
    _ans.addAll(Map<String, dynamic>.from(_base));
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) { c.dispose(); }
    super.dispose();
  }

  TextEditingController _c(String k) =>
      _ctrl.putIfAbsent(k, () => TextEditingController(text: _base[k]?.toString() ?? ''));

  dynamic _val(List<dynamic> f) {
    final k = f[0] as String, t = f[2] as String;
    if (t == 'yn' || t == 'sl') return _ans[k] ?? _base[k];
    final txt = _c(k).text.trim();
    if (txt.isEmpty) return null;
    return t == 'num' ? double.tryParse(txt) : txt;
  }

  void _pick(String k, dynamic v) {
    setState(() { _ans[k] = v; _err = ''; });
    if (_advancing) return;
    _advancing = true;
    Future.delayed(const Duration(milliseconds: 320), () {
      _advancing = false;
      if (mounted) _go(1);
    });
  }

  void _go(int d) {
    if (d > 0) {
      final e = _validate(_fields[_qi]);
      if (e != null) { setState(() => _err = e); return; }
      if (_qi >= _fields.length - 1) { _submit(); return; }
      setState(() { _qi++; _err = ''; _animDir = 1; });
    } else {
      if (_qi > 0) {
        setState(() { _qi--; _err = ''; _animDir = -1; });
      } else {
        s.backOr(Screen.patientHome);
      }
    }
  }

  String? _validate(List<dynamic> f) {
    final k = f[0] as String, label = S.t(f[1] as String), t = f[2] as String;
    if (t == 'yn' || t == 'sl') return null; // always have a value (base or pick)
    final txt = _c(k).text.trim();
    if (txt.isEmpty) return S.t('pleaseAnswer', {'f': label});
    final vn = double.tryParse(txt);
    if (vn == null || vn < (f[3] as num) || vn > (f[4] as num)) {
      return S.t('between', {'f': label, 'a': '${f[3]}', 'b': '${f[4]}'});
    }
    return null;
  }

  Future<void> _submit() async {
    final merged = Map<String, dynamic>.from(_base);
    for (final f in _fields) {
      final k = f[0] as String, v = _val(f);
      if (v != null) merged[k] = v;
    }
    setState(() { _busy = true; _err = ''; });
    try {
      await s.submitCheckin(merged);
      if (mounted) s.go(Screen.result);
    } on ApiError catch (e) {
      setState(() => _err = e.message);
    } on ApiOffline {
      setState(() => _err = S.t('somethingWrong'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _fields[_qi];
    final k = f[0] as String, label = S.t(f[1] as String), t = f[2] as String;
    final isLast = _qi == _fields.length - 1;

    final Widget field;
    VoidCallback? cta;
    switch (t) {
      case 'yn':
        field = YesNo(label, bare: true, value: (_ans[k] ?? _base[k]) as int?, onPick: (v) => _pick(k, v));
        break;
      case 'sl':
        field = FHSlider(label, bare: true,
            value: ((_ans[k] ?? _base[k]) as num?)?.toDouble() ?? 0,
            onChanged: (v) => setState(() => _ans[k] = v));
        cta = () => _go(1);
        break;
      default:
        field = FHInput(controller: _c(k), keyboard: TextInputType.number,
            onChanged: (v) => _ans[k] = v.isEmpty ? null : double.tryParse(v));
        cta = () => _go(1);
    }

    final page = FHQuestionPage(
      index: _qi + 1, total: _fields.length,
      onBack: () => _go(-1),
      error: _err,
      busy: _busy,
      cta: isLast ? S.t('seeResult') : S.t('continue'),
      onCta: cta == null ? null : () { final cb = cta!; if (!_busy) cb(); },
      header: _qi == 0
          ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('🌸', style: TextStyle(fontSize: 40)),
              const SizedBox(height: 6),
              Text(S.t('checkin'), style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
              const SizedBox(height: 4),
              Text(S.t('checkinSub'), style: const TextStyle(color: kInk2, fontSize: 13.5, height: 1.5, fontFamily: 'Poppins')),
            ])
          : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600, color: kInk, height: 1.35, fontFamily: 'Poppins')),
        const SizedBox(height: 20),
        field,
      ]),
    );

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 280),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, anim) => SlideTransition(
        position: Tween(begin: Offset(_animDir * .07, 0), end: Offset.zero).animate(anim),
        child: FadeTransition(opacity: anim, child: child)),
      child: KeyedSubtree(key: ValueKey(_qi), child: page),
    );
  }
}

/// Result screen — ring gauge, band card, drivers, disclaimers, PDF report.
class ResultScreen extends StatelessWidget {
  final Store store;
  const ResultScreen({super.key, required this.store});
  @override
  Widget build(BuildContext context) {
    final a = store.result ?? {};
    final p = (a['probability'] as num?)?.toDouble() ?? 0;
    final band = a['band']?.toString() ?? 'low';
    final info = bandInfo(band);
    final drivers = (a['drivers'] as List? ?? []).map((e) => '$e').toList();
    final proto = a['prototype'] == true, offline = a['offline'] == true;
    return FHScaffold(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => store.go(store.user?['role'] == 'clinician' ? Screen.clinicianHome : Screen.patientHome, d: -1, tab: true)),
      const SizedBox(height: 4),
      Text(S.t('yourResult'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: kInk, fontFamily: 'Poppins')),
      const SizedBox(height: 10),
      Center(child: RingGauge(p, band)),
      const SizedBox(height: 16),
      FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(S.t('endoRiskLabel'), style: const TextStyle(fontSize: 11, letterSpacing: 1.1, fontWeight: FontWeight.w600, color: kInk3, fontFamily: 'Poppins')),
        const SizedBox(height: 4),
        Text('${(((a['probability'] as num?) ?? 0) * 100).round()}% · ${info.label}', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: info.color, fontFamily: 'Poppins')),
        const SizedBox(height: 6),
        Text(info.desc, style: const TextStyle(color: kInk2, fontSize: 14, height: 1.6, fontFamily: 'Poppins')),
      ])),
      if (drivers.isNotEmpty)
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.t('whatInfluenced'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: kInk, fontFamily: 'Poppins')),
          const SizedBox(height: 10),
          FHChips(drivers),
        ])),
      Text(S.t('disclaimer'), style: const TextStyle(fontSize: 11.5, color: kInk3, height: 1.5, fontFamily: 'Poppins')),
      const SizedBox(height: 10),
      GestureDetector(
        onTap: () => store.go(Screen.wellness),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16),
            color: kCard, border: Border.all(color: const Color(0x1A3B2334))),
          child: Row(children: [
            const Text('🩺', style: TextStyle(fontSize: 20)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(S.t('otherConditions'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: kInk, fontFamily: 'Poppins')),
              Text(S.t('otherConditionsSub'), style: const TextStyle(color: kInk3, fontSize: 11, height: 1.4, fontFamily: 'Poppins')),
            ])),
            const Icon(Icons.chevron_right, color: kInk3, size: 18),
          ]),
        ),
      ),
      if (proto) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(S.t('prototypeWarn'), style: const TextStyle(fontSize: 11.5, color: kInk3, fontFamily: 'Poppins'))),
      if (offline) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(S.t('offlineNote'), style: const TextStyle(fontSize: 11.5, color: kO, fontFamily: 'Poppins'))),
      const SizedBox(height: 14),
      FHButton(S.t('saveReport'), bg: kInk, onTap: () => buildAndShareReport(context, store, a)),
      const SizedBox(height: 10),
      FHButton(S.t('goDashboard'), onTap: () => store.go(store.user?['role'] == 'clinician' ? Screen.clinicianHome : Screen.patientHome, d: -1, tab: true)),
      const SizedBox(height: 24),
    ])));
  }
}

/// Patient dashboard — latest check-in, clinician notes, history, care tips.
class PatientHomeScreen extends StatefulWidget {
  final Store store;
  const PatientHomeScreen({super.key, required this.store});
  @override
  State<PatientHomeScreen> createState() => _PatientHomeScreenState();
}

class _PatientHomeScreenState extends State<PatientHomeScreen> {
  Map<String, dynamic>? _me;
  List<Map<String, dynamic>> _entries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
    widget.store.syncNow();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 900), () {
        if (mounted) maybeShowDailyTip(context);
      });
    });
  }

  Future<void> _load() async {
    try {
      final meF = widget.store.me();
      final diaryF = widget.store.diary(days: 14).catchError((_) => <Map<String, dynamic>>[]);
      final r = await meF;
      final entries = await diaryF;
      if (mounted) setState(() { _me = r; _entries = entries; _loading = false; });
    } catch (_) {
      if (mounted) { setState(() => _loading = false); widget.store.logout(); }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    if (_loading) {
      return FHScaffold(child: Column(children: [
        const FHSkeleton(height: 56, width: 180), const FHSkeleton(height: 110), const FHSkeleton(height: 230), const FHSkeleton(height: 140),
      ]));
    }
    final user = (_me?['user'] as Map?)?.cast<String, dynamic>() ?? s.user ?? {};
    final assessments = (_me?['assessments'] as List? ?? []).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();
    final notes = (_me?['notes'] as List? ?? []).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();
    final latest = assessments.isNotEmpty ? assessments.first : null;
    final answers = latest != null ? ((latest['answers'] as Map?)?.cast<String, dynamic>() ?? <String, dynamic>{}) : <String, dynamic>{};
    widget.store.lastAnswers = (latest?['answers'] as Map?)?.cast<String, dynamic>();
    final name = (user['name']?.toString() ?? '?').split(' ').first;
    final greeting = S.t('hello').replaceAll(',', '');

    final cycleLength = ((double.tryParse('${answers['Cycle_Length_Days']}') ?? 28).round()).clamp(18, 60);
    final lastPeriod = _lastBleedingDay();
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final nextPeriod = lastPeriod?.add(Duration(days: cycleLength));
    final daysUntil = nextPeriod != null
        ? DateTime(nextPeriod.year, nextPeriod.month, nextPeriod.day).difference(todayOnly).inDays
        : null;
    final cycleDay = lastPeriod != null
        ? ((todayOnly.difference(DateTime(lastPeriod.year, lastPeriod.month, lastPeriod.day)).inDays) % cycleLength) + 1
        : null;
    final cycleColor = cycleDay == null
        ? kO
        : cycleDay <= 5
            ? const Color(0xFFF87171)
            : cycleDay <= cycleLength - 14
                ? kO
                : cycleDay <= cycleLength - 12
                    ? const Color(0xFFFBBF24)
                    : const Color(0xFFA78BFA);

    final tips = [S.t('tip1'), S.t('tip2'), S.t('tip3'), S.t('tip4'), S.t('tip5'), S.t('tip6'), S.t('tip7')];
    final tip = tips[DateTime.now().day % tips.length];

    final periodPain = (answers['Dysmenorrhea_Severity'] as num?)?.toDouble();
    final pelvicPain = (answers['Chronic_Pelvic_Pain_Severity'] as num?)?.toDouble();
    final symptoms = <({String label, String value, Color color})>[
      if (periodPain != null) (label: S.t('periodPain'), value: '${periodPain.round()}/10', color: _severity(periodPain)),
      if (pelvicPain != null) (label: S.t('pelvicPain'), value: '${pelvicPain.round()}/10', color: _severity(pelvicPain)),
      if (answers['Fatigue'] != null) (label: S.t('fatigueQ'), value: _yes(answers['Fatigue']) ? S.t('yesLbl') : S.t('noLbl'), color: _yes(answers['Fatigue']) ? const Color(0xFFFBBF24) : const Color(0xFF3ECF8E)),
      if (answers['Bloating_Nausea'] != null) (label: S.t('bloatingQ'), value: _yes(answers['Bloating_Nausea']) ? S.t('yesLbl') : S.t('noLbl'), color: _yes(answers['Bloating_Nausea']) ? const Color(0xFFFBBF24) : const Color(0xFF3ECF8E)),
      if (answers['Heavy_Menstrual_Bleeding'] != null) (label: S.t('heavyBleeding'), value: _yes(answers['Heavy_Menstrual_Bleeding']) ? S.t('yesLbl') : S.t('noLbl'), color: _yes(answers['Heavy_Menstrual_Bleeding']) ? const Color(0xFFFBBF24) : const Color(0xFF3ECF8E)),
      if (answers['Menstrual_Irregularity'] != null) (label: S.t('irregular'), value: _yes(answers['Menstrual_Irregularity']) ? S.t('yesLbl') : S.t('noLbl'), color: _yes(answers['Menstrual_Irregularity']) ? const Color(0xFFFBBF24) : const Color(0xFF3ECF8E)),
      if (answers['Leg_Back_Pain'] != null) (label: S.t('legBackPain'), value: _yes(answers['Leg_Back_Pain']) ? S.t('yesLbl') : S.t('noLbl'), color: _yes(answers['Leg_Back_Pain']) ? const Color(0xFFFBBF24) : const Color(0xFF3ECF8E)),
      if (answers['Known_Cyst_History'] != null) (label: S.t('cystHistory'), value: _yes(answers['Known_Cyst_History']) ? S.t('yesLbl') : S.t('noLbl'), color: _yes(answers['Known_Cyst_History']) ? const Color(0xFFFBBF24) : const Color(0xFF3ECF8E)),
    ];

    /// Compact Mon–Sun strip like the reference trackers: today ring, period
    /// days in rose, logged-symptom days get an amber dot.
    Widget _weekStrip(DateTime todayOnly, DateTime? lastPeriod) {
      final monday = todayOnly.subtract(Duration(days: todayOnly.weekday - 1));
      final byDate = <String, Map<String, dynamic>>{};
      for (final e in _entries) { byDate['${e['date']}'] = e; }
      bool isPeriodDay(DateTime d) {
        if (lastPeriod == null) return false;
        final diff = d.difference(DateTime(lastPeriod.year, lastPeriod.month, lastPeriod.day)).inDays;
        return diff >= 0 && diff < 5;
      }
      return Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(18), border: Border.all(color: const Color(0x1A3B2334))),
        child: Row(children: [
          for (var i = 0; i < 7; i++)
            Expanded(child: Builder(builder: (_) {
              final d = monday.add(Duration(days: i));
              final key = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
              final entry = byDate[key];
              final bleeding = ['spotting', 'light', 'medium', 'heavy'].contains('${entry?['bleeding'] ?? ''}');
              final pain = (entry?['pain'] as num?)?.toDouble() ?? 0;
              final isToday = d == todayOnly, isPeriod = isPeriodDay(d);
              return Column(children: [
                Text(DateFormat.E(S.loc).format(d).substring(0, 2).toUpperCase(),
                    style: TextStyle(fontSize: 9.5, fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                        color: isToday ? kO : kInk3, fontFamily: 'Poppins')),
                const SizedBox(height: 5),
                Container(
                  width: 34, height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isPeriod ? kR.withOpacity(.85) : isToday ? kO.withOpacity(.2) : Colors.transparent,
                    border: Border.all(color: isToday ? kO : isPeriod ? Colors.transparent : const Color(0x223B2334)),
                  ),
                  child: Center(child: Text('${d.day}', style: TextStyle(fontSize: 12.5, fontWeight: isToday || isPeriod ? FontWeight.w700 : FontWeight.w400,
                      color: isPeriod ? kInk : isToday ? kO : kInk, fontFamily: 'Poppins'))),
                ),
                const SizedBox(height: 4),
                SizedBox(height: 6, child: bleeding
                    ? Container(width: 5, height: 5, decoration: const BoxDecoration(shape: BoxShape.circle, color: kR))
                    : pain > 0
                        ? Container(width: 5, height: 5, decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFFFBBF24).withOpacity(.9)))
                        : const SizedBox()),
              ]);
            })),
        ]),
      );
    }

    Widget noteCard(Map<String, dynamic> n) {
      final clinician = (n['clinician'] as Map?)?['name'] ?? 'Clinician';
      return Padding(padding: const EdgeInsets.only(top: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FHPill(n['status']?.toString() ?? 'reviewed'),
        const SizedBox(height: 6),
        Text('${n['text']}', style: const TextStyle(color: kInk2, fontSize: 14, fontFamily: 'Poppins')),
        const SizedBox(height: 4),
        Text('— $clinician · ${fhDate(n['createdAt'])}', style: const TextStyle(color: kInk3, fontSize: 12, fontFamily: 'Poppins')),
      ]));
    }

    return FHScaffold(child: Stack(children: [
      SingleChildScrollView(padding: const EdgeInsets.only(bottom: 110), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const FHLogo(width: 24),
              const SizedBox(width: 7),
              Text(_dateText(today), style: const TextStyle(color: kInk3, fontSize: 11, fontFamily: 'Poppins')),
            ]),
            const SizedBox(height: 4),
            Text('$greeting, $name 👋', style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
            const SizedBox(height: 2),
            Text(S.t('tagline'), style: const TextStyle(fontSize: 11.5, color: kInk3, fontFamily: 'Poppins')),
          ])),
          Row(children: [
            VoiceButton(store: s),
            const SizedBox(width: 4),
            GestureDetector(onTap: () => s.go(Screen.profile), child: FHAvatar(user['name']?.toString())),
          ]),
        ]),
        const SizedBox(height: 14),
        _weekStrip(todayOnly, lastPeriod),
        // Hero risk gauge — endometriosis likelihood from latest check-in
        GestureDetector(
          onTap: () => s.go(Screen.insights),
          child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                colors: [kR.withOpacity(.22), kO.withOpacity(.12), const Color(0x0D3B2334)]),
              border: Border.all(color: kR.withOpacity(.35))),
            child: Column(children: [
              Text(S.t('endoRiskLabel'), style: const TextStyle(fontSize: 11, letterSpacing: 1.2, fontWeight: FontWeight.w600, color: kInk3, fontFamily: 'Poppins')),
              const SizedBox(height: 8),
              if (latest != null) ...[
                RingGauge((latest['probability'] as num?)?.toDouble() ?? 0, latest['band']?.toString() ?? 'low'),
                const SizedBox(height: 4),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  FHPill('${bandInfo(latest['band']?.toString() ?? 'low').label} · ${fhDate(latest['createdAt'])}', color: bandInfo(latest['band']?.toString() ?? 'low').color),
                ]),
              ] else ...[
                const Text('🌸', style: TextStyle(fontSize: 44)),
                const SizedBox(height: 6),
                Text(S.t('firstCheckin'), style: const TextStyle(fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
                const SizedBox(height: 4),
                Text(S.t('firstCheckinD'), style: const TextStyle(color: kInk2, fontSize: 13, fontFamily: 'Poppins')),
                const SizedBox(height: 12),
                FHButton(S.t('start'), onTap: s.startCheckin),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: FHQuickAction(emoji: '📝', title: S.t('logSymptoms'), subtitle: S.t('diarySub'), color: kR, onTap: () => s.go(Screen.diary))),
          const SizedBox(width: 10),
          Expanded(child: FHQuickAction(emoji: '🌙', title: S.t('cycle'), subtitle: S.t('cyclePrediction'), color: kO, onTap: () => s.go(Screen.cycle))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: FHQuickAction(emoji: '🏥', title: S.t('findClinic'), subtitle: S.t('clinicsNearYou'), color: const Color(0xFFFBBF24), onTap: () => s.go(Screen.clinics))),
          const SizedBox(width: 10),
          Expanded(child: FHQuickAction(emoji: '🩺', title: S.t('wellnessCheck'), subtitle: S.t('wellnessCheckSub'), color: const Color(0xFFA78BFA), onTap: () => s.go(Screen.wellness))),
        ]),
        const SizedBox(height: 14),
        // Connect — AI assistant + care team messaging in one compact card
        FHCard(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: [
          _connectRow('✨', S.t('aiChatTitle'), S.t('assistantSub'),
              () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(store: s, ai: true)))),
          const Divider(color: Color(0x143B2334), height: 1, indent: 14, endIndent: 14),
          _connectRow('💬', S.t('messageClinician'), S.t('messageClinicianSub'),
              () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MessagesScreen(store: s)))),
        ])),
        const SizedBox(height: 6),
        FHSectionTitle(S.t('dailyInsights')),
        FHCard(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('💡', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 10),
          Expanded(child: Text(tip, style: const TextStyle(color: kInk, fontSize: 13.5, height: 1.6, fontFamily: 'Poppins'))),
        ])),
        FHSectionTitle(S.t('yourCycle'), action: S.t('viewCycle'), onAction: () => s.go(Screen.cycle)),
        FHCard(onTap: () => s.go(Screen.cycle), child: Row(children: [
          FHProgressRing(
            value: cycleDay == null ? 0 : cycleDay / cycleLength,
            top: cycleDay == null ? '—' : '$cycleDay',
            bottom: S.t('cycleDay'),
            color: cycleColor,
            size: 92,
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              lastPeriod == null
                  ? S.t('logPeriodD')
                  : daysUntil == null
                      ? S.t('cyclePrediction')
                      : daysUntil > 0
                          ? '${S.t('nextPeriod')} · ${S.t('nextPeriodIn', {'n': '$daysUntil'})}'
                          : daysUntil == 0
                              ? S.t('periodToday')
                              : S.t('periodLate', {'n': '${-daysUntil}'}),
              style: const TextStyle(color: kInk, fontSize: 13, height: 1.5, fontFamily: 'Poppins'),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              FHPill(S.t('cycleLengthDays', {'n': '$cycleLength'}), color: kO),
              if (cycleDay != null) FHPill(S.t('cycleDay') + ' $cycleDay', color: cycleColor),
            ]),
          ])),
          const Icon(Icons.chevron_right, color: kInk3, size: 18),
        ])),
        if (symptoms.isNotEmpty) ...[
          FHSectionTitle(S.t('yourSymptoms'), action: S.t('seePatterns'), onAction: () => s.go(Screen.insights)),
          FHCard(child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final x in symptoms) FHPill('${x.label}: ${x.value}', color: x.color),
          ])),
        ],
        if (_entries.isNotEmpty)
          FHSectionTitle(S.t('recentActivity'), action: S.t('viewAll'), onAction: () => s.go(Screen.diary)),
        if (_entries.isNotEmpty)
          FHCard(child: Column(children: [
            for (final e in _entries.take(3))
              Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(fhDate(e['date']), style: const TextStyle(fontSize: 13, color: kInk, fontFamily: 'Poppins')),
                Text([
                  if (e['pain'] != null) '${S.t('painLevel')} ${e['pain']}/10',
                  if ((e['bleeding']?.toString() ?? '').isNotEmpty && e['bleeding'] != 'none') _bleedLabel(e['bleeding']!.toString()),
                ].join(' · '), style: const TextStyle(fontSize: 11, color: kInk3, fontFamily: 'Poppins')),
              ])),
          ]))
        else
          FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(S.t('noRecent'), style: const TextStyle(color: kInk2, fontSize: 13, fontFamily: 'Poppins')),
            const SizedBox(height: 12),
            FHButton(S.t('logSymptoms'), onTap: () => s.go(Screen.diary)),
          ])),
        if (notes.isNotEmpty) ...[
          FHSectionTitle(S.t('fromClinician')),
          FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final n in notes) noteCard(n),
          ])),
        ],
        FHSectionTitle(S.t('history')),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (assessments.isEmpty) Text(S.t('noCheckins'), style: const TextStyle(color: kInk2, fontSize: 14, fontFamily: 'Poppins')),
          for (final x in assessments)
            Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(fhDate(x['createdAt']), style: const TextStyle(fontSize: 14, color: kInk, fontFamily: 'Poppins')),
              FHPill('${bandInfo(x['band']?.toString() ?? 'low').label} · ${(((x['probability'] as num?) ?? 0) * 100).round()}%', color: bandInfo(x['band']?.toString() ?? 'low').color),
            ])),
        ])),
      ])),
      Positioned(left: 14, right: 14, bottom: 0,
          child: FHNav(selected: 0, clinician: false, store: s)),
    ]));
  }

  String _dateText(DateTime d) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return '${days[d.weekday - 1]}, ${d.day} ${months[d.month - 1]}';
  }

  DateTime? _lastBleedingDay() {
    final dates = _entries
        .where((e) => ['light', 'medium', 'heavy', 'spotting'].contains('${e['bleeding']}'))
        .map((e) => DateTime.tryParse('${e['date']}'))
        .whereType<DateTime>()
        .toList()
      ..sort();
    return dates.isEmpty ? null : dates.last;
  }

  Color _severity(num v) => v >= 7 ? const Color(0xFFF87171) : v >= 4 ? const Color(0xFFFBBF24) : const Color(0xFF3ECF8E);
  bool _yes(dynamic v) => v == 1 || v == true || v == '1';

  String _bleedLabel(String v) {
    const keys = {'spotting': 'bleedSpotting', 'light': 'bleedLight', 'medium': 'bleedMedium', 'heavy': 'bleedHeavy'};
    return S.t(keys[v] ?? 'bleeding');
  }

  Widget _connectRow(String icon, String title, String sub, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Row(children: [
      Text(icon, style: const TextStyle(fontSize: 20)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5, color: kInk, fontFamily: 'Poppins')),
        Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: kInk3, fontSize: 11, fontFamily: 'Poppins')),
      ])),
      const Icon(Icons.chevron_right, color: kInk3, size: 18),
    ])),
  );
}

/// Pain & cycle diary — one entry per day (pain 0-10, bleeding, note).
class DiaryScreen extends StatefulWidget {
  final Store store;
  const DiaryScreen({super.key, required this.store});
  @override
  State<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends State<DiaryScreen> {
  List<Map<String, dynamic>> _entries = [];
  bool _loading = true, _saving = false;
  DateTime _date = DateTime.now();
  double _pain = 0;
  String _bleeding = '';
  final _symptoms = <String>{};
  final _note = TextEditingController();

  static const _bleedKeys = ['bleedNone', 'bleedSpotting', 'bleedLight', 'bleedMedium', 'bleedHeavy'];
  static const _bleedVals = ['none', 'spotting', 'light', 'medium', 'heavy'];
  static const _symKeys = ['cramps', 'headache', 'fatigue', 'bloating', 'nausea', 'backache',
    'breast_tenderness', 'dizziness', 'insomnia', 'low_mood', 'diarrhea', 'constipation', 'acne', 'heavy_flow'];
  static const _symIcons = {'cramps': Icons.bolt, 'headache': Icons.sentiment_very_dissatisfied,
    'fatigue': Icons.battery_2_bar, 'bloating': Icons.bubble_chart, 'nausea': Icons.sick,
    'backache': Icons.accessibility_new, 'breast_tenderness': Icons.favorite, 'dizziness': Icons.motion_photos_on,
    'insomnia': Icons.bedtime, 'low_mood': Icons.cloud, 'diarrhea': Icons.wc,
    'constipation': Icons.hourglass_bottom, 'acne': Icons.face, 'heavy_flow': Icons.water_drop};
  // discharge kinds — single-select, stored in the same symptoms list as 'd_*'
  static const _discharge = [('d_none', 'symDNone', Icons.do_not_disturb_alt, Color(0xFF8B9BB4)),
    ('d_sticky', 'symDSticky', Icons.opacity, Color(0xFFB9A5F0)),
    ('d_creamy', 'symDCreamy', Icons.water_drop, Color(0xFFF5C6A4)),
    ('d_watery', 'symDWatery', Icons.water, Color(0xFF4DA0A4)),
    ('d_eggwhite', 'symDEgg', Icons.egg_outlined, Color(0xFFE8C95A)),
    ('d_unusual', 'symDUnusual', Icons.help_outline, Color(0xFFF87171))];
  static const _symLabel = {'d_none': 'symDNone', 'd_sticky': 'symDSticky', 'd_creamy': 'symDCreamy',
    'd_watery': 'symDWatery', 'd_eggwhite': 'symDEgg', 'd_unusual': 'symDUnusual',
    'cramps': 'symCramps', 'headache': 'symHeadache', 'fatigue': 'symFatigue',
    'bloating': 'symBloating', 'nausea': 'symNausea', 'backache': 'symBackache',
    'breast_tenderness': 'symBreastTender', 'dizziness': 'symDizziness', 'insomnia': 'symInsomnia',
    'low_mood': 'symLowMood', 'diarrhea': 'symDiarrhea', 'constipation': 'symConstipation',
    'acne': 'symAcne', 'heavy_flow': 'symHeavyFlow'};

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final e = await widget.store.diary();
      if (mounted) setState(() { _entries = e; _loading = false; _prefill(); });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Load any existing entry for the selected date into the form.
  void _prefill() {
    final key = _iso(_date);
    final matches = _entries.where((x) => '${x['date']}' == key);
    if (matches.isEmpty) return;
    final e = matches.first;
    setState(() {
      _pain = ((e['pain'] as num?)?.toDouble() ?? 0).clamp(0, 10);
      _bleeding = '${e['bleeding'] ?? ''}';
      _symptoms
        ..clear()
        ..addAll(((e['symptoms'] as List?) ?? []).map((x) => '$x'));
      _note.text = '${e['note'] ?? ''}';
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final date = '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';
      await widget.store.saveDiaryEntry({
        'date': date, 'pain': _pain.round(), 'bleeding': _bleeding,
        'symptoms': _symptoms.toList(), 'note': _note.text.trim(),
      });
      _note.clear();
      Store.toastController.add(S.t('entrySaved'));
      await _load();
    } on ApiError catch (e) {
      Store.toastController.add(e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return FHScaffold(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => s.backOr(Screen.patientHome)),
      const SizedBox(height: 20),
      Text(S.t('diaryTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
      const SizedBox(height: 4),
      Text(S.t('diarySub'), style: const TextStyle(color: kInk2, fontSize: 13, height: 1.5, fontFamily: 'Poppins')),
      const SizedBox(height: 16),
      Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator(color: kR))
          : ListView(children: [
              FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FHLabel(S.t('logToday')),
                GestureDetector(
                  onTap: () async {
                    final d = await showDatePicker(
                      context: context, initialDate: _date,
                      firstDate: DateTime.now().subtract(const Duration(days: 365)), lastDate: DateTime.now(),
                      builder: (_, child) => Theme(data: ThemeData.dark().copyWith(colorScheme: const ColorScheme.dark(primary: kR)), child: child!),
                    );
                    if (d != null) setState(() { _date = d; _prefill(); });
                  },
                  child: Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                    decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(16), border: Border.all(color: kInk4)),
                    child: Row(children: [
                      Text(fhDate(_date.toIso8601String()), style: const TextStyle(color: kInk, fontSize: 15, fontFamily: 'Poppins')),
                      const Spacer(), const Icon(Icons.calendar_today, size: 16, color: kInk3),
                    ])),
                ),
                FHSlider(S.t('painLevel'), value: _pain, onChanged: (v) => setState(() => _pain = v)),
                FHLabel(S.t('bleeding')),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (var i = 0; i < _bleedKeys.length; i++)
                    GestureDetector(
                      onTap: () => setState(() => _bleeding = _bleeding == _bleedVals[i] ? '' : _bleedVals[i]),
                      child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16),
                          gradient: _bleeding == _bleedVals[i] ? const LinearGradient(colors: [kR, kO]) : null,
                          border: Border.all(color: _bleeding == _bleedVals[i] ? Colors.transparent : kInk4)),
                        child: Text(S.t(_bleedKeys[i]), style: const TextStyle(fontSize: 13, color: kInk, fontFamily: 'Poppins'))),
                    ),
                ]),
                FHLabel(S.t('dischargeQ')),
                Wrap(spacing: 4, runSpacing: 12, children: [
                  for (final d in _discharge)
                    FHSymptom(icon: d.$3, label: S.t(d.$2), color: d.$4,
                        on: _symptoms.contains(d.$1),
                        onTap: () => setState(() {
                          final was = _symptoms.contains(d.$1);
                          _symptoms.removeWhere((x) => x.startsWith('d_'));
                          if (!was) _symptoms.add(d.$1);
                        })),
                ]),
                FHLabel(S.t('symptomsQ')),
                Wrap(spacing: 4, runSpacing: 12, children: [
                  for (final k in _symKeys)
                    FHSymptom(icon: _symIcons[k]!, label: S.t(_symLabel[k]!), color: kR,
                        on: _symptoms.contains(k),
                        onTap: () => setState(() => _symptoms.contains(k) ? _symptoms.remove(k) : _symptoms.add(k))),
                ]),
                const SizedBox(height: 12),
                FHInput(controller: _note, hint: S.t('noteHint')),
                FHButton(S.t('saveEntry'), loading: _saving, onTap: _save),
              ])),
              const SizedBox(height: 6),
              Text(S.t('recentEntries'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: kInk, fontFamily: 'Poppins')),
              const SizedBox(height: 8),
              if (_entries.isEmpty) Text(S.t('noEntries'), style: const TextStyle(color: kInk2, fontSize: 14, fontFamily: 'Poppins')),
              for (final e in _entries) _entryTile(e),
              const SizedBox(height: 30),
            ])),
    ]));
  }

  Widget _entryTile(Map<String, dynamic> e) {
    final bleed = e['bleeding']?.toString() ?? '';
    final bleedLabel = _bleedVals.contains(bleed) ? S.t(_bleedKeys[_bleedVals.indexOf(bleed)]) : '';
    return FHCard(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(fhDate(e['date']), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: kInk, fontFamily: 'Poppins')),
        const SizedBox(height: 4),
        Text([
          if (e['pain'] != null) '${S.t('painLevel')}: ${e['pain']}/10',
          if (bleedLabel.isNotEmpty) '$bleedLabel',
          if (((e['symptoms'] as List?) ?? []).isNotEmpty)
            ((e['symptoms'] as List).map((x) => _symLabel['$x']).whereType<String>().map(S.t).join(', ')),
          if ((e['note']?.toString() ?? '').isNotEmpty) '${e['note']}',
        ].where((p) => p.isNotEmpty).join(' · '), style: const TextStyle(color: kInk2, fontSize: 13, fontFamily: 'Poppins')),
      ])),
      GestureDetector(
        onTap: () async {
          try { await widget.store.deleteDiaryEntry('${e['_id']}'); _load(); }
          catch (err) { Store.toastController.add('$err'); }
        },
        child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.delete_outline, size: 18, color: kInk3)),
      ),
    ]));
  }
}

/// Learn — static education articles about endometriosis.
class LearnScreen extends StatefulWidget {
  final Store store;
  const LearnScreen({super.key, required this.store});
  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  String? _open;
  String _q = '';
  String _cat = '';

  static Color _catColor(String cat) => const {
    'basics': Color(0xFFB9A5F0), 'daily': Color(0xFFE87FB0),
    'treatment': Color(0xFF4DA0A4), 'support': Color(0xFFF5C6A4),
  }[cat] ?? kR;

  static const _cats = {
    '': 'learnAll',
    'basics': 'learnBasics',
    'daily': 'learnDaily',
    'treatment': 'learnTreatment',
    'support': 'learnSupport',
  };

  static const _articles = <Map<String, String>>[
    {'title': 'whatIs', 'body': 'whatIsD', 'cat': 'basics', 'emoji': '🌸'},
    {'title': 'symptomsT', 'body': 'symptomsD', 'cat': 'basics', 'emoji': '🔍'},
    {'title': 'cycleBasics', 'body': 'cycleBasicsD', 'cat': 'basics', 'emoji': '🌙'},
    {'title': 'myths', 'body': 'mythsD', 'cat': 'basics', 'emoji': '💭'},
    {'title': 'painToolkit', 'body': 'painToolkitD', 'cat': 'daily', 'emoji': '🔥'},
    {'title': 'nutrition', 'body': 'nutritionD', 'cat': 'daily', 'emoji': '🥗'},
    {'title': 'workSchool', 'body': 'workSchoolD', 'cat': 'daily', 'emoji': '💼'},
    {'title': 'managing', 'body': 'managingD', 'cat': 'treatment', 'emoji': '🧰'},
    {'title': 'doctorVisit', 'body': 'doctorVisitD', 'cat': 'treatment', 'emoji': '🩺'},
    {'title': 'whenSee', 'body': 'whenSeeD', 'cat': 'treatment', 'emoji': '🚩'},
    {'title': 'fertility', 'body': 'fertilityD', 'cat': 'support', 'emoji': '🌱'},
    {'title': 'supportArticle', 'body': 'supportArticleD', 'cat': 'support', 'emoji': '🤝'},
  ];

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final q = _q.toLowerCase();
    final items = _articles.where((a) {
      final matchQ = q.isEmpty ||
          S.t(a['title']!).toLowerCase().contains(q) ||
          S.t(a['body']!).toLowerCase().contains(q);
      final matchC = _cat.isEmpty || a['cat'] == _cat;
      return matchQ && matchC;
    }).toList();

    return FHScaffold(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => s.backOr(Screen.patientHome)),
      const SizedBox(height: 4),
      Text(S.t('learnTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
      const SizedBox(height: 4),
      Text(S.t('learnSub'), style: const TextStyle(color: kInk2, fontSize: 13, fontFamily: 'Poppins')),
      const SizedBox(height: 14),
      _TipOfDayCard(tip: tipOfDay()),
      const SizedBox(height: 14),
      FHInput(hint: S.t('learnSearch'), onChanged: (v) => setState(() => _q = v)),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final e in _cats.entries)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: FHSymptom(
                icon: const {'': Icons.grid_view_rounded, 'basics': Icons.local_florist_outlined,
                    'daily': Icons.self_improvement, 'treatment': Icons.medical_services_outlined,
                    'support': Icons.favorite_border}[e.key]!,
                label: S.t(e.value), on: _cat == e.key, color: kR,
                onTap: () => setState(() => _cat = _cat == e.key ? '' : e.key),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      Expanded(child: ListView(children: [
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Center(child: Text(S.t('noResults'), style: const TextStyle(color: kInk2, fontFamily: 'Poppins'))),
          ),
        for (final a in items)
          GestureDetector(
            onTap: () => setState(() => _open = _open == a['title'] ? null : a['title']),
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: _catColor(a['cat']!).withOpacity(.13),
                border: Border.all(color: _catColor(a['cat']!).withOpacity(.4)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text(S.t(a['title']!), style: const TextStyle(fontSize: 17, height: 1.3, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins'))),
                  const SizedBox(width: 10),
                  Text(a['emoji']!, style: const TextStyle(fontSize: 34)),
                ]),
                if (_open == a['title']) ...[
                  const SizedBox(height: 10),
                  Text(S.t(a['body']!), style: const TextStyle(color: kInk, fontSize: 13.5, height: 1.7, fontFamily: 'Poppins')),
                ],
              ]),
            ),
          ),
        const SizedBox(height: 30),
      ])),
    ]));
  }
}

/// Find a clinic — referral guidance (clinics appear once they join FlareHaven).
/// Clinic finder — pick a state or share your location to see low-resource
/// (public/safety-net) clinics, with one-tap directions via Google Maps.
class ClinicsScreen extends StatefulWidget {
  final Store store;
  const ClinicsScreen({super.key, required this.store});
  @override
  State<ClinicsScreen> createState() => _ClinicsScreenState();
}

class _ClinicsScreenState extends State<ClinicsScreen> {
  String? _state;
  double? _lat, _lng;
  List<Map<String, dynamic>> _clinics = [];
  bool _loading = false, _locating = false;
  String _locNote = '';

  @override
  void initState() {
    super.initState();
    _state = widget.store.user?['state']?.toString();
    if (_state == null || _state!.isEmpty) _state = null;
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await widget.store.clinics(state: _state ?? '', lat: _lat, lng: _lng);
      if (mounted) setState(() { _clinics = (r['clinics'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList(); _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// GPS → reverse-geocode to a state (Nominatim, no key needed) → filter list.
  Future<void> _useMyLocation() async {
    setState(() { _locating = true; _locNote = ''; });
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        if (mounted) setState(() { _locating = false; _locNote = S.t('locationDenied'); });
        return;
      }
      final pos = await Geolocator.getCurrentPosition(timeLimit: const Duration(seconds: 12));
      // reverse-geocode only for the friendly note — coords drive the sorting
      String near = '';
      try {
        final uri = Uri.parse('https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=${pos.latitude}&lon=${pos.longitude}');
        final r = await http.get(uri, headers: {'User-Agent': 'FlareHaven/1.0 (clinic finder)'}).timeout(const Duration(seconds: 15));
        final addr = (jsonDecode(r.body)['address'] as Map?)?.cast<String, dynamic>() ?? {};
        final raw = '${addr['state'] ?? ''} ${addr['state_district'] ?? ''} ${addr['city'] ?? ''} ${addr['town'] ?? ''} ${addr['county'] ?? ''}'.toLowerCase();
        for (final st in kStates) {
          if (raw.contains(st == 'FCT (Abuja)' ? 'fct' : st.split(' ').first.toLowerCase())) { near = st; break; }
        }
      } catch (_) {}
      setState(() { _lat = pos.latitude; _lng = pos.longitude; _state = null; _locNote = near.isEmpty ? S.t('clinicsNearYou') : '${S.t('clinicsNear')} $near'; });
      await _load();
    } catch (_) {
      if (mounted) setState(() { _locating = false; _locNote = S.t('locationFailed'); });
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _openMaps(String name, String area, String state) async {
    final q = Uri.encodeComponent('$name $area $state Nigeria hospital');
    final uri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$q');
    try { await launchUrl(uri, mode: LaunchMode.externalApplication); } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final shown = _lat != null ? _clinics.take(12).toList() : _clinics;
    return FHScaffold(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => s.backOr(Screen.patientHome)),
      const SizedBox(height: 20),
      Text(S.t('clinicsTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
      const SizedBox(height: 4),
      Text(S.t('clinicsSub'), style: const TextStyle(color: kInk2, fontSize: 13, height: 1.5, fontFamily: 'Poppins')),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(child: StatePicker(value: _state, onPick: (v) { setState(() { _state = v; _lat = null; _lng = null; _locNote = ''; }); _load(); })),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FHButton(_locating ? '…' : S.t('nearMe'), bg: kO, onTap: _locating ? null : _useMyLocation),
        ),
      ]),
      if (_locNote.isNotEmpty)
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_locNote, style: const TextStyle(color: kO, fontSize: 12.5, fontFamily: 'Poppins'))),
      if (_lat != null && _clinics.length > shown.length)
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(S.t('nearestClinicsNote'), style: const TextStyle(color: kInk3, fontSize: 11.5, fontFamily: 'Poppins'))),
      Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator(color: kR))
          : shown.isEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(
                  _state == null && _lat == null ? S.t('pickStateClinics') : S.t('noClinicsState'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: kInk3, fontSize: 14, height: 1.6, fontFamily: 'Poppins'))))
              : ListView.separated(
                  itemCount: shown.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final c = shown[i];
                    final km = c['km'];
                    return FHCard(child: Row(children: [
                      Container(width: 44, height: 44, decoration: BoxDecoration(shape: BoxShape.circle, color: kR.withOpacity(.15), border: Border.all(color: kR.withOpacity(.4))),
                          child: const Center(child: Text('🏥', style: TextStyle(fontSize: 20)))),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: kInk, fontFamily: 'Poppins')),
                        const SizedBox(height: 3),
                        Text('${c['area']} · ${c['state']}${km != null ? ' · ${km}km' : ''}', style: const TextStyle(color: kInk3, fontSize: 12, fontFamily: 'Poppins')),
                      ])),
                      GestureDetector(
                        onTap: () => _openMaps('${c['name']}', '${c['area']}', '${c['state']}'),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), color: kR.withOpacity(.18), border: Border.all(color: kR.withOpacity(.45))),
                          child: Text(S.t('directions'), style: const TextStyle(color: kR, fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'Poppins'))),
                      ),
                    ]));
                  })),
      const SizedBox(height: 8),
      Text(S.t('clinicsDisclaimer'), style: const TextStyle(color: kInk4, fontSize: 11, height: 1.5, fontFamily: 'Poppins')),
    ]));
  }
}

/// Compact "tip of the day" card shown at the top of the Learn tab.
class _TipOfDayCard extends StatelessWidget {
  final FHTip tip;
  const _TipOfDayCard({required this.tip});
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [kR.withOpacity(.22), kO.withOpacity(.10)]),
        border: Border.all(color: kR.withOpacity(.30)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 46, height: 46,
          decoration: BoxDecoration(shape: BoxShape.circle, color: kInk.withOpacity(.10), border: Border.all(color: kInk.withOpacity(.20))),
          child: Center(child: Text(tip.icon, style: const TextStyle(fontSize: 22))),
        ),
        const SizedBox(width: 14),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('TIP OF THE DAY', style: TextStyle(fontSize: 9.5, letterSpacing: 1.8, fontWeight: FontWeight.w600, color: kO, fontFamily: 'Poppins')),
          const SizedBox(height: 4),
          Text(tip.title, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: kInk, fontFamily: 'Poppins')),
          const SizedBox(height: 4),
          Text(tip.body, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.45, color: kInk2, fontFamily: 'Poppins')),
        ])),
      ]),
    );
  }
}

/// Nigerian state dropdown used in onboarding and profile.
class StatePicker extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onPick;
  const StatePicker({super.key, this.value, required this.onPick});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    FHLabel(S.t('yourState')),
    FHSelect(value: value, options: kStates, hint: S.t('selectState'), onChanged: onPick),
  ]);
}
