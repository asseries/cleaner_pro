import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/process_models.dart';
import '../services/process_service.dart';
import '../services/store.dart';

/// Ro'yxatdagi bitta qator — guruh sarlavhasi yoki alohida jarayon.
class ProcRow {
  ProcRow.group(this.group, {required this.expanded})
    : proc = group!.lead,
      isChild = false;
  ProcRow.single(this.proc) : group = null, expanded = false, isChild = false;
  ProcRow.child(this.proc) : group = null, expanded = false, isChild = true;

  final ProcGroup? group;
  final ProcInfo proc;
  final bool expanded;
  final bool isChild;

  bool get isGroup => group != null;

  /// Qatorning barcha pid'lari — guruh bo'lsa hammasi.
  List<int> get pids => group?.pids ?? [proc.pid];

  int get memoryBytes => group?.memoryBytes ?? proc.memoryBytes;
  double get cpu => group?.cpu ?? proc.cpu;
  String get title => group?.key ?? proc.name;
}

/// Tugatish natijasi — UI shu asosda xabar ko'rsatadi.
class KillOutcome {
  KillOutcome({
    required this.killed,
    required this.freedBytes,
    required this.failures,
    required this.needAdmin,
  });

  final int killed;
  final int freedBytes;

  /// pid -> sabab.
  final Map<int, String> failures;

  /// Ruxsat yetmagani uchun tugamagan jarayonlar.
  final List<int> needAdmin;
}

/// Jarayonlar bo'limining butun holati: jonli o'lchov, filtr, saralash,
/// tanlov, avtomatik qoidalar va tarix.
class ProcessMonitor extends ChangeNotifier {
  ProcessMonitor(this._store) {
    live = _store.loadProcLive();
    intervalMs = _store.loadProcIntervalMs();
    grouped = _store.loadProcGrouped();
    autoKillEnabled = _store.loadAutoKill();
    rules = _store.loadRules();
    // Avtomatika yoqilgan bo'lsa ilova ochilishi bilan kuzatib turadi.
    if (autoKillEnabled) {
      refresh();
      _restartTimer();
    }
  }

  final Store _store;
  final _service = ProcessService();

  List<ProcInfo> procs = const [];
  MemoryStats memory = MemoryStats.empty;
  DateTime? lastRefresh;
  bool loading = false;

  // ------------------------------------------------------------- sozlamalar

  bool live = true;
  int intervalMs = 2000;
  bool grouped = true;
  bool autoKillEnabled = false;
  List<AutoKillRule> rules = [];

  // ------------------------------------------------------------ ko'rinish

  String query = '';
  ProcFilter filter = ProcFilter.all;
  ProcSort sort = ProcSort.memory;
  bool descending = true;
  final Set<int> selected = {};
  final Set<String> _expanded = {};

  /// Avtomatik va qo'lda tugatishlar tarixi (eng yangisi birinchi).
  final List<KillLogEntry> log = [];

  /// Smart belgilash chegaralari.
  static const smartMemoryBytes = 500 * 1024 * 1024;
  static const smartCpu = 50.0;

  Timer? _timer;
  bool _busy = false;

  /// Jarayonlar sahifasi ochiqmi.
  bool _pageOpen = false;

  // ------------------------------------------------------------------ jonli

  void start() {
    _pageOpen = true;
    refresh();
    _restartTimer();
  }

  /// Sahifadan chiqilganda chaqiriladi. Avtomatik qoidalar yoqilgan bo'lsa
  /// o'lchov fonda davom etadi — aks holda qoidalar faqat siz shu sahifaga
  /// qaraganingizda ishlagan bo'lardi.
  void stop() {
    _pageOpen = false;
    _restartTimer();
  }

  bool get _shouldTick => (live && _pageOpen) || autoKillEnabled;

  void _restartTimer() {
    _timer?.cancel();
    _timer = null;
    if (!_shouldTick) return;
    _timer = Timer.periodic(
      Duration(milliseconds: intervalMs),
      (_) => refresh(),
    );
  }

  Future<void> setLive(bool v) async {
    live = v;
    await _store.saveProcLive(v);
    _restartTimer();
    notifyListeners();
  }

  Future<void> setInterval(int ms) async {
    intervalMs = ms;
    await _store.saveProcIntervalMs(ms);
    _restartTimer();
    notifyListeners();
  }

  Future<void> setGrouped(bool v) async {
    grouped = v;
    await _store.saveProcGrouped(v);
    notifyListeners();
  }

