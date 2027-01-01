import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'l10n.dart';
import 'screens_chat.dart';
import 'store.dart';
import 'widgets.dart';

typedef _Period = ({DateTime start, DateTime end, int days});

String _shortDate(DateTime d) {
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${d.day} ${months[d.month - 1]}';
}

String _dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Color _severityColor(num v) => v >= 7
    ? const Color(0xFFF87171)
    : v >= 4
        ? const Color(0xFFFBBF24)
        : const Color(0xFF3ECF8E);

bool _yes(dynamic v) => v == 1 || v == true || v == '1';

// ---------------------------------------------------------------------------
// Cycle tracker
// ---------------------------------------------------------------------------
class CycleScreen extends StatefulWidget {
  final Store store;
  const CycleScreen({super.key, required this.store});
  @override
  State<CycleScreen> createState() => _CycleScreenState();
}

class _CycleScreenState extends State<CycleScreen> {
  bool _loading = true;
  Map<String, dynamic>? _me;
  List<Map<String, dynamic>> _entries = [];
  late DateTime _calMonth;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _calMonth = DateTime(n.year, n.month);
    _load();
  }

  Future<void> _load() async {
    try {
      final me = await widget.store.me();
      List<Map<String, dynamic>> entries = [];
      try {
        entries = await widget.store.diary(days: 180);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _me = me;
        _entries = entries;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  List<_Period> _periods() {
    final dates = <DateTime>[];
    for (final e in _entries) {
      final b = e['bleeding']?.toString() ?? '';
      if (b.isEmpty || b == 'none') continue;
      final d = DateTime.tryParse('${e['date']}');
      if (d != null) dates.add(DateTime(d.year, d.month, d.day));
    }
    dates.sort();
    final out = <_Period>[];
    DateTime? start;
    DateTime? prev;
    for (final d in dates) {
      if (start == null) {
        start = d;
        prev = d;
        continue;
      }
      final p = prev!;
      if (d.difference(p).inDays <= 2) {
        prev = d;
      } else {
        out.add((start: start, end: p, days: p.difference(start).inDays + 1));
        start = d;
        prev = d;
      }
    }
    if (start != null && prev != null) {
      out.add((start: start, end: prev, days: prev.difference(start).inDays + 1));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    if (_loading) {
      return FHScaffold(child: Column(children: [
        FHBack(onTap: () => s.backOr(Screen.patientHome)),
        const SizedBox(height: 10),
        const FHSkeleton(height: 56, width: 190),
        const FHSkeleton(height: 260),
        const FHSkeleton(height: 120),
      ]));
    }

    final assessments = (_me?['assessments'] as List? ?? [])
        .cast<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    final answers = assessments.isNotEmpty
        ? ((assessments.first['answers'] as Map?)?.cast<String, dynamic>() ?? {})
        : (s.lastAnswers ?? {});
    final cycleLength = ((double.tryParse('${answers['Cycle_Length_Days']}') ?? 28).round()).clamp(18, 60);
    final periods = _periods();
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final last = periods.isNotEmpty ? periods.last : null;
    final next = last?.start.add(Duration(days: cycleLength));
    final daysUntil = next != null
        ? DateTime(next.year, next.month, next.day).difference(todayOnly).inDays
        : null;
    final cycleDay = last != null
        ? ((todayOnly.difference(DateTime(last.start.year, last.start.month, last.start.day)).inDays) % cycleLength) + 1
        : null;

    final ovulation = (cycleLength - 14).clamp(8, cycleLength - 6);
    final fertileStart = (ovulation - 5).clamp(1, cycleLength);
    final fertileEnd = (ovulation + 1).clamp(1, cycleLength);

    var phase = S.t('cycleFollicular');
    var phaseColor = kO;
    if (cycleDay != null) {
      if (cycleDay <= 5) {
        phase = S.t('cycleMenstrual');
        phaseColor = const Color(0xFFF87171);
      } else if (cycleDay < fertileStart) {
        phase = S.t('cycleFollicular');
        phaseColor = kO;
      } else if (cycleDay <= fertileEnd) {
        phase = S.t('cycleOvulation');
        phaseColor = const Color(0xFFFBBF24);
      } else {
        phase = S.t('cycleLuteal');
        phaseColor = const Color(0xFFA78BFA);
      }
    }

    DateTime? fertileFrom;
    DateTime? fertileTo;
    if (last != null) {
      var base = last.start;
      var fs = base.add(Duration(days: fertileStart - 1));
      var fe = base.add(Duration(days: fertileEnd - 1));
      if (todayOnly.isAfter(fe)) {
        base = base.add(Duration(days: cycleLength));
        fs = base.add(Duration(days: fertileStart - 1));
        fe = base.add(Duration(days: fertileEnd - 1));
      }
      fertileFrom = fs;
      fertileTo = fe;
    }

    return FHScaffold(child: Stack(children: [
      SingleChildScrollView(padding: const EdgeInsets.only(bottom: 110), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FHBack(onTap: () => s.backOr(Screen.patientHome)),
        const SizedBox(height: 4),
        Text(S.t('cycleToday'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
        const SizedBox(height: 4),
        Text(S.t('basedOnDiary'), style: const TextStyle(color: kInk2, fontSize: 13, fontFamily: 'Poppins')),
        const SizedBox(height: 16),
        FHCard(child: Column(children: [
          if (cycleDay != null)
            FHProgressRing(
              value: cycleDay / cycleLength,
              top: '${S.t('cycleDay')} $cycleDay',
              bottom: S.t('ofCycle', {'n': '$cycleLength'}),
              color: phaseColor,
            )
          else
            FHProgressRing(
              value: 0,
              top: '—',
              bottom: S.t('cycleLengthLbl'),
              color: phaseColor,
            ),
          const SizedBox(height: 10),
          FHPill(phase, color: phaseColor),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: _metric(S.t('cycleLengthLbl'), S.t('cycleLengthDays', {'n': '$cycleLength'}), '🔁', kO)),
            const SizedBox(width: 10),
            Expanded(
              child: _metric(
                S.t('nextPeriod'),
                daysUntil == null
                    ? '—'
                    : daysUntil > 0
                        ? S.t('nextPeriodIn', {'n': '$daysUntil'})
                        : daysUntil == 0
                            ? S.t('periodToday')
                            : S.t('periodLate', {'n': '${-daysUntil}'}),
                '📅',
                kR,
              ),
            ),
          ]),
        ])),
        FHSectionTitle(S.t('cycleCalendar')),
        FHCard(child: _CycleCalendar(
          month: _calMonth,
          lastStart: last?.start,
          cycleLength: cycleLength,
          fertileStart: fertileStart,
          fertileEnd: fertileEnd,
          ovulation: ovulation,
          bleedingDays: {
            for (final e in _entries)
              if (['light', 'medium', 'heavy', 'spotting'].contains('${e['bleeding']}')) '${e['date']}',
          },
          today: todayOnly,
          onMonth: (d) => setState(() => _calMonth = DateTime(_calMonth.year, _calMonth.month + d)),
        )),
        FHSectionTitle(S.t('cyclePrediction')),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('🌱', style: TextStyle(fontSize: 26)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(S.t('fertileWindow'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: kInk, fontFamily: 'Poppins')),
              Text(
                fertileFrom == null ? S.t('noPeriods') : S.t('fertileWindowRange', {'a': _shortDate(fertileFrom), 'b': _shortDate(fertileTo!)}),
                style: const TextStyle(color: kInk2, fontSize: 12.5, fontFamily: 'Poppins'),
              ),
            ])),
          ]),
          const SizedBox(height: 10),
          Text(S.t('basedOnDiary'), style: const TextStyle(color: kInk3, fontSize: 11.5, height: 1.5, fontFamily: 'Poppins')),
        ])),
        FHSectionTitle(S.t('recentPeriods')),
        if (periods.isEmpty)
          FHCard(child: Column(children: [
            const Text('🌙', style: TextStyle(fontSize: 38)),
            const SizedBox(height: 8),
            Text(S.t('noPeriods'), style: const TextStyle(fontWeight: FontWeight.w600, color: kInk, fontFamily: 'Poppins')),
            const SizedBox(height: 4),
            Text(S.t('logPeriodD'), textAlign: TextAlign.center, style: const TextStyle(color: kInk2, fontSize: 12.5, fontFamily: 'Poppins')),
            const SizedBox(height: 12),
            FHButton(S.t('logPeriod'), onTap: () => s.go(Screen.diary)),
          ]))
        else
          FHCard(child: Column(children: [
            for (final p in periods.reversed.take(4))
              Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('${fhDate(p.start)} – ${fhDate(p.end)}', style: const TextStyle(fontSize: 13, color: kInk, fontFamily: 'Poppins')),
                FHPill('${p.days} ${S.t('days')}', color: kO),
              ])),
          ])),
        const SizedBox(height: 6),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.t('cycleTips'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: kInk, fontFamily: 'Poppins')),
          const SizedBox(height: 8),
          Text('• ${S.t('cycleTip1')}\n• ${S.t('cycleTip2')}\n• ${S.t('cycleTip3')}',
              style: const TextStyle(color: kInk2, fontSize: 13.5, height: 1.7, fontFamily: 'Poppins')),
          const SizedBox(height: 12),
          FHButton(S.t('logTodayEntry'), onTap: () => s.go(Screen.diary)),
        ])),
      ])),
      Positioned(left: 14, right: 14, bottom: 0, child: FHNav(selected: 1, clinician: false, store: s)),
    ]));
  }

  Widget _metric(String label, String value, String emoji, Color color) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x1A3B2334))),
        child: Column(children: [
          Text(emoji, style: const TextStyle(fontSize: 18)),
          const SizedBox(height: 4),
          Text(value, textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: color, fontFamily: 'Poppins')),
          const SizedBox(height: 1),
          Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: kInk3, fontFamily: 'Poppins')),
        ]),
      );
}

