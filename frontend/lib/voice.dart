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

    if (has(['check in', 'checkin', 'check-in', 'assessment', 'questionnaire'])) { s.startCheckin(); return true; }
    if (has(['diary', 'journal', 'log pain', 'log symptom', 'track pain', 'log period', 'period log'])) { go(Screen.diary); return true; }
    if (has(['cycle', 'period tracker', 'calendar', 'ovulation', 'fertile'])) { go(Screen.cycle); return true; }
    if (has(['insight', 'trend', 'analytics', 'pattern'])) { go(Screen.insights); return true; }
    if (has(['learn', 'article', 'education', 'read', 'tips'])) { go(Screen.learn); return true; }
    if (has(['clinic', 'doctor', 'hospital', 'gynaecologist', 'gynecologist', 'obstetrician', 'find clinic', 'near me'])) { go(Screen.clinics); return true; }
    if (has(['resource', 'support group', 'urgent', 'help'])) { go(Screen.resources); return true; }
    if (has(['message', 'chat', 'assistant', 'ai', 'talk to'])) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => MessagesScreen(store: s)));
      return true;
    }
    if (has(['wellness', 'check up', 'health check', 'symptom check'])) { go(Screen.wellness); return true; }
    if (has(['profile', 'account', 'setting', 'language', 'reminder', 'notification'])) { go(Screen.profile); return true; }
    if (has(['about'])) { go(Screen.about); return true; }
    if (has(['home', 'dashboard', 'start'])) { s.go(s.user?['role'] == 'clinician' ? Screen.clinicianHome : Screen.patientHome, d: -1); return true; }
    if (has(['patient', ' roster', 'list'])) { if (s.user?['role'] == 'clinician') go(Screen.patients); return s.user?['role'] == 'clinician'; }
    return false;
  }
}

/// Mic button — tap to start continuous voice commands, tap again to stop.
/// Each recognised phrase either runs an app command (navigate, check in…)
/// or, for free-form questions, opens the AI assistant with the phrase.
class VoiceButton extends StatefulWidget {
  final Store store;
  final Color color;
  const VoiceButton({super.key, required this.store, this.color = kO});
  @override
  State<VoiceButton> createState() => _VoiceButtonState();
}

class _VoiceButtonState extends State<VoiceButton> {
  final _speech = SpeechToText();
  bool _busy = false, _listening = false, _session = false;

  Future<void> _tap() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ok = await _speech.initialize();
      if (!ok || !mounted) { Store.toastController.add(S.t('micUnavailable')); return; }
      if (_listening) {
        // tap again = stop listening
        _session = false;
        await _speech.stop();
        return;
      }
      _session = true;
      if (mounted) {
        setState(() => _listening = true);
        Store.toastController.add(S.t('voiceListening'));
      }
      // run in the background so the button stays tappable to stop
      _listenLoop();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Keeps re-arming the recogniser until the user taps the mic to stop or a
  /// command navigates away (which unmounts this button and ends the loop).
  Future<void> _listenLoop() async {
    while (_session && mounted) {
      try {
        await _speech.listen(
          listenFor: const Duration(seconds: 12),
          pauseFor: const Duration(seconds: 2),
          onResult: (r) {
            if (!r.finalResult || !mounted) return;
            final text = r.recognizedWords.trim();
            if (text.isEmpty) return;
            Store.toastController.add('"$text"');
            if (!VoiceCommands.run(text, widget.store, context)) {
              // Not a command — hand it to the AI assistant chat once, then stop.
              _session = false;
              Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => ChatScreen(store: widget.store, ai: true, seed: text)));
            }
          },
        );
      } catch (_) {}
      if (!_session || !mounted) break;
      await Future.delayed(const Duration(milliseconds: 300));
    }
    if (mounted) setState(() => _listening = false);
  }

  @override
  void dispose() { _session = false; _speech.stop(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _tap,
      child: AnimatedContainer(duration: const Duration(milliseconds: 200), width: 38, height: 38,
        decoration: BoxDecoration(shape: BoxShape.circle,
          color: _listening ? kR.withOpacity(.3) : Colors.transparent,
          border: Border.all(color: _listening ? kR : widget.color.withOpacity(.5))),
        child: Icon(_listening ? Icons.graphic_eq_rounded : Icons.mic, size: 18, color: _listening ? kR : widget.color)),
    );
  }
}
