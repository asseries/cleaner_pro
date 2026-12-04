import 'dart:io';

/// Jarayonning turi — ro'yxatni filtrlash uchun.
enum ProcKind {
  app('Ilova'),
  background('Fon jarayoni'),
  system('Tizim');

  const ProcKind(this.title);
  final String title;
}

/// `ps` dan olingan bitta jarayon.
class ProcInfo {
  ProcInfo({
    required this.pid,
    required this.ppid,
    required this.user,
    required this.executable,
    required this.name,
    required this.appName,
    required this.kind,
    required this.cpu,
    required this.cpuSeconds,
    required this.memoryBytes,
    required this.state,
    required this.protectedReason,
  });

  final int pid;
  final int ppid;
  final String user;

  /// To'liq yo'l — `/Applications/Foo.app/Contents/MacOS/Foo`.
  final String executable;

  /// Ko'rsatiladigan nom.
  final String name;

  /// Agar jarayon `.app` ichida bo'lsa — ilova nomi.
  final String? appName;

  final ProcKind kind;

  /// Oxirgi ikki o'lchov orasidagi haqiqiy CPU foizi.
  final double cpu;

  /// Boshlanganidan beri jami CPU vaqti (soniya).
  final double cpuSeconds;

  /// RSS — RAM'da egallagan joy.
  final int memoryBytes;

  /// `ps stat` — R, S, Z, ...
  final String state;

  /// Bo'sh bo'lmasa — bu jarayonni tugatib bo'lmaydi, sabab shu.
  final String? protectedReason;

  bool get isProtected => protectedReason != null;
  bool get isZombie => state.startsWith('Z');

  /// Guruhlaganda bir qatorga tushadigan kalit.
  String get groupKey => appName ?? name;
}

/// Bir ilovaga tegishli jarayonlar (masalan Chrome + uning helper'lari).
class ProcGroup {
  ProcGroup({required this.key, required this.members});

  final String key;
  final List<ProcInfo> members;

  ProcInfo get lead => members.first;
  ProcKind get kind => lead.kind;
  int get memoryBytes => members.fold(0, (a, p) => a + p.memoryBytes);
  double get cpu => members.fold(0.0, (a, p) => a + p.cpu);
  bool get allProtected => members.every((p) => p.isProtected);
  List<int> get pids => [for (final p in members) p.pid];
}

/// `vm_stat` va `sysctl` dan olingan RAM manzarasi.
class MemoryStats {
  const MemoryStats({
    required this.total,
    required this.app,
    required this.wired,
    required this.compressed,
    required this.cachedFiles,
    required this.free,
    required this.swapUsed,
    required this.swapTotal,
  });

  final int total;
  final int app;
  final int wired;
  final int compressed;
  final int cachedFiles;
  final int free;
  final int swapUsed;
  final int swapTotal;

  int get used => app + wired + compressed;

  /// 0..1 — Activity Monitor'dagi "Memory Pressure" ga yaqin ko'rsatkich.
  double get pressure =>
      total == 0 ? 0 : ((wired + compressed) / total).clamp(0.0, 1.0);

  static const empty = MemoryStats(
    total: 0,
    app: 0,
    wired: 0,
    compressed: 0,
    cachedFiles: 0,
    free: 0,
    swapUsed: 0,
    swapTotal: 0,
  );
}

/// Avtomatik tugatish qoidasi — Activity Monitor'da yo'q, bizda bor.
///
/// Har o'lchovda mos kelgan jarayon hisoblanadi; [sustainSeconds] davomida
/// uzluksiz mos kelsa tugatiladi. Faqat o'z foydalanuvchingizning himoyalanmagan
/// jarayonlariga tegadi.
class AutoKillRule {
  AutoKillRule({
    required this.id,
    this.enabled = true,
    this.namePattern = '',
    this.minMemoryMB = 0,
    this.minCpu = 0,
    this.sustainSeconds = 30,
    this.force = false,
  });

  final String id;
  bool enabled;
  String namePattern;
  int minMemoryMB;
  double minCpu;
  int sustainSeconds;
  bool force;

  /// Kamida bitta shart bo'lmasa qoida hech qachon ishlamaydi.
  bool get isUsable =>
      namePattern.trim().isNotEmpty || minMemoryMB > 0 || minCpu > 0;

  String get summary {
    final parts = <String>[
      if (namePattern.trim().isNotEmpty) '"${namePattern.trim()}"',
      if (minMemoryMB > 0) '≥ $minMemoryMB MB',
      if (minCpu > 0) '≥ ${minCpu.toStringAsFixed(0)}% CPU',
    ];
    if (parts.isEmpty) return 'Shart yo\'q — ishlamaydi';
    return '${parts.join(' · ')} → $sustainSeconds s';
  }

  bool matches(ProcInfo p) {
    if (!enabled || !isUsable) return false;
    if (namePattern.trim().isNotEmpty) {
      final q = namePattern.trim().toLowerCase();
      final hit =
          p.name.toLowerCase().contains(q) ||
          (p.appName?.toLowerCase().contains(q) ?? false);
      if (!hit) return false;
    }
    if (minMemoryMB > 0 && p.memoryBytes < minMemoryMB * 1024 * 1024) {
      return false;
    }
    if (minCpu > 0 && p.cpu < minCpu) return false;
    return true;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'enabled': enabled,
    'namePattern': namePattern,
    'minMemoryMB': minMemoryMB,
    'minCpu': minCpu,
    'sustainSeconds': sustainSeconds,
    'force': force,
  };

  static AutoKillRule fromJson(Map<String, dynamic> j) => AutoKillRule(
    id: j['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
    enabled: j['enabled'] as bool? ?? true,
    namePattern: j['namePattern'] as String? ?? '',
    minMemoryMB: (j['minMemoryMB'] as num?)?.toInt() ?? 0,
    minCpu: (j['minCpu'] as num?)?.toDouble() ?? 0,
    sustainSeconds: (j['sustainSeconds'] as num?)?.toInt() ?? 30,
    force: j['force'] as bool? ?? false,
  );

  AutoKillRule copy() => AutoKillRule(
    id: id,
    enabled: enabled,
    namePattern: namePattern,
    minMemoryMB: minMemoryMB,
    minCpu: minCpu,
    sustainSeconds: sustainSeconds,
    force: force,
  );
}

/// Tugatishlar tarixi — avtomatik va qo'lda.
class KillLogEntry {
  KillLogEntry({
    required this.at,
    required this.name,
    required this.pid,
    required this.memoryBytes,
    required this.reason,
    required this.ok,
    this.error,
  });

  final DateTime at;
  final String name;
  final int pid;
  final int memoryBytes;
  final String reason;
  final bool ok;
  final String? error;
}

/// Ro'yxat filtri.
enum ProcFilter {
  all('Hammasi'),
  apps('Ilovalar'),
  background('Fon'),
  system('Tizim'),
  mine('Meniki');

  const ProcFilter(this.title);
  final String title;
}

/// Saralash ustuni.
enum ProcSort {
  memory('Xotira'),
  cpu('CPU'),
  name('Nom'),
  pid('PID');

  const ProcSort(this.title);
  final String title;
}

/// Joriy foydalanuvchi nomi — "Meniki" filtri va avtomatik qoidalar uchun.
final String currentUser =
    Platform.environment['USERNAME'] ??
    Platform.environment['USER'] ??
    Platform.environment['LOGNAME'] ??
    '';