/// Month grid calendar — predicted cycle phases (period / follicular /
/// fertile / ovulation / luteal) plus actually-logged bleeding days.
class _CycleCalendar extends StatelessWidget {
  final DateTime month, today;
  final DateTime? lastStart;
  final int cycleLength, fertileStart, fertileEnd, ovulation;
  final Set<String> bleedingDays;
  final void Function(int delta) onMonth;
  const _CycleCalendar({required this.month, required this.today, required this.lastStart,
      required this.cycleLength, required this.fertileStart, required this.fertileEnd,
      required this.ovulation, required this.bleedingDays, required this.onMonth});

  int? _cycleDay(DateTime d) {
    final b = lastStart;
    if (b == null) return null;
    final base = DateTime(b.year, b.month, b.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = day.difference(base).inDays;
    return ((diff % cycleLength) + cycleLength) % cycleLength + 1;
  }

  String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final lead = first.weekday - 1; // Monday-first grid
    const dows = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

    Widget cell(DateTime? d, {bool blank = false}) {
      if (blank || d == null) return const SizedBox.shrink();
      final cd = _cycleDay(d);
      final logged = bleedingDays.contains(_key(d));
      final isToday = d == today;
      final isOvulation = cd == ovulation;
      Color? bg;
      if (logged) {
        bg = const Color(0xFFE87FB0);
      } else if (cd != null) {
        if (cd <= 5) bg = kR.withOpacity(.22);
        else if (isOvulation) bg = const Color(0xFFFBBF24).withOpacity(.6);
        else if (cd >= fertileStart && cd <= fertileEnd) bg = const Color(0xFFFBBF24).withOpacity(.30);
        else if (cd < fertileStart) bg = kO.withOpacity(.18);
        else bg = const Color(0xFFA78BFA).withOpacity(.20);
      }
      return Container(
        margin: const EdgeInsets.all(2.5),
        decoration: BoxDecoration(
          color: bg ?? Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: isToday ? kO : Colors.transparent, width: isToday ? 1.8 : 1),
        ),
        child: Center(child: Text('${d.day}', style: TextStyle(
          fontSize: 12, fontFamily: 'Poppins',
          fontWeight: isToday || isOvulation || logged ? FontWeight.w700 : FontWeight.w400,
          color: logged ? Colors.white : isOvulation ? pillInk(const Color(0xFFB45309)) : kInk))),
      );
    }

