import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/game_models.dart';
import '../models/models.dart';
import '../models/process_models.dart';
import 'cleaner.dart';

/// Sozlamalar va loyiha ro'yxatini saqlaydi — ilova yopilib ochilsa ham eslab
/// qoladi.
class Store {
  Store._(this._prefs);

  static const _kProjects = 'projects.v1';
  static const _kMode = 'clean_mode.v1';
  static const _kTotalFreed = 'total_freed.v1';
  static const _kLargeRoots = 'large_roots.v1';
  static const _kLargeMinBytes = 'large_min_bytes.v1';
  static const _kLargeMinAge = 'large_min_age_days.v1';
  static const _kProcRules = 'proc_rules.v1';
  static const _kProcLive = 'proc_live.v1';
  static const _kProcInterval = 'proc_interval_ms.v1';
  static const _kProcGrouped = 'proc_grouped.v1';
  static const _kProcAuto = 'proc_auto_enabled.v1';
  static const _kGameEnabled = 'game_enabled.v1';
  static const _kGameCustom = 'game_custom.v1';

  final SharedPreferences _prefs;

  static Future<Store> open() async =>
      Store._(await SharedPreferences.getInstance());

  List<ProjectEntry> loadProjects() {
    final raw = _prefs.getString(_kProjects);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => ProjectEntry.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveProjects(List<ProjectEntry> projects) => _prefs.setString(
    _kProjects,
    jsonEncode(projects.map((p) => p.toJson()).toList()),
  );

  CleanMode loadMode() => _prefs.getString(_kMode) == 'permanent'
      ? CleanMode.permanent
      : CleanMode.toTrash;

  Future<void> saveMode(CleanMode mode) => _prefs.setString(
    _kMode,
    mode == CleanMode.permanent ? 'permanent' : 'trash',
  );

  int loadTotalFreed() => _prefs.getInt(_kTotalFreed) ?? 0;

  Future<void> addFreed(int bytes) =>
      _prefs.setInt(_kTotalFreed, loadTotalFreed() + bytes);

  List<String> loadLargeRoots() =>
      _prefs.getStringList(_kLargeRoots) ?? const [];

  Future<void> saveLargeRoots(List<String> roots) =>
      _prefs.setStringList(_kLargeRoots, roots);

  int loadLargeMinBytes() =>
      _prefs.getInt(_kLargeMinBytes) ?? 200 * 1024 * 1024;

  Future<void> saveLargeMinBytes(int bytes) =>
      _prefs.setInt(_kLargeMinBytes, bytes);

  int loadLargeMinAgeDays() => _prefs.getInt(_kLargeMinAge) ?? 90;

  Future<void> saveLargeMinAgeDays(int days) =>
      _prefs.setInt(_kLargeMinAge, days);

  // ------------------------------------------------------------- jarayonlar

  List<AutoKillRule> loadRules() {
    final raw = _prefs.getString(_kProcRules);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List<dynamic>)
          .map((e) => AutoKillRule.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveRules(List<AutoKillRule> rules) => _prefs.setString(
    _kProcRules,
    jsonEncode(rules.map((r) => r.toJson()).toList()),
  );

  bool loadProcLive() => _prefs.getBool(_kProcLive) ?? true;
  Future<void> saveProcLive(bool v) => _prefs.setBool(_kProcLive, v);

  int loadProcIntervalMs() => _prefs.getInt(_kProcInterval) ?? 2000;
  Future<void> saveProcIntervalMs(int ms) => _prefs.setInt(_kProcInterval, ms);

  bool loadProcGrouped() => _prefs.getBool(_kProcGrouped) ?? true;
  Future<void> saveProcGrouped(bool v) => _prefs.setBool(_kProcGrouped, v);

  bool loadAutoKill() => _prefs.getBool(_kProcAuto) ?? false;
  Future<void> saveAutoKill(bool v) => _prefs.setBool(_kProcAuto, v);

  // ------------------------------------------------------------- Game Mode

  /// Tayyor nishonlar + foydalanuvchi qo'shganlari. Tayyorlarining faqat
  /// yoqilgan/o'chirilgan holati saqlanadi, ro'yxatning o'zi koddan keladi —
  /// shunda yangi versiyada qo'shilgan nishonlar ham chiqadi.
  List<GameTarget> loadGameTargets() {
    var flags = const <String, dynamic>{};
    try {
      flags =
          jsonDecode(_prefs.getString(_kGameEnabled) ?? '{}')
              as Map<String, dynamic>;
    } catch (_) {
      /* buzilgan bo'lsa standart holat */
    }
    final out = [
      for (final t in GameTarget.builtIns())
        t.copyWith(enabled: flags[t.id] as bool? ?? t.enabled),
    ];
    try {
      final raw = jsonDecode(_prefs.getString(_kGameCustom) ?? '[]') as List;
      for (final e in raw) {
        out.add(GameTarget.fromJson(e as Map<String, dynamic>));
      }
    } catch (_) {
      /* buzilgan bo'lsa qo'shimchalarsiz */
    }
    return out;
  }

  Future<void> saveGameTargets(List<GameTarget> targets) async {
    await _prefs.setString(
      _kGameEnabled,
      jsonEncode({
        for (final t in targets)
          if (t.builtIn) t.id: t.enabled,
      }),
    );
    await _prefs.setString(
      _kGameCustom,
      jsonEncode([
        for (final t in targets)
          if (!t.builtIn) t.toJson(),
      ]),
    );
  }
}
