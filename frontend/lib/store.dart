import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n.dart';

/// Navigation screens — mirrors the web app's `show(...)` state machine.
enum Screen {
  splash, onboarding, login, forgot, reset, choose, clinReg,
  quiz, result, checkin, patientHome, clinicianHome, patients, patientDetail,
  profile, diary, learn, clinics, language, cycle, insights, resources, about, wellness,
}

/// In-memory representation of the exported ML model (server/model.json).
class ModelInfo {
  ModelInfo();
  List<String> features = [];
  List<double> medians = [], mean = [], std = [], coef = [];
  Map<String, String> labels = {};
  double intercept = 0, thrSens90 = 0, thrBalanced = 0;
  String? version, trainedOn, note;
  double? auroc;

  factory ModelInfo.fromJson(Map<String, dynamic> j) {
    final m = ModelInfo();
    m.features = List<String>.from(j['features'] ?? []);
    List<double> nums(String k) => (j[k] as List? ?? []).map((e) => (e as num).toDouble()).toList();
    m.medians = nums('medians');
    m.mean = nums('mean');
    m.std = nums('std');
    m.coef = nums('coef');
    m.intercept = (j['intercept'] as num?)?.toDouble() ?? 0;
    m.thrSens90 = (j['thr_sens90'] as num?)?.toDouble() ?? 0;
    m.thrBalanced = (j['thr_balanced'] as num?)?.toDouble() ?? 0;
    m.version = j['version']?.toString();
    m.trainedOn = j['trained_on']?.toString();
    m.note = j['note']?.toString();
    m.auroc = (j['auroc'] as num?)?.toDouble();
    (j['labels'] as Map?)?.forEach((k, v) => m.labels['$k'] = '$v');
    return m;
  }

  bool get isPrototype => RegExp(r'synthetic', caseSensitive: false).hasMatch(trainedOn ?? '');

  /// Same scoring as backend/lib/score.js — used for offline results.
  Map<String, dynamic> localScore(Map<String, dynamic> answers) {
    var z = intercept;
    final parts = <List<dynamic>>[];
    for (var i = 0; i < features.length; i++) {
      final f = features[i];
      var v = double.tryParse('${answers[f]}');
      if (v == null || !v.isFinite) v = i < medians.length ? medians[i] : 0;
      final sd = i < std.length && std[i] != 0 ? std[i] : 1;
      final c = (i < coef.length ? coef[i] : 0) * (v - (i < mean.length ? mean[i] : 0)) / sd;
      z += c;
      parts.add([f, c]);
    }
    final p = 1 / (1 + math.exp(-z.clamp(-40, 40)));
    final band = p >= thrBalanced ? 'high' : p >= thrSens90 ? 'moderate' : 'low';
    parts.sort((a, b) => (b[1] as double).compareTo(a[1] as double));
    final drivers = parts.where((x) => (x[1] as double) > 0.15).take(4).map((x) => labels[x[0]] ?? x[0]).toList();
    return {
      'probability': p, 'band': band, 'drivers': drivers,
      'createdAt': DateTime.now().toIso8601String(),
      'modelVersion': version, 'prototype': isPrototype, 'offline': true,
    };
  }

}

class Store extends ChangeNotifier {
  static const apiUrl = String.fromEnvironment('API_URL', defaultValue: 'http://localhost:3000');

  String token = '';
  String refresh = '';
  Map<String, dynamic>? user;
  ModelInfo? model;
  Screen screen = Screen.splash;
  int quizStep = 0, dir = 1, quizRun = 0;
  Map<String, dynamic> answers = {};
  Map<String, dynamic>? result;
  Map<String, dynamic>? lastAnswers;
  String? detailId;
  String lang = 'en';
  bool reminderOn = false;

