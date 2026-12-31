import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'l10n.dart';
import 'screens_chat.dart';
import 'store.dart';
import 'widgets.dart';

/// Voice commands: speak an action and the app navigates there.
/// Understands English plus common words; falls back to the AI assistant chat
/// for anything it doesn't recognise (the assistant replies in any language).
class VoiceCommands {
  /// Returns true when the phrase mapped to an app action.
  static bool run(String raw, Store s, BuildContext context) {
    final t = raw.toLowerCase();
    void go(Screen sc) { s.go(sc); Store.toastController.add(S.t('voiceDone')); }
    bool has(List<String> ws) => ws.any(t.contains);

    if (has(['check in', 'checkin', 'check-in'])) { s.startCheckin(); return true; }
    if (has(['diary', 'journal', 'log pain', 'log symptom', 'track pain'])) { go(Screen.diary); return true; }
    if (has(['cycle', 'period tracker'])) { go(Screen.cycle); return true; }
    if (has(['insight', 'trend', 'analytics'])) { go(Screen.insights); return true; }
    if (has(['learn', 'article', 'education', 'read'])) { go(Screen.learn); return true; }
    if (has(['clinic', 'doctor near', 'find clinic', 'hospital', 'gynaecologist', 'gynecologist'])) { go(Screen.clinics); return true; }
    if (has(['resource', 'support group', 'help'])) { go(Screen.resources); return true; }
    if (has(['message', 'chat', 'assistant', 'ai', 'talk to'])) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => MessagesScreen(store: s)));
      return true;
    }
    if (has(['wellness', 'check up', 'health check', 'symptom check'])) { go(Screen.wellness); return true; }
    if (has(['profile', 'account', 'setting', 'language'])) { go(Screen.profile); return true; }
    if (has(['about'])) { go(Screen.about); return true; }
    if (has(['home', 'dashboard', 'start'])) { s.go(s.user?['role'] == 'clinician' ? Screen.clinicianHome : Screen.patientHome, d: -1); return true; }
    if (has(['patient', ' roster', 'list'])) { if (s.user?['role'] == 'clinician') go(Screen.patients); return s.user?['role'] == 'clinician'; }
    return false;
  }
}

/// Mic button — listens, then either runs a command or opens the assistant.
class VoiceButton extends StatefulWidget {
  final Store store;
  final Color color;
  const VoiceButton({super.key, required this.store, this.color = kO});
  @override
  State<VoiceButton> createState() => _VoiceButtonState();
}

class _VoiceButtonState extends State<VoiceButton> {
  final _speech = SpeechToText();
  bool _busy = false, _listening = false;

  Future<void> _tap() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (!_listening) {
        final ok = await _speech.initialize();
        if (!ok || !mounted) { Store.toastController.add(S.t('micUnavailable')); return; }
        setState(() => _listening = true);
        await _speech.listen(
          listenFor: const Duration(seconds: 6),
          onResult: (r) async {
            if (!r.finalResult) return;
            setState(() => _listening = false);
            final text = r.recognizedWords.trim();
            if (text.isEmpty || !mounted) return;
            if (!VoiceCommands.run(text, widget.store, context)) {
              // Not a command — hand it to the AI assistant chat with the phrase.
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(store: widget.store, ai: true, seed: text)));
            }
          },
        );
      } else {
        await _speech.stop();
        setState(() => _listening = false);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() { _speech.stop(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _tap,
      child: AnimatedContainer(duration: const Duration(milliseconds: 200), width: 38, height: 38,
        decoration: BoxDecoration(shape: BoxShape.circle,
          color: _listening ? kR.withOpacity(.3) : Colors.transparent,
          border: Border.all(color: _listening ? kR : widget.color.withOpacity(.5))),
        child: Icon(_listening ? Icons.stop_rounded : Icons.mic, size: 18, color: _listening ? kR : widget.color)),
    );
  }
}