  Future<void> refresh() async {
    if (_busy) return;
    _busy = true;
    if (procs.isEmpty) {
      loading = true;
      notifyListeners();
    }
    try {
      final list = await _service.list();
      final mem = await ProcessService.memory();
      procs = list;
      memory = mem;
      lastRefresh = DateTime.now();
      // Yo'q bo'lgan jarayonlar tanlovda qolmasin.
      final alive = {for (final p in list) p.pid};
      selected.removeWhere((pid) => !alive.contains(pid));
      await _applyRules();
    } finally {
      loading = false;
      _busy = false;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------------ filtr

  void setQuery(String q) {
    query = q;
    notifyListeners();
  }

  void setFilter(ProcFilter f) {
    filter = f;
    notifyListeners();
  }

  /// Bir ustunni ikkinchi marta bosish yo'nalishni almashtiradi.
  void setSort(ProcSort s) {
    if (sort == s) {
      descending = !descending;
    } else {
      sort = s;
      descending = s != ProcSort.name;
    }
    notifyListeners();
  }

  void toggleExpanded(String key) {
    if (!_expanded.remove(key)) _expanded.add(key);
    notifyListeners();
  }

  bool isExpanded(String key) => _expanded.contains(key);

  List<ProcInfo> get _visibleProcs {
    final q = query.trim().toLowerCase();
    return [
      for (final p in procs)
        if (_passesFilter(p) && (q.isEmpty || _matchesQuery(p, q))) p,
    ];
  }

  bool _passesFilter(ProcInfo p) => switch (filter) {
    ProcFilter.all => true,
    ProcFilter.apps => p.kind == ProcKind.app,
    ProcFilter.background => p.kind == ProcKind.background,
    ProcFilter.system => p.kind == ProcKind.system,
    ProcFilter.mine => p.user == currentUser,
  };

  bool _matchesQuery(ProcInfo p, String q) =>
      p.name.toLowerCase().contains(q) ||
      p.executable.toLowerCase().contains(q) ||
      '${p.pid}'.contains(q);

  /// Ekranga chiqadigan qatorlar — guruhlangan yoki tekis ro'yxat.
  List<ProcRow> get rows {
    final visible = _visibleProcs;
    if (!grouped) {
      final sorted = [...visible]..sort(_compareProcs);
      return [for (final p in sorted) ProcRow.single(p)];
    }

    final byKey = <String, List<ProcInfo>>{};
    for (final p in visible) {
      byKey.putIfAbsent(p.groupKey, () => []).add(p);
    }
    final groups = <ProcGroup>[];
    for (final e in byKey.entries) {
      final members = [...e.value]
        ..sort((a, b) => b.memoryBytes.compareTo(a.memoryBytes));
      groups.add(ProcGroup(key: e.key, members: members));
    }
    groups.sort(_compareGroups);

    final out = <ProcRow>[];
    for (final g in groups) {
      if (g.members.length == 1) {
        out.add(ProcRow.single(g.lead));
        continue;
      }
      final open = _expanded.contains(g.key);
      out.add(ProcRow.group(g, expanded: open));
      if (open) {
        for (final m in g.members) {
          out.add(ProcRow.child(m));
        }
      }
    }
    return out;
  }

  int _compareProcs(ProcInfo a, ProcInfo b) {
    final r = switch (sort) {
      ProcSort.memory => a.memoryBytes.compareTo(b.memoryBytes),
      ProcSort.cpu => a.cpu.compareTo(b.cpu),
      ProcSort.name => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      ProcSort.pid => a.pid.compareTo(b.pid),
    };
    return descending ? -r : r;
  }

  int _compareGroups(ProcGroup a, ProcGroup b) {
    final r = switch (sort) {
      ProcSort.memory => a.memoryBytes.compareTo(b.memoryBytes),
      ProcSort.cpu => a.cpu.compareTo(b.cpu),
      ProcSort.name => a.key.toLowerCase().compareTo(b.key.toLowerCase()),
      ProcSort.pid => a.lead.pid.compareTo(b.lead.pid),
    };
    return descending ? -r : r;
  }

  // ----------------------------------------------------------------- tanlov

  bool isSelected(int pid) => selected.contains(pid);

  void toggle(List<int> pids, bool value) {
    if (value) {
      selected.addAll(pids);
    } else {
      selected.removeAll(pids);
    }
    notifyListeners();
  }

  void clearSelection() {
    selected.clear();
    notifyListeners();
  }

  /// Ko'rinib turgan barcha (tugatish mumkin bo'lgan) jarayonlarni belgilaydi.
  void selectAllVisible(bool value) {
    final pids = [
      for (final p in _visibleProcs)
        if (!p.isProtected) p.pid,
    ];
    toggle(pids, value);
  }

  /// Smart belgilash — o'zingizning eng og'ir jarayonlaringiz.
  ///
  /// Tizim xizmatlari, himoyalanganlar va boshqa foydalanuvchining
  /// jarayonlariga tegilmaydi.
  int smartSelect() {
    final pids = <int>[];
    for (final p in procs) {
      if (p.isProtected) continue;
      if (p.user != currentUser) continue;
      if (p.kind == ProcKind.system) continue;
      final heavy =
          p.memoryBytes >= smartMemoryBytes || p.cpu >= smartCpu || p.isZombie;
      if (heavy) pids.add(p.pid);
    }
    selected
      ..clear()
      ..addAll(pids);
    notifyListeners();
    return pids.length;
  }

  int get selectedMemory => procs
      .where((p) => selected.contains(p.pid))
      .fold(0, (a, p) => a + p.memoryBytes);

  List<ProcInfo> get selectedProcs => [
    for (final p in procs)
      if (selected.contains(p.pid)) p,
  ];

  // --------------------------------------------------------------- tugatish

  Future<KillOutcome> killSelected({bool force = false}) =>
      killPids(selected.toList(), force: force, reason: 'Qo\'lda');

  Future<KillOutcome> killPids(
    List<int> pids, {
    bool force = false,
    String reason = 'Qo\'lda',
  }) async {
    final byPid = {for (final p in procs) p.pid: p};
    var killed = 0;
    var freed = 0;
    final failures = <int, String>{};
    final needAdmin = <int>[];

    for (final pid in pids) {
      final info = byPid[pid];
      if (info == null) continue;
      if (info.isProtected) {
        failures[pid] = info.protectedReason!;
        _addLog(info, reason, false, info.protectedReason);
        continue;
      }
      final err = await ProcessService.kill(pid, force: force);
      if (err == null) {
        killed++;
        freed += info.memoryBytes;
        selected.remove(pid);
        _addLog(info, reason, true, null);
      } else {
        failures[pid] = err;
        if (err.contains('administrator')) needAdmin.add(pid);
        _addLog(info, reason, false, err);
      }
    }

    notifyListeners();
    await refresh();
    return KillOutcome(
      killed: killed,
      freedBytes: freed,
      failures: failures,
      needAdmin: needAdmin,
    );
  }

  /// Ruxsat yetmaganlarni administrator huquqi bilan tugatadi (parol so'raladi).
  Future<String?> killAsAdmin(List<int> pids) async {
    final err = await ProcessService.killAsAdmin(pids);
    if (err == null) {
      final byPid = {for (final p in procs) p.pid: p};
      for (final pid in pids) {
        final info = byPid[pid];
        if (info != null) _addLog(info, 'Administrator', true, null);
        selected.remove(pid);
      }
    }
    await refresh();
    return err;
  }

  void _addLog(ProcInfo p, String reason, bool ok, String? error) {
    log.insert(
      0,
      KillLogEntry(
        at: DateTime.now(),
        name: p.name,
        pid: p.pid,
        memoryBytes: p.memoryBytes,
        reason: reason,
        ok: ok,
        error: error,
      ),
    );
    if (log.length > 100) log.removeRange(100, log.length);
  }

  // ------------------------------------------------------- avtomatik qoidalar

  /// "ruleId|pid" -> shart uzluksiz bajarilgan o'lchovlar soni.
  final Map<String, int> _streak = {};

  Future<void> setAutoKill(bool v) async {
    autoKillEnabled = v;
    _streak.clear();
    await _store.saveAutoKill(v);
    _restartTimer();
    notifyListeners();
  }

  Future<void> saveRule(AutoKillRule rule) async {
    final i = rules.indexWhere((r) => r.id == rule.id);
    if (i >= 0) {
      rules[i] = rule;
    } else {
      rules = [...rules, rule];
    }
    _streak.clear();
    await _store.saveRules(rules);
    notifyListeners();
  }

  Future<void> removeRule(String id) async {
    rules = rules.where((r) => r.id != id).toList();
    _streak.removeWhere((k, _) => k.startsWith('$id|'));
    await _store.saveRules(rules);
    notifyListeners();
  }

  Future<void> toggleRule(String id, bool enabled) async {
    for (final r in rules) {
      if (r.id == id) r.enabled = enabled;
    }
    _streak.removeWhere((k, _) => k.startsWith('$id|'));
    await _store.saveRules(rules);
    notifyListeners();
  }

  /// Har o'lchovda qoidalarni baholaydi. Shart [AutoKillRule.sustainSeconds]
  /// davomida uzluksiz bajarilsa — jarayon tugatiladi.
  Future<void> _applyRules() async {
    if (!autoKillEnabled) {
      if (_streak.isNotEmpty) _streak.clear();
      return;
    }
    final active = rules.where((r) => r.enabled && r.isUsable).toList();
    if (active.isEmpty) return;

    final tick = intervalMs / 1000.0;
    final seen = <String>{};
    final victims = <AutoKillRule, List<ProcInfo>>{};

    for (final rule in active) {
      for (final p in procs) {
        // Avtomatika faqat o'z jarayonlaringizga, himoyalanmaganiga tegadi.
        if (p.isProtected || p.user != currentUser) continue;
        if (p.kind == ProcKind.system) continue;
        if (!rule.matches(p)) continue;

        final key = '${rule.id}|${p.pid}';
        seen.add(key);
        final hits = (_streak[key] ?? 0) + 1;
        _streak[key] = hits;
        if (hits * tick >= rule.sustainSeconds) {
          victims.putIfAbsent(rule, () => []).add(p);
          _streak.remove(key);
          seen.remove(key);
        }
      }
    }
    _streak.removeWhere((k, _) => !seen.contains(k));

    for (final e in victims.entries) {
      for (final p in e.value) {
        final err = await ProcessService.kill(p.pid, force: e.key.force);
        _addLog(p, 'Avtomatik · ${e.key.summary}', err == null, err);
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