  SharedPreferences? _prefs;
  List<Map<String, dynamic>> _queue = [];

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    token = _prefs!.getString('fh_t') ?? '';
    refresh = _prefs!.getString('fh_r') ?? '';
    lang = _prefs!.getString('fh_lang') ?? 'en';
    S.loc = lang;
    reminderOn = _prefs!.getBool('fh_remind') ?? false;
    _queue = (_prefs!.getString('fh_q') ?? '[]').let((s) =>
        (jsonDecode(s) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList());
    try {
      final r = await http.get(Uri.parse('$apiUrl/api/model')).timeout(const Duration(seconds: 8));
      if (r.statusCode == 200) model = ModelInfo.fromJson(jsonDecode(r.body));
    } catch (_) {}
  }

  /// Back stack for `go()` navigation — tab switches reset it, everything
  /// else pushes so FHBack can return to wherever the user actually came from.
  final List<Screen> _backStack = [];

  void go(Screen s, {int d = 1, bool tab = false}) {
    if (tab) {
      _backStack.clear();
    } else if (screen != s && screen != Screen.splash) {
      _backStack.add(screen);
    }
    dir = d;
    screen = s;
    notifyListeners();
  }

  void back() {
    if (_backStack.isEmpty) return;
    dir = -1;
    screen = _backStack.removeLast();
    notifyListeners();
  }

  /// Pop to the previous screen, or fall back when the stack is empty
  /// (deep link, app restart, tab root).
  void backOr(Screen fallback) {
    if (_backStack.isEmpty) {
      go(fallback, d: -1);
    } else {
      back();
    }
  }

