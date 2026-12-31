import 'package:flutter/material.dart';
import 'l10n.dart';
import 'store.dart';
import 'widgets.dart';

/// Everyday wellness check — short questionnaire that flags possible signs of
/// common minor conditions. Rule-based wellness indicators, NOT a diagnosis.
class WellnessScreen extends StatefulWidget {
  final Store store;
  const WellnessScreen({super.key, required this.store});
  @override
  State<WellnessScreen> createState() => _WellnessScreenState();
}

class _WellnessScreenState extends State<WellnessScreen> {
  final Map<String, int?> _a = {};
  bool _done = false;

  // Each condition: label key + the question keys that count toward it.
  static const _conds = <(String, List<String>)>[
    ('uti', ['burningUrine', 'frequentUrine', 'cloudyUrine']),
    ('yeast', ['itching', 'thickDischarge', 'genitalRedness']),
    ('anemia', ['fatigueW', 'dizzinessW', 'paleSkin', 'breathless']),
    ('pcos', ['irregularW', 'excessHair', 'weightGain', 'acneW']),
    ('thyroid', ['weightChange', 'coldIntolerance', 'hairLoss', 'tiredThyroid']),
    ('mood', ['lowMoodW', 'worryW', 'sleepW']),
  ];

  static const _questions = <(String, String, List<String>)>[
    // (key, labelKey, condition keys it feeds)
    ('burningUrine', 'qBurningUrine', ['uti']),
    ('frequentUrine', 'qFrequentUrine', ['uti']),
    ('cloudyUrine', 'qCloudyUrine', ['uti']),
    ('itching', 'qItching', ['yeast']),
    ('thickDischarge', 'qThickDischarge', ['yeast']),
    ('genitalRedness', 'qGenitalRedness', ['yeast']),
    ('fatigueW', 'qFatigueW', ['anemia']),
    ('dizzinessW', 'qDizzinessW', ['anemia']),
    ('paleSkin', 'qPaleSkin', ['anemia']),
    ('breathless', 'qBreathless', ['anemia']),
    ('irregularW', 'qIrregularW', ['pcos']),
    ('excessHair', 'qExcessHair', ['pcos']),
    ('weightGain', 'qWeightGain', ['pcos']),
    ('acneW', 'qAcneW', ['pcos']),
    ('weightChange', 'qWeightChange', ['thyroid']),
    ('coldIntolerance', 'qColdIntolerance', ['thyroid']),
    ('hairLoss', 'qHairLoss', ['thyroid']),
    ('tiredThyroid', 'qTiredThyroid', ['thyroid']),
    ('lowMoodW', 'qLowMoodW', ['mood']),
    ('worryW', 'qWorryW', ['mood']),
    ('sleepW', 'qSleepW', ['mood']),
  ];

  int _score(String cond) {
    final keys = _conds.firstWhere((c) => c.$1 == cond).$2;
    return keys.where((k) => _a[k] == 1).length;
  }

  ({String label, Color color, String note}) _verdict(String cond) {
    final n = _score(cond);
    final total = _conds.firstWhere((c) => c.$1 == cond).$2.length;
    if (n == 0) return (label: S.t('noneFlag'), color: const Color(0xFF3ECF8E), note: S.t('noneFlagD'));
    if (n <= total ~/ 2) return (label: S.t('someSigns'), color: const Color(0xFFFBBF24), note: S.t('someSignsD'));
    return (label: S.t('manySigns'), color: const Color(0xFFF87171), note: S.t('manySignsD'));
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    if (_done) return _results(s);
    final answered = _a.values.where((v) => v != null).length;
    return FHScaffold(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => s.go(Screen.patientHome, d: -1)),
      const SizedBox(height: 20),
      Text(S.t('wellnessTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 6),
      Text(S.t('wellnessSub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, height: 1.55, fontFamily: 'Poppins')),
      const SizedBox(height: 16),
      Expanded(child: ListView(children: [
        FHCard(child: Column(children: [
          for (final q in _questions)
            YesNo(S.t(q.$2), value: _a[q.$1], onPick: (v) => setState(() => _a[q.$1] = v)),
        ])),
        const SizedBox(height: 8),
        Text(S.t('wellnessDisclaimer'), style: const TextStyle(color: Color(0x66FFFFFF), fontSize: 11.5, height: 1.5, fontFamily: 'Poppins')),
      ])),
      const SizedBox(height: 10),
      FHButton(S.t('seeWellnessResult'), loading: false,
          onTap: answered < _questions.length ? null : () => setState(() => _done = true)),
      const SizedBox(height: 20),
    ]));
  }

  Widget _results(Store s) {
    final order = ['uti', 'yeast', 'anemia', 'pcos', 'thyroid', 'mood'];
    final icons = {'uti': '💧', 'yeast': '🌸', 'anemia': '🩸', 'pcos': '⚖️', 'thyroid': '🦋', 'mood': '🧠'};
    return FHScaffold(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => setState(() => _done = false)),
      const SizedBox(height: 20),
      Text(S.t('wellnessResults'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 6),
      Text(S.t('wellnessResultsSub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, height: 1.5, fontFamily: 'Poppins')),
      const SizedBox(height: 16),
      Expanded(child: ListView(children: [
        for (final c in order)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: _condCard(c, icons[c] ?? '•')),
        const SizedBox(height: 8),
        Text(S.t('wellnessDisclaimer'), style: const TextStyle(color: Color(0x66FFFFFF), fontSize: 11.5, height: 1.5, fontFamily: 'Poppins')),
      ])),
      const SizedBox(height: 10),
      FHButton(S.t('retakeCheck'), onTap: () => setState(() { _done = false; _a.clear(); })),
      const SizedBox(height: 20),
    ]));
  }

  Widget _condCard(String cond, String icon) {
    final v = _verdict(cond);
    return FHCard(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(icon, style: const TextStyle(fontSize: 26)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(child: Text(S.t('cond_$cond'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15, color: Colors.white, fontFamily: 'Poppins'))),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), color: v.color.withOpacity(.18), border: Border.all(color: v.color.withOpacity(.5))),
            child: Text(v.label, style: TextStyle(color: v.color, fontSize: 11, fontWeight: FontWeight.w600, fontFamily: 'Poppins'))),
        ]),
        const SizedBox(height: 6),
        Text('${S.t('cond_${cond}D')} — ${v.note}', style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12, height: 1.5, fontFamily: 'Poppins')),
      ])),
    ]));
  }
}
