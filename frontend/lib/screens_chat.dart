import 'dart:async';
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'l10n.dart';
import 'store.dart';
import 'widgets.dart';

/// Messages hub — FlareHaven AI assistant + threads with clinicians/patients.
class MessagesScreen extends StatefulWidget {
  final Store store;
  const MessagesScreen({super.key, required this.store});
  @override
  State<MessagesScreen> createState() => _MessagesScreenState();
}

class _MessagesScreenState extends State<MessagesScreen> {
  List<Map<String, dynamic>> _threads = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final t = await widget.store.messageThreads();
      if (mounted) setState(() { _threads = t; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    final clinician = s.user?['role'] == 'clinician';
    return FHScaffold(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      FHBack(onTap: () => s.go(clinician ? Screen.clinicianHome : Screen.patientHome, d: -1)),
      const SizedBox(height: 20),
      Text(S.t('messagesTitle'), style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
      const SizedBox(height: 4),
      Text(S.t('messagesSub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13, fontFamily: 'Poppins')),
      const SizedBox(height: 16),
      // AI assistant card
      GestureDetector(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(store: s, ai: true))),
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [kR.withOpacity(.28), kO.withOpacity(.14)]),
            border: Border.all(color: kR.withOpacity(.4))),
          child: Row(children: [
            Container(width: 46, height: 46, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withOpacity(.12), border: Border.all(color: Colors.white.withOpacity(.25))),
                child: const Center(child: Text('✨', style: TextStyle(fontSize: 22)))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(S.t('assistantName'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: Colors.white, fontFamily: 'Poppins')),
              Text(S.t('assistantSub'), style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12, fontFamily: 'Poppins')),
            ])),
            const Icon(Icons.chevron_right, color: Color(0x80FFFFFF)),
          ]),
        ),
      ),
      Text(clinician ? S.t('patientsLabel') : S.t('yourClinicians'), style: const TextStyle(fontSize: 12, letterSpacing: 1.2, fontWeight: FontWeight.w600, color: Color(0x80FFFFFF), fontFamily: 'Poppins')),
      const SizedBox(height: 8),
      Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator(color: kR))
          : _threads.isEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(
                  clinician ? S.t('noPatientThreads') : S.t('noClinicianThreads'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 14, height: 1.6, fontFamily: 'Poppins'))))
              : RefreshIndicator(
                  onRefresh: _load,
                  color: kR,
                  child: ListView.separated(
                    itemCount: _threads.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final t = _threads[i];
                      final u = (t['user'] as Map).cast<String, dynamic>();
                      final unread = (t['unread'] as num?)?.toInt() ?? 0;
                      return FHCard(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), onTap: () async {
                        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(store: s, peer: u)));
                        _load();
                      }, child: Row(children: [
                        FHAvatar(u['name']?.toString(), size: 42),
                        const SizedBox(width: 12),
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text('${u['name']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Colors.white, fontFamily: 'Poppins'))),
                            if (u['role'] == 'clinician') FHPill(S.t('clinician')),
                          ]),
                          const SizedBox(height: 3),
                          Text('${t['last']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 12.5, fontFamily: 'Poppins')),
                        ])),
                        if (unread > 0)
                          Container(margin: const EdgeInsets.only(left: 8), padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(shape: BoxShape.circle, color: kR),
                            child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, fontFamily: 'Poppins'))),
                        const SizedBox(width: 4),
                        const Icon(Icons.chevron_right, color: Color(0x80FFFFFF), size: 18),
                      ]));
                    }))),
    ]));
  }
}

/// Chat screen — AI assistant mode or a direct thread with a clinician/patient.
class ChatScreen extends StatefulWidget {
  final Store store;
  final bool ai;
  final Map<String, dynamic>? peer;
  final String? seed;
  const ChatScreen({super.key, required this.store, this.ai = false, this.peer, this.seed});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatMsg {
  final bool me; final String text; final String? at;
  _ChatMsg(this.me, this.text, [this.at]);
}

class _ChatScreenState extends State<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final List<_ChatMsg> _msgs = [];
  final List<Map<String, String>> _aiHistory = [];
  bool _sending = false, _listening = false;
  Timer? _poll;
  final _speech = SpeechToText();

  bool get _ai => widget.ai;
  String get _peerId => '${widget.peer?['id'] ?? ''}';