  // ---------- HTTP ----------
  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (token.isNotEmpty) 'Authorization': 'Bearer $token',
      };

  // Render's free tier can take ~50s to wake from sleep, so allow generous
  // timeouts and retry once before reporting the server unreachable.
  Future<http.Response> _send(String path, Map<String, dynamic>? body, String? method) async {
    final uri = Uri.parse('$apiUrl/api$path');
    Future<http.Response> once() {
      if (method == 'DELETE') return http.delete(uri, headers: _headers).timeout(const Duration(seconds: 60));
      if (body != null) return http.post(uri, headers: _headers, body: jsonEncode(body)).timeout(const Duration(seconds: 60));
      return http.get(uri, headers: _headers).timeout(const Duration(seconds: 60));
    }
    try {
      return await once();
    } catch (_) {
      await Future.delayed(const Duration(seconds: 3));
      return once();
    }
  }

  Future<Map<String, dynamic>> api(String path,
      [Map<String, dynamic>? body, String? method]) async {
    http.Response r;
    try {
      r = await _send(path, body, method);
      // Access tokens live 12h; silently rotate via the 3-day refresh token once.
      if (r.statusCode == 401 && path != '/auth/refresh' && path != '/auth/login' &&
          path != '/auth/register' && path != '/auth/forgot' && path != '/auth/reset' &&
          refresh.isNotEmpty && await _refresh()) {
        r = await _send(path, body, method);
      }
    } catch (e) {
      throw ApiOffline('Cannot reach the server — it may be waking up. Check your connection and try again.');
    }
    Map<String, dynamic> d;
    try {
      d = jsonDecode(r.body) as Map<String, dynamic>;
    } catch (_) {
      d = {};
    }
    if (r.statusCode == 401 && path != '/auth/login' && path != '/auth/register') logout();
    if (r.statusCode >= 400) throw ApiError(d['error']?.toString() ?? S.t('somethingWrong'), r.statusCode);
    return d;
  }

  /// Exchanges the refresh token for a new access+refresh pair. Returns false
  /// when the 3-day window has passed — the user is logged out automatically.
  Future<bool> _refresh() async {
    try {
      final uri = Uri.parse('$apiUrl/api/auth/refresh');
      final r = await http.post(uri, headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'refresh': refresh})).timeout(const Duration(seconds: 60));
      if (r.statusCode != 200) return false;
      final d = jsonDecode(r.body) as Map<String, dynamic>;
      token = d['token'] ?? '';
      refresh = d['refresh'] ?? refresh;
      _prefs?.setString('fh_t', token);
      _prefs?.setString('fh_r', refresh);
      return token.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> clinics({String state = '', double? lat, double? lng}) async {
    final q = <String>[];
    if (state.isNotEmpty) q.add('state=${Uri.encodeComponent(state)}');
    if (lat != null && lng != null) q.add('lat=$lat&lng=$lng');
    final r = await api('/clinics${q.isEmpty ? '' : '?${q.join('&')}'}');
    return r;
  }

  // ---------- AI assistant + messaging ----------
  Future<String> aiChat(List<Map<String, String>> messages) async {
    final r = await api('/ai/chat', {'messages': messages});
    return '${r['reply'] ?? ''}';
  }

  Future<List<Map<String, dynamic>>> messageThreads() async {
    final r = await api('/messages/threads');
    return (r['threads'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<List<Map<String, dynamic>>> thread(String userId) async {
    final r = await api('/messages/$userId');
    return (r['messages'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  Future<void> sendMessage(String to, String text) => api('/messages', {'to': to, 'text': text});

  // ---------- auth ----------
  Future<void> login(String email, String password) async {
    final r = await api('/auth/login', {'email': email, 'password': password});
    _setSession(r);
    await _syncQueue();
    _routeHome();
  }

  Future<void> socialLogin(String provider, String idToken) async {
    final r = await api('/auth/social', {'provider': provider, 'idToken': idToken});
    _setSession(r);
    await _syncQueue();
    _routeHome();
  }

  Future<void> register(Map<String, dynamic> body) async {
    final r = await api('/auth/register', body);
    _setSession(r);
    _routeHome();
  }

  void _setSession(Map<String, dynamic> r) {
    token = r['token'] ?? '';
    refresh = r['refresh'] ?? '';
    user = Map<String, dynamic>.from(r['user'] ?? {});
    _prefs?.setString('fh_t', token);
    _prefs?.setString('fh_r', refresh);
    if (r['assessment'] != null) result = Map<String, dynamic>.from(r['assessment'] as Map);
  }

  void _routeHome() {
    _backStack.clear();
    if (user?['role'] == 'clinician') {
      go(Screen.clinicianHome);
    } else {
      go(Screen.patientHome);
      _syncQueue();
    }
  }

  Future<void> restore() async {
    if (token.isEmpty) return;
    try {
      final r = await api('/me');
      user = Map<String, dynamic>.from(r['user'] ?? {});
      _routeHome();
    } catch (_) {
      logout();
    }
  }

  void logout() {
    _backStack.clear();
    _meCache = null;
    _diaryCache.clear();
    final rt = refresh;
    token = '';
    refresh = '';
    user = null;
    _prefs?.remove('fh_t');
    _prefs?.remove('fh_r');
    if (rt.isNotEmpty) {
      http.post(Uri.parse('$apiUrl/api/auth/logout'),
          headers: {'Content-Type': 'application/json'}, body: jsonEncode({'refresh': rt})).ignore();
    }
    go(Screen.login, d: -1);
  }

  /// Dashboard check-in: short monthly form once a baseline exists,
  /// otherwise the full questionnaire for first-timers.
  void startCheckin() {
    if (lastAnswers?.isNotEmpty ?? false) {
      go(Screen.checkin);
    } else {
      answers = {}; quizStep = 1; quizRun++; go(Screen.quiz);
    }
  }

  // ---------- assessments / offline queue ----------
  Future<void> submitCheckin(Map<String, dynamic> body) async {
    try {
      final r = await api('/assessments', {'answers': body});
      result = Map<String, dynamic>.from(r['assessment'] ?? {});
      _invalidate();
    } on ApiOffline {
      if (model != null) {
        _queue.add(Map<String, dynamic>.from(body));
        _saveQueue();
        result = model!.localScore(body);
      } else {
        rethrow;
      }
    }
  }

  void _saveQueue() => _prefs?.setString('fh_q', jsonEncode(_queue));

  Future<void> _syncQueue() async {
    if (_queue.isEmpty || token.isEmpty) return;
    final pending = List<Map<String, dynamic>>.from(_queue);
    try {
      for (final a in pending) {
        await api('/assessments', {'answers': a});
      }
      _queue.clear();
      _saveQueue();
      _toast(S.t('offlineSynced'));
    } catch (_) {}
  }

  Future<void> syncNow() => _syncQueue();

  // ---------- profile ----------
  Future<void> saveProfile(Map<String, dynamic> b) async {
    final r = await api('/profile', b);
    user = Map<String, dynamic>.from(r['user'] ?? user ?? {});
    _meCache = null;
    notifyListeners();
  }

  Future<void> changePassword(String current, String password) =>
      api('/auth/change', {'current': current, 'password': password});

  Future<void> deleteAccount(String password) async {
    await api('/account', {'password': password}, 'DELETE');
    logout();
  }

  // ---------- diary ----------
  Future<List<Map<String, dynamic>>> diary({int days = 120}) async {
    final c = _diaryCache[days];
    if (c != null && DateTime.now().difference(c.$2).inSeconds < 20) return c.$1;
    final r = await api('/diary?days=$days');
    final list = (r['entries'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    _diaryCache[days] = (list, DateTime.now());
    return list;
  }

  Future<void> saveDiaryEntry(Map<String, dynamic> e) async {
    await api('/diary', e);
    _diaryCache.removeWhere((_, v) => true);
  }

  Future<void> deleteDiaryEntry(String id) async {
    await api('/diary/$id', null, 'DELETE');
    _diaryCache.removeWhere((_, v) => true);
  }

  // Short-lived caches so switching tabs doesn't refetch everything.
  Map<String, dynamic>? _meCache;
  DateTime _meAt = DateTime(0);
  final _diaryCache = <int, (List<Map<String, dynamic>>, DateTime)>{};

  void _invalidate() {
    _meCache = null;
    _diaryCache.clear();
  }

  // ---------- misc ----------
  Future<Map<String, dynamic>> me() async {
    if (_meCache != null && DateTime.now().difference(_meAt).inSeconds < 30) return _meCache!;
    final r = await api('/me');
    _meCache = r;
    _meAt = DateTime.now();
    return r;
  }
  Future<Map<String, dynamic>> clinicianOverview() => api('/clinician/overview');
  Future<Map<String, dynamic>> patientDetail(String id) => api('/clinician/patients/$id');
  Future<void> saveDx(String id, Map<String, dynamic> b) => api('/clinician/patients/$id/diagnosis', b);
  Future<void> saveNote(String id, Map<String, dynamic> b) => api('/clinician/patients/$id/notes', b);
  String resetEmail = '';
  Future<Map<String, dynamic>> forgot(String email) => api('/auth/forgot', {'email': email});
  Future<void> reset(String code, String password) =>
      api('/auth/reset-otp', {'email': resetEmail, 'code': code, 'password': password});

  Future<Uint8List> exportCsv() async {
    final uri = Uri.parse('$apiUrl/api/clinician/export.csv');
    final r = await http.get(uri, headers: {'Authorization': 'Bearer $token'}).timeout(const Duration(seconds: 30));
    if (r.statusCode != 200) throw ApiError(S.t('exportFailed'), r.statusCode);
    return r.bodyBytes;
  }

  void setLang(String l) {
    lang = l;
    S.loc = l;
    _prefs?.setString('fh_lang', l);
    notifyListeners();
  }

  void setReminder(bool on) {
    reminderOn = on;
    _prefs?.setBool('fh_remind', on);
    notifyListeners();
  }

  void _toast(String msg) => toastController.add(msg);

  /// Screens call this to show a toast; wired to an overlay in main.dart.
  static final toastController = ToastBus();
}

class ToastBus {
  final _c = <void Function(String)>[];
  void add(String m) => _c.toList().forEach((f) => f(m));
  void listen(void Function(String) f) => _c.add(f);
}

class ApiError implements Exception {
  final String message;
  final int status;
  ApiError(this.message, this.status);
  @override
  String toString() => message;
}

class ApiOffline implements Exception {
  final String message;
  ApiOffline(this.message);
  @override
  String toString() => message;
}

extension<T> on T {
  R let<R>(R Function(T) f) => f(this);
}
