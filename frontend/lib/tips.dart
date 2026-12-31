import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'widgets.dart';

class FHTip {
  final String icon, title, body;
  const FHTip(this.icon, this.title, this.body);
}

/// Curated daily wellness tips for pelvic health. Rotates by day of year.
const List<FHTip> kTips = [
  FHTip('💧', 'Hydration helps', 'Drinking enough water can ease bloating and support healthy digestion — especially helpful in the days around your period.'),
  FHTip('🌡️', 'Heat therapy', 'A warm compress or heat pack on your lower abdomen can relax cramping muscles. Try 15–20 minutes at a time.'),
  FHTip('😴', 'Prioritise rest', 'Fatigue is common with pelvic pain conditions. Rest is not laziness — it is part of managing your health.'),
  FHTip('🚶', 'Gentle movement', 'Light walking or stretching can reduce pain for some people. Listen to your body and stop if it hurts.'),
  FHTip('🧘', 'Breathing exercises', 'Slow, deep breathing (in for 4, out for 6) can calm pain spikes and lower stress hormones.'),
  FHTip('🥗', 'Anti-inflammatory foods', 'Leafy greens, berries, fatty fish and nuts may help reduce inflammation. Small changes add up.'),
  FHTip('☕', 'Watch caffeine', 'Too much coffee or energy drinks can worsen cramps and anxiety for some people. Try swapping one cup for herbal tea.'),
  FHTip('📓', 'Track your cycle', 'Noting your period dates, pain levels and symptoms helps you spot patterns — and gives your clinician better information.'),
  FHTip('🛏️', 'Sleep position', 'Sleeping on your side with a pillow between your knees can ease pelvic pressure and lower-back tension.'),
  FHTip('🧖', 'Warm baths', 'A warm (not hot) bath can soothe pelvic discomfort. Add Epsom salts for extra muscle relaxation.'),
  FHTip('💊', 'Medication reminders', 'Taking prescribed medication at the same time each day keeps levels steady. Pair it with a daily habit like breakfast.'),
  FHTip('🤝', 'You are not alone', 'Endometriosis affects roughly 1 in 10 women. Connecting with others who understand can genuinely help.'),
  FHTip('📵', 'Screen breaks', 'Long hours staring at screens can tighten neck and pelvic muscles. Stand up and stretch every hour.'),
  FHTip('🧠', 'Pain is real', 'Pelvic pain is not "all in your head". Your symptoms deserve to be taken seriously — keep advocating for yourself.'),
  FHTip('🥤', 'Limit alcohol', 'Alcohol can worsen inflammation and disrupt sleep. If you drink, keep it moderate and stay hydrated.'),
  FHTip('🧘‍♀️', 'Gentle yoga', 'Cat-cow, child\'s pose and pelvic tilts are low-impact stretches that many find relieve pelvic tension.'),
  FHTip('🍫', 'Dark chocolate', 'A small piece of dark chocolate can lift your mood — and magnesium may help with muscle cramps.'),
  FHTip('🌿', 'Herbal teas', 'Ginger and peppermint tea are traditional comfort drinks for cramps and nausea. Caffeine-free options are gentler.'),
  FHTip('📆', 'Plan around your cycle', 'If you track your cycle, you can anticipate high-pain days and schedule rest or lighter commitments.'),
  FHTip('💬', 'Talk to someone', 'Sharing how you feel with a friend, partner or therapist lightens the emotional load. You don\'t have to carry it alone.'),
  FHTip('🚿', 'Warm showers', 'A warm shower first thing in the morning can ease morning stiffness and start the day more comfortably.'),
  FHTip('🦶', 'Foot elevation', 'Lying down with your feet elevated for 10 minutes can reduce pelvic congestion and swelling.'),
  FHTip('🎨', 'Creative outlets', 'Journaling, drawing or music can distract from pain and reduce stress — even 10 minutes helps.'),
  FHTip('🤲', 'Self-massage', 'Gentle circular massage on your lower abdomen (outside, over clothes) can relax tense muscles.'),
  FHTip('🥑', 'Healthy fats', 'Avocado, olive oil and nuts support hormone balance and reduce inflammation over time.'),
  FHTip('⏰', 'Consistent routines', 'Going to bed and waking at similar times improves sleep quality, which directly affects pain tolerance.'),
  FHTip('🌸', 'Be kind to yourself', 'Some days you will have more pain than others. That is okay — rest, adjust, and try again tomorrow.'),
];

/// Today's tip — rotates by day of year, stable within the day.
FHTip tipOfDay([DateTime? now]) {
  final n = now ?? DateTime.now();
  final doy = DateTime(n.year, n.month, n.day).difference(DateTime(n.year)).inDays;
  return kTips[doy % kTips.length];
}

/// Shows the daily tip dialog once per calendar day. Call after first frame.
Future<void> maybeShowDailyTip(BuildContext context) async {
  final now = DateTime.now();
  final prefs = await SharedPreferences.getInstance();
  final key = 'fh_tip_${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  if (prefs.getBool(key) == true) return;
  await prefs.setBool(key, true);
  if (!context.mounted) return;
  final t = tipOfDay(now);
  showDialog(
    context: context,
    builder: (_) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3A2A52), Color(0xFF2A1F3D)]),
          border: Border.all(color: const Color(0x26FFFFFF)),
          boxShadow: [BoxShadow(color: kR.withOpacity(.25), blurRadius: 40, offset: const Offset(0, 12))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [kR.withOpacity(.35), kO.withOpacity(.18)]),
            ),
            child: Column(children: [
              Container(
                width: 64, height: 64,
                decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withOpacity(.12), border: Border.all(color: Colors.white.withOpacity(.25))),
                child: Center(child: Text(t.icon, style: const TextStyle(fontSize: 30))),
              ),
              const SizedBox(height: 12),
              Text('DAILY WELLNESS TIP', style: TextStyle(fontSize: 10.5, letterSpacing: 2.2, fontWeight: FontWeight.w600, color: kO.withOpacity(.9), fontFamily: 'Poppins')),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
            child: Column(children: [
              Text(t.title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
              const SizedBox(height: 10),
              Text(t.body, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, height: 1.55, color: Color(0xCCFFFFFF), fontFamily: 'Poppins')),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: FHButton('Got it', onTap: () => Navigator.of(context).pop())),
                const SizedBox(width: 10),
                GestureDetector(
                  onTap: () => SharePlus.instance.share(ShareParams(text:
                      'FlareHaven daily wellness tip:\n\n${t.title}\n${t.body}\n\n— shared from FlareHaven')),
                  child: Container(width: 52, height: 52,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), color: Colors.white.withOpacity(.10), border: Border.all(color: Colors.white.withOpacity(.22))),
                    child: const Icon(Icons.share_outlined, color: Colors.white, size: 20)),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    ),
  );
}
