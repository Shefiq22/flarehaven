import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'l10n.dart';
import 'screens_chat.dart';
import 'store.dart';
import 'voice.dart';
import 'widgets.dart';

/// Clinician dashboard — stats grid, risk distribution, model/diagnosis card, needs attention.
class ClinicianHomeScreen extends StatefulWidget {
  final Store store;
  const ClinicianHomeScreen({super.key, required this.store});
  @override
  State<ClinicianHomeScreen> createState() => _ClinicianHomeScreenState();
}

class _ClinicianHomeScreenState extends State<ClinicianHomeScreen> {
  Map<String, dynamic>? _ov;
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final r = await widget.store.clinicianOverview();
      if (mounted) setState(() { _ov = r; _loading = false; });
    } catch (_) {
      if (mounted) { setState(() => _loading = false); widget.store.logout(); }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    if (_loading) {
      return FHScaffold(child: Column(children: [
        const FHSkeleton(height: 56, width: 200), const FHSkeleton(height: 150), const FHSkeleton(height: 130), const FHSkeleton(height: 200),
      ]));
    }
    final stats = (_ov?['stats'] as Map?)?.cast<String, dynamic>() ?? {};
    final patients = (_ov?['patients'] as List? ?? []).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();
    final total = (stats['total'] as num?)?.toDouble() ?? 0;
    final high = (stats['high'] as num?)?.toDouble() ?? 0;
    final mod = (stats['moderate'] as num?)?.toDouble() ?? 0;
    final low = (stats['low'] as num?)?.toDouble() ?? 0;
    final model = (stats['model'] as Map?)?.cast<String, dynamic>() ?? {};
    final hiList = patients.where((p) => p['band'] == 'high').take(5).toList();
    final awaiting = stats['awaiting'] ?? 0, labelled = stats['labelled'] ?? 0;
    final src = model['source']?.toString() ?? '';
    final isSynth = RegExp('synthetic', caseSensitive: false).hasMatch(src);
    final user = s.user ?? {};

    Widget statCard(String label, num value, Color color) => Expanded(child: FHCard(padding: const EdgeInsets.symmetric(vertical: 16), child: Column(children: [
      TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()), duration: const Duration(milliseconds: 900),
        builder: (_, v, __) => Text('${v.round()}', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: color, fontFamily: 'Poppins'))),
      const SizedBox(height: 2),
      Text(label, style: const TextStyle(fontSize: 11, color: Color(0xB3FFFFFF), fontFamily: 'Poppins')),
    ])));

    return FHScaffold(child: Stack(children: [
      SingleChildScrollView(padding: const EdgeInsets.only(bottom: 110), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(S.t('welcomeBackC'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')),
            Text('${S.t('dr')}${(user['name']?.toString() ?? '').split(' ').last}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
          ]),
          Row(children: [
            VoiceButton(store: s),
            const SizedBox(width: 4),
            GestureDetector(onTap: () => s.go(Screen.profile), child: FHAvatar(user['name']?.toString())),
          ]),
        ]),
        const SizedBox(height: 14),
        GestureDetector(
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MessagesScreen(store: s))),
          child: Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
              color: const Color(0x1FFFFFFF), border: Border.all(color: const Color(0x1AFFFFFF))),
            child: Row(children: [
              const Text('💬', style: TextStyle(fontSize: 24)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(S.t('messagesTitle'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
                Text(S.t('messageClinicianSub'), style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 11.5, fontFamily: 'Poppins')),
              ])),
              const Icon(Icons.chevron_right, color: Color(0x80FFFFFF), size: 18),
            ]),
          ),
        ),
        const SizedBox(height: 4),
        Row(children: [
          statCard(S.t('patientsLbl'), (stats['total'] as num?) ?? 0, Colors.white),
          const SizedBox(width: 12),
          statCard(S.t('higherRiskLbl'), high, const Color(0xFFF87171)),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          statCard(S.t('moderateLbl'), mod, const Color(0xFFFBBF24)),
          const SizedBox(width: 12),
          statCard(S.t('lowerLbl'), low, const Color(0xFF3ECF8E)),
        ]),
        const SizedBox(height: 6),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.t('riskDist'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
          const SizedBox(height: 12),
          ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox(height: 12, child: Row(children: [
            _seg(high / (total == 0 ? 1 : total), const Color(0xFFF87171)),
            _seg(mod / (total == 0 ? 1 : total), const Color(0xFFFBBF24)),
            _seg(low / (total == 0 ? 1 : total), const Color(0xFF3ECF8E)),
          ]))),
          const SizedBox(height: 8),
          Text(S.t('distSub'), style: const TextStyle(fontSize: 11, color: Color(0xB3FFFFFF), fontFamily: 'Poppins')),
        ])),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.t('dxModel'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
          const SizedBox(height: 6),
          Text(S.t('awaitingDx', {'a': '$awaiting', 'l': '$labelled'}), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
          const SizedBox(height: 10),
          ClipRRect(borderRadius: BorderRadius.circular(12), child: Container(height: 12,
              decoration: const BoxDecoration(gradient: LinearGradient(colors: [kR, kO])),
              child: FractionallySizedBox(widthFactor: (labelled / 300).clamp(0, 1), alignment: Alignment.centerLeft,
                  child: Container(color: const Color(0x33FFFFFF))))),
          const SizedBox(height: 8),
          Text('${S.t('modelLbl')} ${model['version'] ?? 'n/a'} · ${S.t('auroc')} ${model['auroc'] ?? 'n/a'} · ${isSynth ? S.t('trainedSim') : S.t('trainedReal')}',
              style: const TextStyle(fontSize: 11, color: Color(0xB3FFFFFF), fontFamily: 'Poppins')),
          const SizedBox(height: 12),
          FHButton(S.t('exportCsv'), onTap: () async {
            try {
              final bytes = await s.exportCsv();
              final dir = await getTemporaryDirectory();
              final f = File('${dir.path}/flarehaven_labelled.csv');
              await f.writeAsBytes(bytes);
              await Share.shareXFiles([XFile(f.path)], text: 'FlareHaven labelled export');
              Store.toastController.add(S.t('exportReady'));
            } catch (_) {
              Store.toastController.add(S.t('exportFailed'));
            }
          }),
        ])),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.t('needsAttention'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
          const SizedBox(height: 6),
          if (hiList.isEmpty) Text(S.t('noHighRisk'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
          for (final p in hiList) _prow(p),
        ])),
      ])),
      Positioned(left: 14, right: 14, bottom: 0,
          child: FHNav(selected: 0, clinician: true, store: s)),
    ]));
  }

  Widget _seg(double frac, Color c) => Expanded(flex: (frac * 1000).round().clamp(1, 1000),
      child: Container(color: frac > 0 ? c : Colors.transparent));

  Widget _prow(Map<String, dynamic> p) => GestureDetector(
    onTap: () { widget.store.detailId = '${p['id']}'; widget.store.go(Screen.patientDetail); },
    child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [
      FHAvatar(p['name']?.toString(), size: 40),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
        Text('${S.t('checkins', {'n': '${p['checkins'] ?? 0}'})}${p['date'] != null ? ' · ${fhDate(p['date'])}' : ''}',
            style: const TextStyle(fontSize: 11, color: Color(0x99FFFFFF), fontFamily: 'Poppins')),
      ])),
      if (p['dx'] != null) Padding(padding: const EdgeInsets.only(right: 6),
          child: FHPill(p['dx'] == 'confirmed' ? S.t('dxDone') : p['dx'] == 'ruled_out' ? S.t('dxCleared') : S.t('dxPending'))),
      if (p['band'] != null)
        FHPill('${(((p['probability'] as num?) ?? 0) * 100).round()}%', color: bandInfo(p['band'].toString()).color)
      else
        const FHPill('No data'),
    ])),
  );

}