    return Column(children: [
      Row(children: [
        IconButton(icon: const Icon(Icons.chevron_left, color: kInk2), onPressed: () => onMonth(-1), visualDensity: VisualDensity.compact),
        Expanded(child: Text(DateFormat.yMMMM(S.loc).format(month), textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: kInk, fontFamily: 'Poppins'))),
        IconButton(icon: const Icon(Icons.chevron_right, color: kInk2), onPressed: () => onMonth(1), visualDensity: VisualDensity.compact),
      ]),
      Row(children: [for (final d in dows) Expanded(child: Center(child: Text(d, style: const TextStyle(fontSize: 10, color: kInk3, fontFamily: 'Poppins'))))]),
      const SizedBox(height: 4),
      GridView.count(
        crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.05,
        children: [
          for (var i = 0; i < lead; i++) cell(null, blank: true),
          for (var d = 1; d <= daysInMonth; d++) cell(DateTime(month.year, month.month, d)),
        ],
      ),
      const SizedBox(height: 10),
      Wrap(spacing: 10, runSpacing: 6, alignment: WrapAlignment.center, children: [
        _legend(kR.withOpacity(.5), S.t('calPeriod')),
        _legend(kO.withOpacity(.4), S.t('calFollicular')),
        _legend(const Color(0xFFFBBF24).withOpacity(.55), S.t('calFertile')),
        _legend(const Color(0xFFFBBF24), S.t('calOvulation')),
        _legend(const Color(0xFFA78BFA).withOpacity(.45), S.t('calLuteal')),
        _legend(const Color(0xFFE87FB0), S.t('calLogged')),
      ]),
    ]);
  }

  Widget _legend(Color c, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
    const SizedBox(width: 4),
    Text(label, style: const TextStyle(fontSize: 10, color: kInk2, fontFamily: 'Poppins')),
  ]);
}

