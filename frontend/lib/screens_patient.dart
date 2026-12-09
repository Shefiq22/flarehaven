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
    return FHScaffold(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        GestureDetector(
          onTap: () {
            if (step > first) { s.quizStep--; s.go(Screen.quiz, d: -1); }
            else s.go(guest ? Screen.login : Screen.patientHome, d: -1);
          },
          child: Text(S.t('back'), style: const TextStyle(color: kO, fontFamily: 'Poppins'))),
        const Spacer(),
        Text(S.t('stepOf', {'s': '${step + 1}'}), style: const TextStyle(fontSize: 13, color: Color(0xB3FFFFFF), fontFamily: 'Poppins')),
      ]),
      const SizedBox(height: 14),
      StepBar(step, 6),
      const SizedBox(height: 20),
      Text(st['e'] as String, style: const TextStyle(fontSize: 44)),
      const SizedBox(height: 8),
      Text(S.t(st['t'] as String), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 6),
      Text(S.t(st['d'] as String), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, height: 1.5, fontFamily: 'Poppins')),
      const SizedBox(height: 16),
      Expanded(child: SingleChildScrollView(child: Column(children: [
        for (final f in fields) _field(f),
        SizedBox(height: 18, child: Text(_err, style: const TextStyle(color: Color(0xFFFFD0D8), fontSize: 13, fontFamily: 'Poppins'))),
        FHButton(step == 5 ? S.t('seeResult') : S.t('continue'), loading: _busy, onTap: _next),
        const SizedBox(height: 24),
      ]))),
    ]));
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
    return BurstOverlay(color: info.color, child: FHScaffold(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Align(alignment: Alignment.centerLeft, child: Text(S.t('yourResult'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Colors.white, fontFamily: 'Poppins'))),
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
    ]))));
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
      if (mounted) setState(() { _me = r; _loading = false; });
    } catch (_) {
      if (mounted) { setState(() => _loading = false); widget.store.logout(); }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    if (_loading) {
      return FHScaffold(child: Column(children: [
        const FHSkeleton(height: 56, width: 180), const FHSkeleton(height: 230), const FHSkeleton(height: 110), const FHSkeleton(height: 110),
      ]));
    }
    final user = (_me?['user'] as Map?)?.cast<String, dynamic>() ?? s.user ?? {};
    final assessments = (_me?['assessments'] as List? ?? []).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();
    final notes = (_me?['notes'] as List? ?? []).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();
    final latest = assessments.isNotEmpty ? assessments.first : null;
    final name = (user['name']?.toString() ?? '?').split(' ').first;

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
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(S.t('hello'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')),
            Text('$name 👋', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
          ]),
          GestureDetector(onTap: () => s.go(Screen.profile), child: FHAvatar(user['name']?.toString())),
        ]),
        const SizedBox(height: 18),
        if (latest != null)
          FHCard(padding: const EdgeInsets.symmetric(vertical: 20), child: Column(children: [
            const Text('Latest check-in', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
            const SizedBox(height: 10),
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
            FHButton(S.t('start'), onTap: () { s.answers = {}; s.quizStep = 1; s.go(Screen.quiz); }),
          ])),
        if (notes.isNotEmpty)
          FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('From your clinician', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
            for (final n in notes) noteCard(n),
          ])),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.t('history'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
          const SizedBox(height: 8),
          if (assessments.isEmpty) Text(S.t('noCheckins'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')),
          for (final x in assessments)
            Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(fhDate(x['createdAt']), style: const TextStyle(fontSize: 14, color: Color(0xCCFFFFFF), fontFamily: 'Poppins')),
              FHPill('${bandInfo(x['band']?.toString() ?? 'low').label} · ${(((x['probability'] as num?) ?? 0) * 100).round()}%', color: bandInfo(x['band']?.toString() ?? 'low').color),
            ])),
        ])),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.t('careTips'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
          const SizedBox(height: 8),
          Text('• ${S.t('tip1')}\n• ${S.t('tip2')}\n• ${S.t('tip3')}', style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, height: 1.7, fontFamily: 'Poppins')),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            _miniBtn('📔', S.t('openDiary'), () => s.go(Screen.diary)),
            _miniBtn('📚', S.t('openLearn'), () => s.go(Screen.learn)),
            _miniBtn('🏥', S.t('findClinic'), () => s.go(Screen.clinics)),
          ]),
        ])),
      ])),
      Positioned(left: 14, right: 14, bottom: 0,
          child: FHNav(selected: 0, clinician: false, store: s)),
    ]));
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
      GestureDetector(onTap: () => s.go(Screen.patientHome, d: -1), child: Text(S.t('back'), style: const TextStyle(color: kO, fontFamily: 'Poppins'))),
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
  int? _open;

  static const _articles = [
    ('whatIs', 'whatIsD'), ('symptomsT', 'symptomsD'), ('whenSee', 'whenSeeD'), ('managing', 'managingD'),
  ];

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return FHScaffold(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      GestureDetector(onTap: () => s.go(Screen.patientHome, d: -1), child: Text(S.t('back'), style: const TextStyle(color: kO, fontFamily: 'Poppins'))),
      const SizedBox(height: 20),
      Text(S.t('learnTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 16),
      Expanded(child: ListView(children: [
        for (var i = 0; i < _articles.length; i++)
          FHCard(onTap: () => setState(() => _open = _open == i ? null : i), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(S.t(_articles[i].$1), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Colors.white, fontFamily: 'Poppins'))),
              Icon(_open == i ? Icons.expand_less : Icons.expand_more, color: Colors.white54),
            ]),
            if (_open == i) ...[
              const SizedBox(height: 10),
              Text(S.t(_articles[i].$2), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, height: 1.7, fontFamily: 'Poppins')),
            ],
          ])),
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
      GestureDetector(onTap: () => store.go(Screen.patientHome, d: -1), child: Text(S.t('back'), style: const TextStyle(color: kO, fontFamily: 'Poppins'))),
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