/// Patients list — search + risk filter.
class PatientsScreen extends StatefulWidget {
  final Store store;
  const PatientsScreen({super.key, required this.store});
  @override
  State<PatientsScreen> createState() => _PatientsScreenState();
}

class _PatientsScreenState extends State<PatientsScreen> {
  List<Map<String, dynamic>> _patients = [];
  bool _loading = true;
  String _q = '', _filter = '';

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final r = await widget.store.clinicianOverview();
      if (mounted) setState(() {
        _patients = (r['patients'] as List? ?? []).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted) { setState(() => _loading = false); widget.store.logout(); }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final filtered = _patients.where((p) =>
        ('${p['name']}${p['email']}').toLowerCase().contains(_q.toLowerCase()) && (_filter.isEmpty || p['band'] == _filter)).toList();
    return FHScaffold(child: Stack(children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(S.t('patients'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
        const SizedBox(height: 4),
        Text(S.t('patientsSub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
        const SizedBox(height: 14),
        FHInput(hint: S.t('searchHint'), onChanged: (v) => setState(() => _q = v)),
        FHSelect(
            value: _filter.isEmpty ? S.t('allRisk') : bandInfo(_filter).label,
            options: [S.t('allRisk'), bandInfo('high').label, bandInfo('moderate').label, bandInfo('low').label],
            onChanged: (v) => setState(() {
              const vals = ['', 'high', 'moderate', 'low'];
              const lbls = ['allRisk', 'higherRisk', 'moderateRisk', 'lowerRisk'];
              final i = lbls.indexWhere((k) => S.t(k) == v);
              _filter = i >= 0 ? vals[i] : '';
            })),
        const SizedBox(height: 4),
        Expanded(child: _loading
            ? const Center(child: CircularProgressIndicator(color: kR))
            : ListView(children: [
                if (filtered.isEmpty) Text(S.t('noPatients'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14, fontFamily: 'Poppins')),
                for (final p in filtered) _prow(p),
                const SizedBox(height: 100),
              ])),
      ]),
      Positioned(left: 14, right: 14, bottom: 0, child: FHNav(selected: 1, clinician: true, store: s)),
    ]));
  }

  Widget _prow(Map<String, dynamic> p) => GestureDetector(
    onTap: () { widget.store.detailId = '${p['id']}'; widget.store.go(Screen.patientDetail); },
    child: FHCard(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Row(children: [
      FHAvatar(p['name']?.toString(), size: 40),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
        Text('${S.t('checkins', {'n': '${p['checkins'] ?? 0}'})}${p['date'] != null ? ' · ${fhDate(p['date'])}' : ''}',
            style: const TextStyle(fontSize: 11, color: Color(0x99FFFFFF), fontFamily: 'Poppins')),
      ])),
      if (p['dx'] != null) Padding(padding: const EdgeInsets.only(right: 6),
          child: FHPill(p['dx'] == 'confirmed' ? S.t('dxDone') : p['dx'] == 'ruled_out' ? S.t('dxCleared') : S.t('dxPending'))),
      if (p['band'] != null)
        FHPill('${(((p['probability'] as num?) ?? 0) * 100).round()}%', color: bandInfo(p['band'].toString()).color)
      else
        const FHPill('No data'),
    ])),
  );
}