// ---------------------------------------------------------------------------
// Insights / trends
// ---------------------------------------------------------------------------
class InsightsScreen extends StatefulWidget {
  final Store store;
  const InsightsScreen({super.key, required this.store});
  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  bool _loading = true;
  Map<String, dynamic>? _me;
  List<Map<String, dynamic>> _entries = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final me = await widget.store.me();
      List<Map<String, dynamic>> entries = [];
      try {
        entries = await widget.store.diary(days: 90);
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _me = me;
        _entries = entries;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    if (_loading) {
      return FHScaffold(child: Column(children: [
        FHBack(onTap: () => s.backOr(Screen.patientHome)),
        const SizedBox(height: 10),
        const FHSkeleton(height: 56, width: 210),
        const FHSkeleton(height: 150),
        const FHSkeleton(height: 150),
        const FHSkeleton(height: 180),
      ]));
    }

    final assessments = (_me?['assessments'] as List? ?? [])
        .cast<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();
    final latest = assessments.isNotEmpty ? assessments.first : null;
    final answers = latest != null ? ((latest['answers'] as Map?)?.cast<String, dynamic>() ?? {}) : (s.lastAnswers ?? {});
    final drivers = (latest?['drivers'] as List? ?? []).map((e) => '$e').toList();
    final chrono = assessments.reversed.toList();
    final riskValues = chrono.map((a) => ((a['probability'] as num?)?.toDouble() ?? 0) * 100).toList();

    final now = DateTime.now();
    final weekStart = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
    final last7 = List.generate(7, (i) => weekStart.add(Duration(days: i)));
    final painByDay = <String, double?>{for (final d in last7) _dayKey(d): null};
    for (final e in _entries) {
      final d = DateTime.tryParse('${e['date']}');
      if (d != null && painByDay.containsKey(_dayKey(d))) {
        painByDay[_dayKey(d)] = (e['pain'] as num?)?.toDouble();
      }
    }
    final weekEntries = _entries.where((e) {
      final d = DateTime.tryParse('${e['date']}');
      return d != null && !d.isBefore(weekStart);
    }).toList();
    final painValues = weekEntries.map((e) => (e['pain'] as num?)?.toDouble()).whereType<double>().toList();
    final avgPain = painValues.isEmpty ? 0.0 : painValues.reduce((a, b) => a + b) / painValues.length;
    final bleedDays = weekEntries.where((e) => ['light', 'medium', 'heavy', 'spotting'].contains('${e['bleeding']}')).length;
    final painTrend = _entries
        .where((e) => e['pain'] != null)
        .map((e) => (e['pain'] as num).toDouble())
        .toList()
        .reversed
        .toList();

    final periodPain = (answers['Dysmenorrhea_Severity'] as num?)?.toDouble();
    final pelvicPain = (answers['Chronic_Pelvic_Pain_Severity'] as num?)?.toDouble();
    final hasSymptoms = periodPain != null ||
        pelvicPain != null ||
        answers['Fatigue'] != null ||
        answers['Bloating_Nausea'] != null ||
        answers['Heavy_Menstrual_Bleeding'] != null ||
        answers['Menstrual_Irregularity'] != null ||
        answers['Dyspareunia'] != null ||
        answers['Painful_Bowel_Movements'] != null ||
        answers['Painful_Urination_Cyclic'] != null;

    final nothing = assessments.isEmpty && _entries.isEmpty;

    return FHScaffold(child: Stack(children: [
      SingleChildScrollView(padding: const EdgeInsets.only(bottom: 110), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FHBack(onTap: () => s.backOr(Screen.patientHome)),
        const SizedBox(height: 4),
        Text(S.t('insightsTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
        const SizedBox(height: 4),
        Text(S.t('insightsSub'), style: const TextStyle(color: kInk2, fontSize: 13, fontFamily: 'Poppins')),
        const SizedBox(height: 16),
        if (nothing)
          FHCard(child: Column(children: [
            const Text('📈', style: TextStyle(fontSize: 42)),
            const SizedBox(height: 8),
            Text(S.t('noInsights'), style: const TextStyle(fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
            const SizedBox(height: 4),
            Text(S.t('noInsightsD'), textAlign: TextAlign.center, style: const TextStyle(color: kInk2, fontSize: 12.5, fontFamily: 'Poppins')),
            const SizedBox(height: 14),
            FHButton(S.t('checkin'), onTap: s.startCheckin),
          ]))
        else ...[
          if (latest != null) ...[
            FHSectionTitle(S.t('riskScore')),
            FHCard(padding: const EdgeInsets.symmetric(vertical: 18), child: Column(children: [
              RingGauge(((latest['probability'] as num?) ?? 0).toDouble(), latest['band']?.toString() ?? 'low'),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                FHPill('${bandInfo(latest['band']?.toString() ?? 'low').label} · ${fhDate(latest['createdAt'])}', color: bandInfo(latest['band']?.toString() ?? 'low').color),
              ]),
            ])),
            GestureDetector(
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(store: s, ai: true))),
              child: Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [kR.withOpacity(.24), kO.withOpacity(.12)]),
                  border: Border.all(color: kR.withOpacity(.4))),
                child: Row(children: [
                  Container(width: 44, height: 44, decoration: BoxDecoration(shape: BoxShape.circle, color: kInk.withOpacity(.12), border: Border.all(color: kInk.withOpacity(.25))),
                      child: const Center(child: Text('✨', style: TextStyle(fontSize: 20)))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(S.t('assistantName'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: kInk, fontFamily: 'Poppins')),
                    Text(S.t('assistantSub'), style: const TextStyle(color: kInk2, fontSize: 11.5, fontFamily: 'Poppins')),
                  ])),
                  const Icon(Icons.chevron_right, color: kInk3),
                ]),
              ),
            ),
          ],
          FHSectionTitle(S.t('weeklySummary'), action: S.t('weekSummarySub')),
          Row(children: [
            Expanded(child: FHStatTile(label: S.t('avgPain'), value: painValues.isEmpty ? '—' : avgPain.toStringAsFixed(1), emoji: '🔥', color: _severityColor(avgPain))),
            const SizedBox(width: 8),
            Expanded(child: FHStatTile(label: S.t('entriesLogged'), value: '${weekEntries.length}', emoji: '📔')),
            const SizedBox(width: 8),
            Expanded(child: FHStatTile(label: S.t('bleedingDays'), value: '$bleedDays', emoji: '🩸')),
          ]),
          FHSectionTitle(S.t('riskTrend'), action: S.t('riskTrendSub')),
          FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (riskValues.length >= 2) ...[
              FHSparkline(riskValues, color: kR, height: 78),
              const SizedBox(height: 8),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('${riskValues.first.round()}%', style: const TextStyle(fontSize: 11, color: kInk3, fontFamily: 'Poppins')),
                Text('${riskValues.last.round()}%', style: const TextStyle(fontSize: 11, color: kO, fontWeight: FontWeight.w600, fontFamily: 'Poppins')),
              ]),
            ] else
              Text(S.t('notEnoughData'), style: const TextStyle(color: kInk2, fontSize: 13, fontFamily: 'Poppins')),
            if (latest != null) ...[
              const SizedBox(height: 10),
              Row(children: [
                FHPill('${S.t('latest')} · ${fhDate(latest['createdAt'])}', color: kO),
                const SizedBox(width: 6),
                FHPill('${(((latest['probability'] as num?) ?? 0) * 100).round()}%', color: bandInfo(latest['band']?.toString() ?? 'low').color),
              ]),
            ],
          ])),
          FHSectionTitle(S.t('painTrend'), action: S.t('painTrendSub')),
          FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FHWeekStrip(painByDay: painByDay, days: last7),
            if (painTrend.length >= 2) ...[
              const SizedBox(height: 12),
              FHSparkline(painTrend, color: kO, height: 46),
            ] else
              Padding(padding: const EdgeInsets.only(top: 10), child: Text(S.t('notEnoughData'), style: const TextStyle(color: kInk2, fontSize: 12.5, fontFamily: 'Poppins'))),
          ])),
          if (hasSymptoms) ...[
            FHSectionTitle(S.t('symptomPatterns')),
            FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (periodPain != null)
                FHSeverityBar(label: S.t('periodPain'), value: periodPain / 10, color: _severityColor(periodPain), trailing: '${periodPain.round()}/10'),
              if (pelvicPain != null)
                FHSeverityBar(label: S.t('pelvicPain'), value: pelvicPain / 10, color: _severityColor(pelvicPain), trailing: '${pelvicPain.round()}/10'),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (answers['Fatigue'] != null) _yn('Fatigue', S.t('fatigueQ'), answers['Fatigue']),
                if (answers['Bloating_Nausea'] != null) _yn('Bloating', S.t('bloatingQ'), answers['Bloating_Nausea']),
                if (answers['Heavy_Menstrual_Bleeding'] != null) _yn('Heavy', S.t('heavyBleeding'), answers['Heavy_Menstrual_Bleeding']),
                if (answers['Menstrual_Irregularity'] != null) _yn('Irregular', S.t('irregular'), answers['Menstrual_Irregularity']),
                if (answers['Dyspareunia'] != null) _yn('Sex', S.t('painDuringSex'), answers['Dyspareunia']),
                if (answers['Painful_Bowel_Movements'] != null) _yn('Bowel', S.t('painfulBowel'), answers['Painful_Bowel_Movements']),
                if (answers['Painful_Urination_Cyclic'] != null) _yn('Urine', S.t('painfulUrination'), answers['Painful_Urination_Cyclic']),
                if (answers['Leg_Back_Pain'] != null) _yn('Leg/back', S.t('legBackPain'), answers['Leg_Back_Pain']),
                if (answers['Known_Cyst_History'] != null) _yn('Cysts', S.t('cystHistory'), answers['Known_Cyst_History']),
              ]),
            ])),
          ],
          if (drivers.isNotEmpty) ...[
            FHSectionTitle(S.t('topDrivers')),
            FHCard(child: FHChips(drivers)),
          ],
          if (assessments.isNotEmpty) ...[
            FHSectionTitle(S.t('recentCheckins'), action: S.t('viewAll')),
            FHCard(child: Column(children: [
              for (final a in assessments.take(5))
                Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(fhDate(a['createdAt']), style: const TextStyle(fontSize: 13, color: kInk, fontFamily: 'Poppins')),
                  FHPill('${bandInfo(a['band']?.toString() ?? 'low').label} · ${(((a['probability'] as num?) ?? 0) * 100).round()}%', color: bandInfo(a['band']?.toString() ?? 'low').color),
                ])),
            ])),
          ],
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: FHButton(S.t('logSymptoms'), bg: kInk, onTap: () => s.go(Screen.diary))),
            const SizedBox(width: 10),
            Expanded(child: FHButton(S.t('checkin'), onTap: s.startCheckin)),
          ]),
        ],
      ])),
      Positioned(left: 14, right: 14, bottom: 0, child: FHNav(selected: 3, clinician: false, store: s)),
    ]));
  }

  Widget _yn(String key, String label, dynamic value) {
    final on = _yes(value);
    return FHPill('$key: ${on ? S.t('yesLbl') : S.t('noLbl')}', color: on ? const Color(0xFFFBBF24) : const Color(0xFF3ECF8E));
  }
}

