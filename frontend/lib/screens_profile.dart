import 'package:flutter/material.dart';
import 'l10n.dart';
import 'reminders.dart';
import 'screens_chat.dart';
import 'screens_patient.dart';
import 'store.dart';
import 'widgets.dart';

/// Profile — details form, share/research toggles (patient), security card, links, logout.
class ProfileScreen extends StatefulWidget {
  final Store store;
  const ProfileScreen({super.key, required this.store});
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _name = TextEditingController(), _phone = TextEditingController(), _clinic = TextEditingController(),
      _lic = TextEditingController(), _cp = TextEditingController(), _np = TextEditingController();
  String _msg = '';
  String? _state;
  bool _msgErr = true, _sh = true, _rs = false, _loading = true, _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _clinic, _lic, _cp, _np]) { c.dispose(); }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await widget.store.me();
      final u = (r['user'] as Map).cast<String, dynamic>();
      widget.store.user = u;
      if (mounted) setState(() {
        _name.text = '${u['name'] ?? ''}';
        _phone.text = '${u['phone'] ?? ''}';
        _clinic.text = '${u['clinic'] ?? ''}';
        _lic.text = '${u['license'] ?? ''}';
        _state = '${u['state'] ?? ''}'.isEmpty ? null : '${u['state']}';
        _sh = u['share'] == true; _rs = u['research'] == true;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() { _saving = true; _msg = ''; });
    try {
      final c = widget.store.user?['role'] == 'clinician';
      final b = <String, dynamic>{'name': _name.text, 'phone': _phone.text, 'clinic': _clinic.text, 'state': _state ?? ''};
      if (c) { b['license'] = _lic.text; } else { b['share'] = _sh; b['research'] = _rs; }
      await widget.store.saveProfile(b);
      if (mounted) setState(() { _msg = S.t('saved'); _msgErr = false; });
    } on ApiError catch (e) {
      if (mounted) setState(() { _msg = e.message; _msgErr = true; });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _changePw() async {
    try {
      await widget.store.changePassword(_cp.text, _np.text);
      Store.toastController.add(S.t('passwordUpdated'));
      _cp.clear(); _np.clear();
    } on ApiError catch (e) {
      Store.toastController.add(e.message);
    }
  }

  Future<void> _delete() async {
    final p = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF241B33),
        title: Text(S.t('deleteAccount'), style: const TextStyle(color: Colors.white, fontFamily: 'Poppins', fontSize: 16)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(S.t('deleteConfirm'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
          const SizedBox(height: 12),
          TextField(controller: p, obscureText: true,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(hintText: S.t('password'), hintStyle: const TextStyle(color: Color(0x80FFFFFF)))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(S.t('back'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(S.t('deleteAccount'), style: const TextStyle(color: Color(0xFFFFD0D8)))),
        ],
      ),
    );
    if (ok == true && p.text.isNotEmpty) {
      try { await widget.store.deleteAccount(p.text); }
      catch (e) { Store.toastController.add('$e'); }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final c = s.user?['role'] == 'clinician';
    final isPatient = s.user?['role'] == 'patient';
    return FHScaffold(child: Stack(children: [
      _loading
          ? const Center(child: CircularProgressIndicator(color: kR))
          : SingleChildScrollView(padding: const EdgeInsets.only(bottom: 110), child: Column(children: [
              const SizedBox(height: 10),
              FHAvatar(s.user?['name']?.toString(), size: 72),
              const SizedBox(height: 10),
              Text('${s.user?['name'] ?? ''}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
              const SizedBox(height: 6),
              FHPill(c ? S.t('clinician') : S.t('patient')),
              const SizedBox(height: 4),
              Text('${s.user?['email'] ?? ''}', style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
              const SizedBox(height: 20),
              FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                FHLabel(S.t('fullName')),
                FHInput(controller: _name, hint: S.t('fullName')),
                FHLabel(S.t('phone')),
                FHInput(controller: _phone, hint: S.t('phoneHint'), keyboard: TextInputType.phone),
                FHLabel(c ? S.t('clinicOrHospital') : S.t('clinicNameCode')),
                FHInput(controller: _clinic, hint: c ? S.t('clinicOrHospital') : S.t('clinicNameCode')),
                if (!c) StatePicker(value: _state, onPick: (v) => setState(() => _state = v)),
                if (c) ...[
                  FHLabel(S.t('licenceNumber')),
                  FHInput(controller: _lic, hint: S.t('licenceNumber')),
                ] else ...[
                  _toggleRow(S.t('shareResults'), S.t('shareSub'), _sh, (v) => setState(() => _sh = v)),
                  _toggleRow(S.t('researchUse'), S.t('researchSub'), _rs, (v) => setState(() => _rs = v)),
                ],
                SizedBox(height: 14, child: Text(_msg, style: TextStyle(color: _msgErr ? const Color(0xFFFFD0D8) : const Color(0xFFB6F5D8), fontSize: 13, fontFamily: 'Poppins'))),
                FHButton(S.t('save'), loading: _saving, onTap: _save),
              ])),
              FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(S.t('reminders'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
                const SizedBox(height: 10),
                _toggleRow(S.t('monthlyReminder'), S.t('reminderSub'), s.reminderOn, (v) async {
                  setState(() => s.setReminder(v));
                  await Reminders.apply(v);
                }),
              ])),
              if (isPatient) ...[
                FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(S.t('grpHealth'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
                  const SizedBox(height: 6),
                  _linkRow('📝', S.t('logSymptoms'), () => s.go(Screen.diary)),
                  _linkRow('🌙', S.t('cycle'), () => s.go(Screen.cycle)),
                  _linkRow('📈', S.t('insights'), () => s.go(Screen.insights)),
                  _linkRow('🩺', S.t('wellnessCheck'), () => s.go(Screen.wellness)),
                ])),
                FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(S.t('grpConnect'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
                  const SizedBox(height: 6),
                  _linkRow('✨', S.t('aiChatTitle'), () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(store: s, ai: true)))),
                  _linkRow('💬', S.t('messageClinician'), () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => MessagesScreen(store: s)))),
                  _linkRow('🏥', S.t('findClinic'), () => s.go(Screen.clinics)),
                ])),
                FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(S.t('grpLearn'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
                  const SizedBox(height: 6),
                  _linkRow('📚', S.t('learnTitle'), () => s.go(Screen.learn)),
                  _linkRow('🤝', S.t('resources'), () => s.go(Screen.resources)),
                  _linkRow('ℹ️', S.t('about'), () => s.go(Screen.about)),
                ])),
              ],
              FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(S.t('language'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
                const SizedBox(height: 10),
                _linkRow('🌐', S.names[s.lang] ?? 'English', () => s.go(Screen.language)),
              ])),
              FHCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(S.t('security'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
                const SizedBox(height: 10),
                FHInput(controller: _cp, hint: S.t('currentPassword'), obscure: true),
                FHInput(controller: _np, hint: S.t('newPassword'), obscure: true),
                FHButton(S.t('changePassword'), onTap: _changePw),
                const SizedBox(height: 10),
                Text(S.t('sessionNote'), style: const TextStyle(color: Color(0x80FFFFFF), fontSize: 11.5, height: 1.5, fontFamily: 'Poppins')),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: _delete,
                  child: Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Text(S.t('deleteAccount'), style: const TextStyle(color: Color(0xFFFFD0D8), fontSize: 13, fontFamily: 'Poppins')))),
                ),
              ])),
              GestureDetector(onTap: s.logout, child: Center(child: Padding(padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(S.t('logOut'), style: const TextStyle(color: kO, fontWeight: FontWeight.w500, fontSize: 14, fontFamily: 'Poppins'))))),
              const SizedBox(height: 20),
            ])),
      Positioned(left: 14, right: 14, bottom: 0,
          child: FHNav(selected: c ? 2 : 4, clinician: c, store: s)),
    ]));
  }

  Widget _toggleRow(String title, String sub, bool on, ValueChanged<bool> set) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontSize: 14, color: Colors.white, fontFamily: 'Poppins')),
        Text(sub, style: const TextStyle(fontSize: 11, color: Color(0x99FFFFFF), fontFamily: 'Poppins')),
      ])),
      FHToggle(on, onTap: () => set(!on)),
    ]),
  );

  Widget _linkRow(String icon, String label, VoidCallback onTap) => GestureDetector(
    onTap: onTap,
    child: Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(children: [
      Text(icon, style: const TextStyle(fontSize: 18)), const SizedBox(width: 12),
      Expanded(child: Text(label, style: const TextStyle(fontSize: 14, color: Colors.white, fontFamily: 'Poppins'))),
      const Icon(Icons.chevron_right, color: Color(0x80FFFFFF), size: 18),
    ])),
  );
}

/// Language picker.
class LanguageScreen extends StatelessWidget {
  final Store store;
  const LanguageScreen({super.key, required this.store});
  @override
  Widget build(BuildContext context) {
    return FHScaffold(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => store.backOr(Screen.profile)),
      const SizedBox(height: 20),
      Text(S.t('language'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 16),
      Expanded(child: ListView(children: [
        for (final e in S.names.entries)
          FHCard(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4), onTap: () {
            store.setLang(e.key);
            store.backOr(Screen.profile);
          }, child: Row(children: [
            Expanded(child: Text(e.value, style: const TextStyle(fontSize: 15, color: Colors.white, fontFamily: 'Poppins'))),
            if (store.lang == e.key) const Icon(Icons.check_circle, color: kO, size: 20),
          ])),
        const SizedBox(height: 30),
      ])),
    ]));
  }
}