/// Patient detail — latest check-in, symptoms, drivers, trend, diagnosis form, notes.
class PatientDetailScreen extends StatefulWidget {
  final Store store;
  const PatientDetailScreen({super.key, required this.store});
  @override
  State<PatientDetailScreen> createState() => _PatientDetailScreenState();
}

class _PatientDetailScreenState extends State<PatientDetailScreen> {
  Map<String, dynamic>? _d;
  bool _loading = true;
  String _dxStatus = 'confirmed', _dxMethod = 'ultrasound', _dxStage = '';
  String _noteStatus = 'reviewed';
  final _note = TextEditingController();

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final id = widget.store.detailId;
    if (id == null) return;
    try {
      final r = await widget.store.patientDetail(id);
      if (mounted) setState(() {
        _d = r; _loading = false;
        final a = (r['assessments'] as List?)?.isNotEmpty == true ? (r['assessments'] as List).first as Map : null;
        final dx = (a?['dx'] as Map?)?.cast<String, dynamic>();
        if (dx?['status'] != null) _dxStatus = dx!['status'].toString();
        if (dx?['method'] != null) _dxMethod = dx!['method'].toString();
        _dxStage = dx?['stage']?.toString() ?? '';
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _saveDx() async {
    try {
      await widget.store.saveDx(widget.store.detailId!, {'status': _dxStatus, 'method': _dxMethod, 'stage': _dxStage});
      Store.toastController.add(S.t('saved'));
      _load();
    } catch (e) { Store.toastController.add('$e'); }
  }

  Future<void> _saveNote() async {
    if (_note.text.trim().isEmpty) { Store.toastController.add(S.t('writeNote')); return; }
    try {
      await widget.store.saveNote(widget.store.detailId!, {'text': _note.text.trim(), 'status': _noteStatus});
      _note.clear();
      _load();
    } catch (e) { Store.toastController.add('$e'); }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    if (_loading) {
      return FHScaffold(child: Column(children: [
        FHBack(onTap: () => s.backOr(Screen.patients)),
        const SizedBox(height: 30),
        const FHSkeleton(height: 230), const FHSkeleton(height: 120), const FHSkeleton(height: 160),
      ]));
    }
    final patient = (_d?['patient'] as Map?)?.cast<String, dynamic>() ?? {};
    final assessments = (_d?['assessments'] as List? ?? []).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();
    final symptoms = (_d?['symptoms'] as List? ?? []).map((e) => '$e').toList();
    final notes = (_d?['notes'] as List? ?? []).cast<Map>().map((e) => e.cast<String, dynamic>()).toList();
    final latest = assessments.isNotEmpty ? assessments.first : null;

    return FHScaffold(child: Stack(children: [
      SingleChildScrollView(padding: const EdgeInsets.only(bottom: 110), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        FHBack(onTap: () => s.backOr(Screen.patients)),
        const SizedBox(height: 16),
        Row(children: [
          FHAvatar(patient['name']?.toString(), size: 56),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${patient['name']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
            Text('${patient['email']}${patient['phone'] != null && '${patient['phone']}'.isNotEmpty ? ' · ${patient['phone']}' : ''}',
                style: const TextStyle(fontSize: 12, color: Color(0x99FFFFFF), fontFamily: 'Poppins')),
          ])),
        ]),
        const SizedBox(height: 16),
        if (latest != null) ...[
          FHCard(padding: const EdgeInsets.symmetric(vertical: 20), child: Column(children: [
            Center(child: RingGauge((latest['probability'] as num?)?.toDouble() ?? 0, latest['band']?.toString() ?? 'low')),
            const SizedBox(height: 6),
            Text(fhDate(latest['createdAt']), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
          ])),
          FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(S.t('reportedSymptoms'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
            const SizedBox(height: 10),
            FHChips(symptoms),
          ])),
          if (((latest['drivers'] as List?) ?? []).isNotEmpty)
            FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(S.t('modelDrivers'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
              const SizedBox(height: 10),
              FHChips((latest['drivers'] as List).map((e) => '$e').toList()),
            ])),
        ] else
          FHCard(child: Text(S.t('noCheckinYet'), style: const TextStyle(color: Color(0xB3FFFFFF), fontFamily: 'Poppins'))),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.t('trend'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
          const SizedBox(height: 8),
          if (assessments.isEmpty) Text(S.t('noCheckins'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
          for (final x in assessments)
            Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text(fhDate(x['createdAt']), style: const TextStyle(fontSize: 13, color: Color(0xCCFFFFFF), fontFamily: 'Poppins')),
              FHPill('${bandInfo(x['band']?.toString() ?? 'low').label} · ${(((x['probability'] as num?) ?? 0) * 100).round()}%', color: bandInfo(x['band']?.toString() ?? 'low').color),
            ])),
        ])),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.t('confirmedDx'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
          const SizedBox(height: 8),
          Builder(builder: (_) {
            final dx = (latest?['dx'] as Map?)?.cast<String, dynamic>();
            if (dx?['status'] != null) {
              return Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(
                '${dx!['status'].toString().replaceAll('_', ' ')}${dx['method'] != null ? ' · ${dx['method']}' : ''}${dx['stage'] != null && '${dx['stage']}'.isNotEmpty ? ' · ${S.t('stageNA').split(':').first} ${dx['stage']}' : ''} · ${fhDate(dx['at'])}',
                style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')));
            }
            return Padding(padding: const EdgeInsets.only(bottom: 8),
                child: Text(S.t('dxNotRecorded'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')));
          }),
          if (latest != null) ...[
            FHSelect(value: _dxStatus == 'confirmed' ? S.t('dxConfirmed') : _dxStatus == 'ruled_out' ? S.t('dxRuledOut') : S.t('dxPending'),
                options: [S.t('dxConfirmed'), S.t('dxRuledOut'), S.t('dxPending')],
                onChanged: (v) => setState(() => _dxStatus = v == S.t('dxConfirmed') ? 'confirmed' : v == S.t('dxRuledOut') ? 'ruled_out' : 'pending')),
            FHSelect(value: _dxMethod, options: const ['laparoscopy', 'ultrasound', 'MRI', 'clinical'], onChanged: (v) => setState(() => _dxMethod = v ?? 'clinical')),
            FHSelect(value: _dxStage.isEmpty ? S.t('stageNA') : _dxStage, options: [S.t('stageNA'), 'I', 'II', 'III', 'IV'],
                onChanged: (v) => setState(() => _dxStage = v == S.t('stageNA') ? '' : v ?? '')),
            FHButton(S.t('saveDx'), onTap: _saveDx),
          ],
        ])),
        FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.t('clinicalNotes'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
          const SizedBox(height: 10),
          FHSelect(value: _noteStatus == 'reviewed' ? S.t('statusReviewed') : _noteStatus == 'follow-up' ? S.t('statusFollowUp') : S.t('statusReferred'),
              options: [S.t('statusReviewed'), S.t('statusFollowUp'), S.t('statusReferred')],
              onChanged: (v) => setState(() => _noteStatus = v == S.t('statusReviewed') ? 'reviewed' : v == S.t('statusFollowUp') ? 'follow-up' : 'referred')),
          FHInput(controller: _note, hint: S.t('notePlaceholder'), maxLines: 3),
          FHButton(S.t('saveNote'), onTap: _saveNote),
          for (final n in notes) Padding(padding: const EdgeInsets.only(top: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            FHPill(n['status']?.toString() ?? 'reviewed'),
            const SizedBox(height: 4),
            Text('${n['text']}', style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
            Text('— ${(n['clinician'] as Map?)?['name'] ?? 'Clinician'} · ${fhDate(n['createdAt'])}', style: const TextStyle(color: Color(0x80FFFFFF), fontSize: 11, fontFamily: 'Poppins')),
          ])),
        ])),
        const SizedBox(height: 10),
        FHButton('💬 ${S.t('messagePatient')}', bg: const Color(0xFF37294F), onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => ChatScreen(store: s, peer: {'id': '${patient['_id']}', 'name': '${patient['name']}', 'role': 'patient', 'clinic': '${s.user?['clinic'] ?? ''}'})))),
      ])),
      Positioned(left: 14, right: 14, bottom: 0, child: FHNav(selected: 1, clinician: true, store: s)),
    ]));
  }
}
