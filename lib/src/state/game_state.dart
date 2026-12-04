import 'package:flutter/foundation.dart';

import '../models/game_models.dart';
import '../models/process_models.dart';
import '../services/game_mode_service.dart';
import '../services/process_service.dart';
import '../services/store.dart';

/// Game Mode bo'limining holati: nishonlar, topilganlar va bo'shatish.
class GameMode extends ChangeNotifier {
  GameMode(this._store) {
    targets = _store.loadGameTargets();
  }

  final Store _store;

  List<GameTarget> targets = [];
  List<TargetHit> hits = const [];
  MemoryStats memory = MemoryStats.empty;

  bool scanning = false;
  bool boosting = false;

  /// Bo'shatish paytida ko'rsatiladigan qadam nomi.
  String phase = '';

  BoostResult? result;
  DateTime? lastScan;

  // ------------------------------------------------------------- hisoblar

  TargetHit hitFor(GameTarget t) => hits.firstWhere(
    (h) => h.target.id == t.id,
    orElse: () => TargetHit(target: t, procs: const []),
  );

  /// Yoqilgan va haqiqatda topilgan nishonlar.
  List<TargetHit> get chosen => [
    for (final h in hits)
      if (h.target.enabled && h.found) h,
  ];

  int get foundTargets => hits.where((h) => h.found).length;
  int get foundProcs => hits.fold(0, (a, h) => a + h.count);
  int get chosenProcs => chosen.fold(0, (a, h) => a + h.count);
  int get chosenBytes => chosen.fold(0, (a, h) => a + h.memoryBytes);
  bool get canBoost => !boosting && !scanning && chosen.isNotEmpty;

  // ------------------------------------------------------------- skanerlash

  Future<void> refresh() async {
    if (scanning) return;
    scanning = true;
    notifyListeners();
    final procs = await GameModeService.snapshot();
    hits = GameModeService.match(targets, procs);
    memory = await ProcessService.memory();
    lastScan = DateTime.now();
    scanning = false;
    notifyListeners();
  }

  // --------------------------------------------------------------- tanlov

  Future<void> setEnabled(GameTarget t, bool value) async {
    t.enabled = value;
    notifyListeners();
    await _store.saveGameTargets(targets);
  }

  /// Topilganlarning hammasini belgilaydi (topilmaganlarga tegmaydi).
  Future<void> selectAllFound() async {
    for (final h in hits) {
      if (h.found) h.target.enabled = true;
    }
    notifyListeners();
    await _store.saveGameTargets(targets);
  }

  Future<void> clearSelection() async {
    for (final t in targets) {
      t.enabled = false;
    }
    notifyListeners();
    await _store.saveGameTargets(targets);
  }

  Future<void> addCustom({
    required String title,
    required String pattern,
    required TargetKind kind,
    String? appName,
  }) async {
    targets.add(
      GameTarget(
        id: 'custom-${DateTime.now().microsecondsSinceEpoch}',
        title: title.trim(),
        hint: kind == TargetKind.app
            ? 'O\'zingiz qo\'shgan ilova'
            : 'O\'zingiz qo\'shgan qoida',
        pattern: pattern.trim(),
        kind: kind,
        appName: kind == TargetKind.app
            ? ((appName ?? '').trim().isEmpty ? title.trim() : appName!.trim())
            : null,
      ),
    );
    notifyListeners();
    await _store.saveGameTargets(targets);
    await refresh();
  }

  Future<void> removeCustom(GameTarget t) async {
    if (t.builtIn) return;
    targets.removeWhere((x) => x.id == t.id);
    hits = [
      for (final h in hits)
        if (h.target.id != t.id) h,
    ];
    notifyListeners();
    await _store.saveGameTargets(targets);
  }

  // ------------------------------------------------------------ bo'shatish

  /// Tanlanganlarni yopadi: avval ilovalar (chiroyli), keyin fon jarayonlari.
  Future<void> boost() async {
    if (!canBoost) return;
    final list = chosen;
    boosting = true;
    result = null;
    phase = 'Tayyorlanmoqda...';
    notifyListeners();

    final before = memory.total == 0 ? await ProcessService.memory() : memory;
    final closed = <String>[];
    final failures = <String, String>{};
    final closedPids = <int>{};

    // 1) Ilovalar — saqlanmagan ish uchun ilovaning o'zi so'raydi.
    for (final h in list.where((h) => h.target.kind == TargetKind.app)) {
      phase = '${h.target.title} yopilmoqda...';
      notifyListeners();
      final ok = await GameModeService.quitApp(
        h.target.appName ?? h.target.title,
        h.target.pattern,
      );
      if (ok) {
        closed.add(h.target.title);
        closedPids.addAll(h.pids);
      } else {
        failures[h.target.title] =
            'Hali ochiq — saqlanmagan fayl bo\'lishi mumkin, qo\'lda yoping';
      }
    }

    // 2) Fon jarayonlari — hammasiga bir yo'la TERM, qolganiga KILL.
    final daemons = [
      for (final h in list)
        if (h.target.kind == TargetKind.daemon) h,
    ];
    if (daemons.isNotEmpty) {
      phase = 'Fon jarayonlari to\'xtatilmoqda...';
      notifyListeners();
      final all = <int>{for (final h in daemons) ...h.pids}.toList();
      final left = (await GameModeService.stopProcesses(all)).toSet();
      for (final h in daemons) {
        final stuck = h.pids.where(left.contains).length;
        if (stuck == 0) {
          closed.add(h.target.title);
          closedPids.addAll(h.pids);
        } else {
          failures[h.target.title] = '$stuck ta jarayon yopilmadi';
          closedPids.addAll(h.pids.where((p) => !left.contains(p)));
        }
      }
    }

    phase = 'RAM o\'lchanmoqda...';
    notifyListeners();
    final after = await GameModeService.settleAndMeasure();
    memory = after;
    result = BoostResult(
      at: DateTime.now(),
      before: before,
      after: after,
      closed: closed,
      closedProcs: closedPids.length,
      failures: failures,
    );
    boosting = false;
    phase = '';
    notifyListeners();
    await refresh();
  }

  void dismissResult() {
    result = null;
    notifyListeners();
  }
}