// ---------------------------------------------------------------------------
// Support & resources
// ---------------------------------------------------------------------------
class ResourcesScreen extends StatelessWidget {
  final Store store;
  const ResourcesScreen({super.key, required this.store});

  Future<void> _copyInvite() async {
    await Clipboard.setData(ClipboardData(text: S.t('inviteMessage')));
    Store.toastController.add(S.t('inviteCopied'));
  }

  @override
  Widget build(BuildContext context) {
    return FHScaffold(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => store.backOr(Screen.patientHome)),
      const SizedBox(height: 4),
      Text(S.t('resourcesTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
      const SizedBox(height: 4),
      Text(S.t('resourcesSub'), style: const TextStyle(color: kInk2, fontSize: 13, fontFamily: 'Poppins')),
      const SizedBox(height: 16),
      FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text('🚨', style: TextStyle(fontSize: 24)),
          const SizedBox(width: 8),
          Text(S.t('urgentHelp'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Color(0xFFF87171), fontFamily: 'Poppins')),
        ]),
        const SizedBox(height: 8),
        Text(S.t('urgentHelpD'), style: const TextStyle(color: kInk2, fontSize: 13, height: 1.6, fontFamily: 'Poppins')),
        const SizedBox(height: 8),
        Text('• ${S.t('urgent1')}\n• ${S.t('urgent2')}\n• ${S.t('urgent3')}\n• ${S.t('urgent4')}',
            style: const TextStyle(color: kInk, fontSize: 13, height: 1.7, fontFamily: 'Poppins')),
      ])),
      FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(S.t('supportTitle'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: kInk, fontFamily: 'Poppins')),
        const SizedBox(height: 8),
        Text('• ${S.t('support1')}\n• ${S.t('support2')}\n• ${S.t('support3')}',
            style: const TextStyle(color: kInk2, fontSize: 13, height: 1.7, fontFamily: 'Poppins')),
      ])),
      FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(S.t('appointmentPrep'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: kInk, fontFamily: 'Poppins')),
        const SizedBox(height: 6),
        Text(S.t('appointmentPrepD'), style: const TextStyle(color: kInk2, fontSize: 12.5, fontFamily: 'Poppins')),
        const SizedBox(height: 8),
        Text('1. ${S.t('question1')}\n2. ${S.t('question2')}\n3. ${S.t('question3')}\n4. ${S.t('question4')}',
            style: const TextStyle(color: kInk, fontSize: 13, height: 1.7, fontFamily: 'Poppins')),
      ])),
      FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(S.t('selfCare'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: kInk, fontFamily: 'Poppins')),
        const SizedBox(height: 8),
        Text('• ${S.t('selfCare1')}\n• ${S.t('selfCare2')}\n• ${S.t('selfCare3')}\n• ${S.t('selfCare4')}\n• ${S.t('selfCare5')}',
            style: const TextStyle(color: kInk2, fontSize: 13, height: 1.7, fontFamily: 'Poppins')),
      ])),
      FHButton(S.t('copyInvite'), bg: kInk, onTap: _copyInvite),
      const SizedBox(height: 30),
    ])));
  }


}

