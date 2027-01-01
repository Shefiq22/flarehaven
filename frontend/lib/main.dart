import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'l10n.dart';
import 'reminders.dart';
import 'screens_auth.dart';
import 'screens_clinician.dart';
import 'screens_extra.dart';
import 'screens_patient.dart';
import 'screens_profile.dart';
import 'screens_wellness.dart';
import 'store.dart';
import 'widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  for (final l in ['en', 'fr', 'sw', 'es']) {
    try { await initializeDateFormatting(l); } catch (_) {}
  }
  final store = Store();
  await store.init();
  if (store.reminderOn) Reminders.apply(true);
  runApp(FHApp(store));
}

class FHApp extends StatefulWidget {
  final Store store;
  const FHApp(this.store, {super.key});
  @override
  State<FHApp> createState() => _FHAppState();
}

class _FHAppState extends State<FHApp> {
  @override
  void initState() {
    super.initState();
    widget.store.addListener(_onStore);
    // sync queued offline check-ins when connectivity returns
    Connectivity().onConnectivityChanged.listen((results) {
      final online = results.any((r) => r != ConnectivityResult.none);
      if (online) widget.store.syncNow();
    });
  }

  void _onStore() => setState(() {});

  @override
  void dispose() {
    widget.store.removeListener(_onStore);
    super.dispose();
  }

  Widget _screen(Store s) => switch (s.screen) {
        Screen.splash => SplashScreen(store: s),
        Screen.onboarding => OnboardingScreen(store: s),
        Screen.login => LoginScreen(store: s),
        Screen.forgot => ForgotScreen(store: s),
        Screen.reset => ResetScreen(store: s),
        Screen.choose => ChooseScreen(store: s),
        Screen.clinReg => ClinRegScreen(store: s),
        Screen.quiz => QuizScreen(store: s),
        Screen.result => ResultScreen(store: s),
        Screen.checkin => CheckInScreen(store: s),
        Screen.patientHome => PatientHomeScreen(store: s),
        Screen.clinicianHome => ClinicianHomeScreen(store: s),
        Screen.patients => PatientsScreen(store: s),
        Screen.patientDetail => PatientDetailScreen(store: s),
        Screen.profile => ProfileScreen(store: s),
        Screen.diary => DiaryScreen(store: s),
        Screen.learn => LearnScreen(store: s),
        Screen.clinics => ClinicsScreen(store: s),
        Screen.language => LanguageScreen(store: s),
        Screen.cycle => CycleScreen(store: s),
        Screen.insights => InsightsScreen(store: s),
        Screen.resources => ResourcesScreen(store: s),
        Screen.about => AboutScreen(store: s),
        Screen.wellness => WellnessScreen(store: s),
      };

  @override
  Widget build(BuildContext context) {
    final s = widget.store;
    return MaterialApp(
      title: S.t('appName'),
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Poppins',
        scaffoldBackgroundColor: kBg,
        colorScheme: const ColorScheme.light(primary: kR, secondary: kO, surface: kTop),
        useMaterial3: true,
      ),
      home: FHToastHost(child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 550),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, anim) {
          final forward = s.dir >= 0;
          final begin = Offset(forward ? .12 : -.12, 0);
          return FadeTransition(opacity: anim, child: SlideTransition(position: Tween(begin: begin, end: Offset.zero).animate(anim), child: child));
        },
        child: KeyedSubtree(key: ValueKey('${s.screen.name}-${s.screen == Screen.quiz ? s.quizStep : 0}'), child: _screen(s)),
      )),
    );
  }
}