  @override
  void initState() {
    super.initState();
    if (!_ai) {
      _load();
      _poll = Timer.periodic(const Duration(seconds: 5), (_) => _load(silent: true));
    } else {
      _msgs.add(_ChatMsg(false, S.t('assistantHello')));
      final seed = widget.seed;
      if (seed != null && seed.trim().isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _sendSeed(seed.trim()));
      }
    }
  }

  Future<void> _sendSeed(String text) async {
    setState(() { _msgs.add(_ChatMsg(true, text)); _sending = true; });
    try {
      _aiHistory.add({'role': 'user', 'content': text});
      final reply = await widget.store.aiChat(_aiHistory);
      _aiHistory.add({'role': 'assistant', 'content': reply});
      if (mounted) setState(() => _msgs.add(_ChatMsg(false, reply)));
    } catch (_) {
      if (mounted) setState(() => _msgs.add(_ChatMsg(false, S.t('sendFailed'))));
    } finally {
      if (mounted) setState(() => _sending = false);
      _toBottom();
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    _input.dispose();
    _scroll.dispose();
    _speech.stop();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final list = await widget.store.thread(_peerId);
      if (!mounted) return;
      setState(() {
        _msgs
          ..clear()
          ..addAll(list.map((m) => _ChatMsg('${m['from']}' == '${widget.store.user?['id']}', '${m['text']}', '${m['createdAt']}')));
      });
      _toBottom();
    } catch (_) {}
  }

  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    });
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() { _sending = true; _msgs.add(_ChatMsg(true, text)); });
    _input.clear();
    _toBottom();
    try {
      if (_ai) {
        _aiHistory.add({'role': 'user', 'content': text});
        final reply = await widget.store.aiChat(_aiHistory);
        _aiHistory.add({'role': 'assistant', 'content': reply});
        if (mounted) setState(() => _msgs.add(_ChatMsg(false, reply)));
      } else {
        await widget.store.sendMessage(_peerId, text);
        await _load(silent: true);
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => _msgs.add(_ChatMsg(false, '⚠ ${e.message}')));
    } catch (_) {
      if (mounted) setState(() => _msgs.add(_ChatMsg(false, S.t('sendFailed'))));
    } finally {
      if (mounted) setState(() => _sending = false);
      _toBottom();
    }
  }

  Future<void> _mic() async {
    if (_listening) { await _speech.stop(); setState(() => _listening = false); return; }
    final ok = await _speech.initialize();
    if (!ok) { Store.toastController.add(S.t('micUnavailable')); return; }
    setState(() => _listening = true);
    await _speech.listen(
      onResult: (r) => setState(() => _input.text = r.recognizedWords),
      listenOptions: SpeechListenOptions(localeId: S.loc == 'en' ? null : S.loc),
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _ai ? S.t('assistantName') : '${widget.peer?['name'] ?? ''}';
    return Scaffold(
      backgroundColor: kBg,
      body: SafeArea(child: Column(children: [
        // header
        Padding(padding: const EdgeInsets.fromLTRB(8, 8, 20, 8), child: Row(children: [
          FHBack(inline: true, onTap: () => Navigator.of(context).maybePop()),
          const SizedBox(width: 8),
          FHAvatar(_ai ? '✨' : title, size: 36),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Colors.white, fontFamily: 'Poppins')),
            Text(_ai ? S.t('assistantTag') : '${widget.peer?['role'] == 'clinician' ? S.t('clinician') : S.t('patient')}${widget.peer?['clinic'] != null ? ' · ${widget.peer?['clinic']}' : ''}',
                style: const TextStyle(color: Color(0x99FFFFFF), fontSize: 11.5, fontFamily: 'Poppins')),
          ])),
        ])),
        // messages
        Expanded(child: _msgs.isEmpty
            ? const Center(child: CircularProgressIndicator(color: kR))
            : ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                itemCount: _msgs.length + (_sending ? 1 : 0),
                itemBuilder: (_, i) {
                  if (i == _msgs.length) {
                    return Align(alignment: Alignment.centerLeft, child: Padding(padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(16)),
                            child: const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: kR)))));
                  }
                  final m = _msgs[i];
                  return Align(
                    alignment: m.me ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.78),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.only(
                          topLeft: const Radius.circular(18), topRight: const Radius.circular(18),
                          bottomLeft: Radius.circular(m.me ? 18 : 4), bottomRight: Radius.circular(m.me ? 4 : 18)),
                        gradient: m.me ? const LinearGradient(colors: [kR, kO]) : null,
                        color: m.me ? null : const Color(0x1FFFFFFF),
                        border: m.me ? null : Border.all(color: const Color(0x1AFFFFFF)),
                      ),
                      child: Text(m.text, style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.4, fontFamily: 'Poppins')),
                    ),
                  );
                })),
        // input
        SafeArea(top: false, child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          decoration: const BoxDecoration(color: Color(0xCC14101F), border: Border(top: BorderSide(color: Color(0x14FFFFFF)))),
          child: Row(children: [
            Expanded(child: TextField(
              controller: _input,
              minLines: 1, maxLines: 4,
              style: const TextStyle(color: Colors.white, fontSize: 14, fontFamily: 'Poppins'),
              decoration: InputDecoration(
                hintText: S.t('typeMessage'), hintStyle: const TextStyle(color: Color(0x80FFFFFF)),
                filled: true, fillColor: const Color(0x1FFFFFFF),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
              ),
              onSubmitted: (_) => _send(),
            )),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _mic,
              child: AnimatedContainer(duration: const Duration(milliseconds: 200), width: 44, height: 44,
                decoration: BoxDecoration(shape: BoxShape.circle,
                  color: _listening ? kR : const Color(0x1FFFFFFF),
                  border: Border.all(color: _listening ? Colors.transparent : const Color(0x2EFFFFFF))),
                child: Icon(_listening ? Icons.stop : Icons.mic, color: _listening ? Colors.white : const Color(0xCCFFFFFF), size: 20)),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: _send,
              child: Container(width: 44, height: 44,
                decoration: BoxDecoration(shape: BoxShape.circle, gradient: const LinearGradient(colors: [kR, kO])),
                child: const Icon(Icons.send, color: Colors.white, size: 18)),
            ),
          ]),
        )),
      ])),
    );
  }
}
