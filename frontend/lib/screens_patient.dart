import 'package:flutter/material.dart';
import 'l10n.dart';
import 'store.dart';
import 'widgets.dart';
import 'report.dart';

/// Field descriptor: [key, labelKey, type, min, max]
/// types: text, email, password, num, yn, sl
const _steps = <Map<String, dynamic>>[
  {'t': 'createAccountT', 'e': '🌸', 'd': 'createAccountD', 'first': true, 'f': [
    ['name', 'fullName', 'text'], ['email', 'email', 'email'], ['password', 'newPassword', 'password'],
    ['clinic', 'clinicFieldHint', 'text']]},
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
    ['Painful_Urination_Cyclic', 'painfulUrination', 'yn']]},
  {'t': 'lifeT', 'e': '☀️', 'd': 'lifeD', 'f': [
    ['Fatigue', 'fatigueQ', 'yn'], ['Bloating_Nausea', 'bloatingQ', 'yn'], ['Missed_Work_School', 'missedWork', 'yn'],
    ['Symptom_Duration_Months', 'monthsSymptoms', 'num', 0, 240]]},
  {'t': 'historyT', 'e': '🛡️', 'd': 'historyD', 'f': [
    ['Family_History_Endometriosis', 'familyHx', 'yn'], ['Prior_Pelvic_Surgery', 'priorSurgery', 'yn'],
    ['Prior_PID', 'priorPID', 'yn'], ['consent', 'consentText', 'yn'], ['research', 'researchText', 'yn']]},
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
  String _err = '';
  bool _busy = false;

  Store get s => widget.store;
  int get step => s.quizStep;
  bool get guest => s.token.isEmpty;
  int get first => guest ? 0 : 1;

  List<List<dynamic>> get fields => [
        for (final f in _steps[step]['f'] as List)
          if (guest || (f[0] != 'consent' && f[0] != 'research')) f,
      ];

  @override
  void dispose() {
    for (final c in _ctrl.values) { c.dispose(); }
    super.dispose();
  }

  TextEditingController _c(String k) =>
      _ctrl.putIfAbsent(k, () => TextEditingController(text: s.answers[k]?.toString() ?? ''));

  dynamic _val(List<dynamic> f) {
    final k = f[0] as String, t = f[2] as String;
    if (t == 'yn' || t == 'sl') return s.answers[k];
    final txt = _c(k).text.trim();
    if (txt.isEmpty) return null;
    return t == 'num' ? double.tryParse(txt) : txt;
  }

  Future<void> _next() async {
    // validate like web next()
    for (final f in fields) {
      final l = S.t(f[1] as String), t = f[2] as String;
      final v = _val(f);
      if (t != 'sl' && (v == null || v == '')) { setState(() => _err = S.t('pleaseAnswer', {'f': l})); return; }
      if (t == 'num') {
        final vn = v is num ? v.toDouble() : double.tryParse('$v') ?? double.nan;
        if (vn < (f[3] as num) || vn > (f[4] as num)) {
          setState(() => _err = S.t('between', {'f': l, 'a': '${f[3]}', 'b': '${f[4]}'})); return;
        }
      }
    }
    if (step == 5 && guest && s.answers['consent'] != 1) { setState(() => _err = S.t('agreeContinue')); return; }
    if (step == 0) {
      final email = _c('email').text.trim();
      if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(email)) { setState(() => _err = S.t('validEmail')); return; }
      if (_c('password').text.length < 8) { setState(() => _err = S.t('password8')); return; }
    }
    if (step < 5) {
      s.quizStep++;
      s.go(Screen.quiz);
      setState(() => _err = '');
      return;
    }
    // final step — collect answers
    for (final f in fields) {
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
    for (final k in ['name', 'email', 'password', 'height', 'weight', 'clinic', 'consent', 'research']) {
      o.remove(k);
    }
    return o;
  }

  @override
  Widget build(BuildContext context) {
    final st = _steps[step];
    return FHScaffold(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        FHBack(
          inline: true,
          onTap: () {
            if (step > first) { s.quizStep--; s.go(Screen.quiz, d: -1); }
            else s.go(guest ? Screen.login : Screen.patientHome, d: -1);
          },
        ),
        const Spacer(),
        Text(S.t('stepOf', {'s': '${step + 1}'}), style: const TextStyle(fontSize: 13, color: Color(0xB3FFFFFF), fontFamily: 'Poppins')),
      ]),
      const SizedBox(height: 10),
      StepBar(step, 6),
      const SizedBox(height: 20),
      Text(st['e'] as String, style: const TextStyle(fontSize: 44)),
      const SizedBox(height: 8),
      Text(S.t(st['t'] as String), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 6),
      Text(S.t(st['d'] as String), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, height: 1.5, fontFamily: 'Poppins')),
      const SizedBox(height: 24),
      for (final f in fields) _field(f),
      SizedBox(height: 18, child: Text(_err, style: const TextStyle(color: Color(0xFFFFD0D8), fontSize: 13, fontFamily: 'Poppins'))),
      const SizedBox(height: 10),
      FHButton(step == 5 ? S.t('seeResult') : S.t('continue'), loading: _busy, onTap: _next),
      const SizedBox(height: 30),
    ])));
  }

  Widget _field(List<dynamic> f) {
    final k = f[0] as String, label = S.t(f[1] as String), t = f[2] as String;
    return switch (t) {
      'yn' => YesNo(label, value: s.answers[k] as int?, onPick: (v) => setState(() => s.answers[k] = v)),
      'sl' => FHSlider(label, value: (s.answers[k] as num?)?.toDouble() ?? 0, onChanged: (v) => setState(() => s.answers[k] = v)),
      'num' => FHInput(controller: _c(k), hint: label, keyboard: TextInputType.number,
          onChanged: (v) => s.answers[k] = v.isEmpty ? null : double.tryParse(v)),
      'email' => FHInput(controller: _c(k), hint: label,
          keyboard: TextInputType.emailAddress, onChanged: (v) => s.answers[k] = v),
      'password' => FHInput(controller: _c(k), hint: label, obscure: true, onChanged: (v) => s.answers[k] = v),
      _ => FHInput(controller: _c(k), hint: label, onChanged: (v) => s.answers[k] = v),
    };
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
  String _err = '';
  bool _busy = false;

  Store get s => widget.store;
  Map<String, dynamic> get _base => s.lastAnswers ?? {};

  /// [feature key, l10n label key, type] — type: sl = slider 0-10, yn = yes/no, num = number.
  static const _fields = <List<dynamic>>[
    ['Dysmenorrhea_Severity', 'periodPain', 'sl'],
    ['Chronic_Pelvic_Pain_Severity', 'pelvicPain', 'sl'],
    ['Dyspareunia', 'painDuringSex', 'yn'],
    ['Painful_Bowel_Movements', 'painfulBowel', 'yn'],
    ['Painful_Urination_Cyclic', 'painfulUrination', 'yn'],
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

  Future<void> _submit() async {
    for (final f in _fields) {
      final l = S.t(f[1] as String), t = f[2] as String, v = _val(f);
      if (t == 'sl' || t == 'yn') continue; // sliders/yes-no always have a value
      if (v == null) { setState(() => _err = S.t('pleaseAnswer', {'f': l})); return; }
      if (t == 'num') {
        final vn = (v as num).toDouble();
        if (vn < (f[3] as num) || vn > (f[4] as num)) {
          setState(() => _err = S.t('between', {'f': l, 'a': '${f[3]}', 'b': '${f[4]}'})); return;
        }
      }
    }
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

  Widget _field(List<dynamic> f) {
    final k = f[0] as String, label = S.t(f[1] as String), t = f[2] as String;
    return switch (t) {
      'yn' => YesNo(label, value: (_ans[k] ?? _base[k]) as int?, onPick: (v) => setState(() => _ans[k] = v)),
      'sl' => FHSlider(label, value: ((_ans[k] ?? _base[k]) as num?)?.toDouble() ?? 0, onChanged: (v) => setState(() => _ans[k] = v)),
      'num' => FHInput(controller: _c(k), hint: label, keyboard: TextInputType.number),
      _ => FHInput(controller: _c(k), hint: label),
    };
  }

  @override
  Widget build(BuildContext context) {
    return FHScaffold(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        FHBack(inline: true, onTap: () => s.go(Screen.patientHome, d: -1)),
        const Spacer(),
        Text(S.t('monthlyCheckin'), style: const TextStyle(fontSize: 13, color: Color(0xB3FFFFFF), fontFamily: 'Poppins')),
      ]),
      const SizedBox(height: 10),
      Text('🌸', style: const TextStyle(fontSize: 40)),
      const SizedBox(height: 8),
      Text(S.t('checkin'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 6),
      Text(S.t('checkinSub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, height: 1.5, fontFamily: 'Poppins')),
      const SizedBox(height: 22),
      for (final f in _fields) _field(f),
      SizedBox(height: 18, child: Text(_err, style: const TextStyle(color: Color(0xFFFFD0D8), fontSize: 13, fontFamily: 'Poppins'))),
      const SizedBox(height: 10),
      FHButton(S.t('seeResult'), loading: _busy, onTap: _submit),
      const SizedBox(height: 30),
    ])));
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
      FHBack(onTap: () => store.go(store.user?['role'] == 'clinician' ? Screen.clinicianHome : Screen.patientHome, d: -1)),
      const SizedBox(height: 4),
      Text(S.t('yourResult'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 10),
      Center(child: RingGauge(p, band)),
      const SizedBox(height: 16),
      FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(info.label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: info.color, fontFamily: 'Poppins')),
        const SizedBox(height: 6),
        Text(info.desc, style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, height: 1.6, fontFamily: 'Poppins')),
      ])),
      if (drivers.isNotEmpty)
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.t('whatInfluenced'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
          const SizedBox(height: 10),
          FHChips(drivers),
        ])),
      Text(S.t('disclaimer'), style: const TextStyle(fontSize: 11.5, color: Color(0x99FFFFFF), height: 1.5, fontFamily: 'Poppins')),
      if (proto) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(S.t('prototypeWarn'), style: const TextStyle(fontSize: 11.5, color: Color(0x99FFFFFF), fontFamily: 'Poppins'))),
      if (offline) Padding(padding: const EdgeInsets.only(top: 8),
          child: Text(S.t('offlineNote'), style: const TextStyle(fontSize: 11.5, color: kO, fontFamily: 'Poppins'))),
      const SizedBox(height: 14),
      FHButton(S.t('saveReport'), bg: const Color(0x1FFFFFFF), onTap: () => buildAndShareReport(context, store, a)),
      const SizedBox(height: 10),
      FHButton(S.t('goDashboard'), onTap: () => store.go(store.user?['role'] == 'clinician' ? Screen.clinicianHome : Screen.patientHome, d: -1)),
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
  }

  Future<void> _load() async {
    try {
      final r = await widget.store.me();
      List<Map<String, dynamic>> entries = [];
      try {
        entries = await widget.store.diary(days: 14);
      } catch (_) {}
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
    ];

    Widget noteCard(Map<String, dynamic> n) {
      final clinician = (n['clinician'] as Map?)?['name'] ?? 'Clinician';
      return Padding(padding: const EdgeInsets.only(top: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FHPill(n['status']?.toString() ?? 'reviewed'),
        const SizedBox(height: 6),
        Text('${n['text']}', style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')),
        const SizedBox(height: 4),
        Text('— $clinician · ${fhDate(n['createdAt'])}', style: const TextStyle(color: Color(0x80FFFFFF), fontSize: 12, fontFamily: 'Poppins')),
      ]));
    }

    return FHScaffold(child: Stack(children: [
      SingleChildScrollView(padding: const EdgeInsets.only(bottom: 110), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const FHLogo(width: 24),
              const SizedBox(width: 7),
              Text(_dateText(today), style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 11, fontFamily: 'Poppins')),
            ]),
            const SizedBox(height: 4),
            Text('$greeting, $name 👋', style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
          ])),
          GestureDetector(onTap: () => s.go(Screen.profile), child: FHAvatar(user['name']?.toString())),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: FHQuickAction(emoji: '📝', title: S.t('logSymptoms'), subtitle: S.t('diarySub'), color: kR, onTap: () => s.go(Screen.diary))),
          const SizedBox(width: 10),
          Expanded(child: FHQuickAction(emoji: '🌙', title: S.t('cycle'), subtitle: S.t('cyclePrediction'), color: kO, onTap: () => s.go(Screen.cycle))),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: FHQuickAction(emoji: '📈', title: S.t('insights'), subtitle: S.t('insightsSub'), color: const Color(0xFFA78BFA), onTap: () => s.go(Screen.insights))),
          const SizedBox(width: 10),
          Expanded(child: FHQuickAction(emoji: '🤝', title: S.t('resources'), subtitle: S.t('resourcesSub'), color: const Color(0xFFFBBF24), onTap: () => s.go(Screen.resources))),
        ]),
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
              style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 13, height: 1.5, fontFamily: 'Poppins'),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              FHPill(S.t('cycleLengthDays', {'n': '$cycleLength'}), color: kO),
              if (cycleDay != null) FHPill(S.t('cycleDay') + ' $cycleDay', color: cycleColor),
            ]),
          ])),
          const Icon(Icons.chevron_right, color: Color(0x80FFFFFF), size: 18),
        ])),
        FHSectionTitle(S.t('latestCheckin'), action: S.t('viewInsights'), onAction: () => s.go(Screen.insights)),
        if (latest != null)
          FHCard(padding: const EdgeInsets.symmetric(vertical: 20), child: Column(children: [
            RingGauge((latest['probability'] as num?)?.toDouble() ?? 0, latest['band']?.toString() ?? 'low'),
            const SizedBox(height: 6),
            Text(fhDate(latest['createdAt']), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
          ]))
        else
          FHCard(child: Column(children: [
            const Text('🌸', style: TextStyle(fontSize: 48)),
            const SizedBox(height: 6),
            Text(S.t('firstCheckin'), style: const TextStyle(fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
            const SizedBox(height: 4),
            Text(S.t('firstCheckinD'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
            const SizedBox(height: 14),
            FHButton(S.t('start'), onTap: s.startCheckin),
          ])),
        if (symptoms.isNotEmpty) ...[
          FHSectionTitle(S.t('yourSymptoms'), action: S.t('seePatterns'), onAction: () => s.go(Screen.insights)),
          FHCard(child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final x in symptoms) FHPill('${x.label}: ${x.value}', color: x.color),
          ])),
        ],
        FHSectionTitle(S.t('healthTip')),
        FHCard(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('💡', style: TextStyle(fontSize: 26)),
          const SizedBox(width: 10),
          Expanded(child: Text(tip, style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 13.5, height: 1.6, fontFamily: 'Poppins'))),
        ])),
        if (_entries.isNotEmpty)
          FHSectionTitle(S.t('recentActivity'), action: S.t('viewAll'), onAction: () => s.go(Screen.diary)),
        if (_entries.isNotEmpty)
          FHCard(child: Column(children: [
            for (final e in _entries.take(3))
              Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text(fhDate(e['date']), style: const TextStyle(fontSize: 13, color: Color(0xCCFFFFFF), fontFamily: 'Poppins')),
                Text([
                  if (e['pain'] != null) '${S.t('painLevel')} ${e['pain']}/10',
                  if ((e['bleeding']?.toString() ?? '').isNotEmpty && e['bleeding'] != 'none') _bleedLabel(e['bleeding']!.toString()),
                ].join(' · '), style: const TextStyle(fontSize: 11, color: Color(0x99FFFFFF), fontFamily: 'Poppins')),
              ])),
          ]))
        else
          FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(S.t('noRecent'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
            const SizedBox(height: 12),
            FHButton(S.t('logSymptoms'), onTap: () => s.go(Screen.diary)),
          ])),
        if (notes.isNotEmpty) ...[
          FHSectionTitle(S.t('fromClinician')),
          FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final n in notes) noteCard(n),
          ])),
        ],
        FHSectionTitle(S.t('exploreMore')),
        FHCard(child: Wrap(spacing: 8, runSpacing: 8, children: [
          _miniBtn('📚', S.t('openLearn'), () => s.go(Screen.learn)),
          _miniBtn('🏥', S.t('findClinic'), () => s.go(Screen.clinics)),
          _miniBtn('🤝', S.t('resources'), () => s.go(Screen.resources)),
          _miniBtn('ℹ️', S.t('about'), () => s.go(Screen.about)),
        ])),
        FHSectionTitle(S.t('history')),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (assessments.isEmpty) Text(S.t('noCheckins'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')),
          for (final x in assessments)
            Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(fhDate(x['createdAt']), style: const TextStyle(fontSize: 14, color: Color(0xCCFFFFFF), fontFamily: 'Poppins')),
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

  Widget _miniBtn(String icon, String label, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x1AFFFFFF))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(icon, style: const TextStyle(fontSize: 14)), const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12, color: Colors.white, fontFamily: 'Poppins')),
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
  final _note = TextEditingController();

  static const _bleedKeys = ['bleedNone', 'bleedSpotting', 'bleedLight', 'bleedMedium', 'bleedHeavy'];
  static const _bleedVals = ['none', 'spotting', 'light', 'medium', 'heavy'];

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final e = await widget.store.diary();
      if (mounted) setState(() { _entries = e; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final date = '${_date.year}-${_date.month.toString().padLeft(2, '0')}-${_date.day.toString().padLeft(2, '0')}';
      await widget.store.saveDiaryEntry({
        'date': date, 'pain': _pain.round(), 'bleeding': _bleeding, 'note': _note.text.trim(),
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
      FHBack(onTap: () => s.go(Screen.patientHome, d: -1)),
      const SizedBox(height: 20),
      Text(S.t('diaryTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 4),
      Text(S.t('diarySub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, height: 1.5, fontFamily: 'Poppins')),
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
                    if (d != null) setState(() => _date = d);
                  },
                  child: Container(margin: const EdgeInsets.only(bottom: 12), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                    decoration: BoxDecoration(color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x2EFFFFFF))),
                    child: Row(children: [
                      Text(fhDate(_date.toIso8601String()), style: const TextStyle(color: Colors.white, fontSize: 15, fontFamily: 'Poppins')),
                      const Spacer(), const Icon(Icons.calendar_today, size: 16, color: Color(0x80FFFFFF)),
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
                          border: Border.all(color: _bleeding == _bleedVals[i] ? Colors.transparent : const Color(0x2EFFFFFF))),
                        child: Text(S.t(_bleedKeys[i]), style: const TextStyle(fontSize: 13, color: Colors.white, fontFamily: 'Poppins'))),
                    ),
                ]),
                const SizedBox(height: 12),
                FHInput(controller: _note, hint: S.t('noteHint')),
                FHButton(S.t('saveEntry'), loading: _saving, onTap: _save),
              ])),
              const SizedBox(height: 6),
              Text(S.t('recentEntries'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
              const SizedBox(height: 8),
              if (_entries.isEmpty) Text(S.t('noEntries'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')),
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
        Text(fhDate(e['date']), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
        const SizedBox(height: 4),
        Text([
          if (e['pain'] != null) '${S.t('painLevel')}: ${e['pain']}/10',
          if (bleedLabel.isNotEmpty) '$bleedLabel',
          if ((e['note']?.toString() ?? '').isNotEmpty) '${e['note']}',
        ].join(' · '), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
      ])),
      GestureDetector(
        onTap: () async {
          try { await widget.store.deleteDiaryEntry('${e['_id']}'); _load(); }
          catch (err) { Store.toastController.add('$err'); }
        },
        child: const Padding(padding: EdgeInsets.all(6), child: Icon(Icons.delete_outline, size: 18, color: Color(0x80FFFFFF))),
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
      FHBack(onTap: () => s.go(Screen.patientHome, d: -1)),
      const SizedBox(height: 4),
      Text(S.t('learnTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 4),
      Text(S.t('learnSub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
      const SizedBox(height: 14),
      FHInput(hint: S.t('learnSearch'), onChanged: (v) => setState(() => _q = v)),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final e in _cats.entries)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: GestureDetector(
                onTap: () => setState(() => _cat = e.key),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    gradient: _cat == e.key ? const LinearGradient(colors: [kR, kO]) : null,
                    color: _cat == e.key ? null : const Color(0x1FFFFFFF),
                    border: Border.all(color: _cat == e.key ? Colors.transparent : const Color(0x2EFFFFFF)),
                  ),
                  child: Text(S.t(e.value), style: const TextStyle(fontSize: 12, color: Colors.white, fontFamily: 'Poppins')),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      Expanded(child: ListView(children: [
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Center(child: Text(S.t('noResults'), style: const TextStyle(color: Color(0xB3FFFFFF), fontFamily: 'Poppins'))),
          ),
        for (final a in items)
          FHCard(
            onTap: () => setState(() => _open = _open == a['title'] ? null : a['title']),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(a['emoji']!, style: const TextStyle(fontSize: 20)),
                const SizedBox(width: 10),
                Expanded(child: Text(S.t(a['title']!), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Colors.white, fontFamily: 'Poppins'))),
                Icon(_open == a['title'] ? Icons.expand_less : Icons.expand_more, color: Colors.white54),
              ]),
              if (_open == a['title']) ...[
                const SizedBox(height: 10),
                Text(S.t(a['body']!), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, height: 1.7, fontFamily: 'Poppins')),
              ],
            ]),
          ),
        const SizedBox(height: 30),
      ])),
    ]));
  }
}

/// Find a clinic — referral guidance (clinics appear once they join FlareHaven).
class ClinicsScreen extends StatelessWidget {
  final Store store;
  const ClinicsScreen({super.key, required this.store});
  @override
  Widget build(BuildContext context) {
    return FHScaffold(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => store.go(Screen.patientHome, d: -1)),
      const SizedBox(height: 20),
      Text(S.t('clinicsTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 16),
      FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('🏥', style: TextStyle(fontSize: 40)),
        const SizedBox(height: 10),
        Text(S.t('clinicsD'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, height: 1.7, fontFamily: 'Poppins')),
        const SizedBox(height: 12),
        Text(S.t('clinicHint'), style: const TextStyle(color: Color(0x80FFFFFF), fontSize: 12.5, height: 1.6, fontFamily: 'Poppins')),
      ])),
    ]));
  }
}