// ---------------------------------------------------------------------------
// About
// ---------------------------------------------------------------------------
class AboutScreen extends StatelessWidget {
  final Store store;
  const AboutScreen({super.key, required this.store});
  @override
  Widget build(BuildContext context) {
    return FHScaffold(child: SingleChildScrollView(child: Column(children: [
      Align(alignment: Alignment.topLeft, child: FHBack(onTap: () => store.backOr(Screen.patientHome))),
      const SizedBox(height: 8),
      const FHLogo(width: 76),
      const SizedBox(height: 12),
      Text(S.t('appName'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: kInk, fontFamily: 'Poppins')),
      const SizedBox(height: 4),
      Text(S.t('tagline'), textAlign: TextAlign.center, style: const TextStyle(color: kInk2, fontSize: 13.5, fontFamily: 'Poppins')),
      const SizedBox(height: 6),
      FHPill(S.t('version', {'v': '1.0.0'})),
      const SizedBox(height: 20),
      FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(S.t('aboutWhat'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: kInk, fontFamily: 'Poppins')),
        const SizedBox(height: 8),
        Text(S.t('aboutWhatD'), style: const TextStyle(color: kInk2, fontSize: 13.5, height: 1.7, fontFamily: 'Poppins')),
      ])),
      FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(S.t('aboutHow'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: kInk, fontFamily: 'Poppins')),
        const SizedBox(height: 12),
        _step('1', S.t('aboutStep1'), S.t('aboutStep1D'), kO),
        _step('2', S.t('aboutStep2'), S.t('aboutStep2D'), kR),
        _step('3', S.t('aboutStep3'), S.t('aboutStep3D'), const Color(0xFFA78BFA)),
      ])),
      FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(S.t('aboutPrivacy'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: kInk, fontFamily: 'Poppins')),
        const SizedBox(height: 8),
        Text(S.t('aboutPrivacyD'), style: const TextStyle(color: kInk2, fontSize: 13.5, height: 1.7, fontFamily: 'Poppins')),
      ])),
      FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(S.t('aboutDisclaimer'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Color(0xFFFBBF24), fontFamily: 'Poppins')),
        const SizedBox(height: 8),
        Text(S.t('aboutDisclaimerD'), style: const TextStyle(color: kInk2, fontSize: 13.5, height: 1.7, fontFamily: 'Poppins')),
      ])),
      const SizedBox(height: 4),
      Text(S.t('aboutCredits'), textAlign: TextAlign.center, style: const TextStyle(color: kInk3, fontSize: 12, fontFamily: 'Poppins')),
      const SizedBox(height: 30),
    ])));
  }

  Widget _step(String n, String title, String desc, Color color) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 30, height: 30, decoration: BoxDecoration(shape: BoxShape.circle, color: color.withOpacity(.2)),
              child: Center(child: Text(n, style: TextStyle(fontWeight: FontWeight.w700, color: color, fontFamily: 'Poppins')))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: kInk, fontFamily: 'Poppins')),
            const SizedBox(height: 2),
            Text(desc, style: const TextStyle(color: kInk2, fontSize: 12.5, height: 1.5, fontFamily: 'Poppins')),
          ])),
        ]),
      );
}
