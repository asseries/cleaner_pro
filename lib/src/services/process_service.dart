import 'dart:io';
import 'dart:convert';
import 'windows_host.dart';

import '../models/process_models.dart';

/// Tugatilishi taqiqlangan jarayonlar — tizim shular ustida turadi.
class ProcessSafety {
  ProcessSafety._();

  static const _criticalNames = {
    'kernel_task',
    'launchd',
    'WindowServer',
    'loginwindow',
    'logind',
    'systemstats',
    'opendirectoryd',
    'securityd',
    'trustd',
    'configd',
    'powerd',
    'kernelmanagerd',
    'diskarbitrationd',
    'fseventsd',
    'notifyd',
    'distnoted',
    'cfprefsd',
    'coreaudiod',
    'hidd',
    'watchdogd',
    'syslogd',
    'logd',
    'launchservicesd',
    'amfid',
    'mds',
    'mds_stores',
    'nsurlsessiond',
    'SkyLight',
  };

  /// Nega bu jarayonni tugatib bo'lmaydi? `null` — mumkin.
  static String? reasonFor({
    required int procPid,
    required String name,
    required String user,
  }) {
    if (Platform.isWindows) {
      if (procPid <= 4 ||
          [
            'system',
            'registry',
            'smss.exe',
            'csrss.exe',
            'wininit.exe',
            'services.exe',
            'lsass.exe',
            'winlogon.exe',
            'svchost.exe',
            'dwm.exe',
            'fontdrvhost.exe',
            'secure system',
            'memory compression',
          ].contains(name.toLowerCase())) {
        return 'Windows tizim jarayoni';
      }
      if (user.isEmpty || user.toLowerCase() != currentUser.toLowerCase()) {
        return 'Boshqa foydalanuvchi yoki tizim jarayoni';
      }
    }
    if (procPid <= 1) return 'Tizim yadrosi';
    if (procPid == pid) return 'Cleaner Pro\'ning o\'zi';
    if (_criticalNames.contains(name)) return 'Tizim uchun hayotiy muhim';
    if (user == 'root' && name.startsWith('com.apple.')) {
      return 'Apple tizim xizmati';
    }
    return null;
  }
}

/// Jarayonlar ro'yxati, RAM statistikasi va tugatish.
///
/// `ps` ning `%cpu` ustuni jarayonning butun umri bo'yicha o'rtacha qiymat —
/// Activity Monitor'dagi jonli foizga o'xshamaydi. Shuning uchun har o'lchovda
/// jami CPU vaqtining o'zgarishini o'lchab, haqiqiy foizni o'zimiz hisoblaymiz.
class ProcessService {
  final Map<int, _Sample> _prev = {};
  DateTime? _prevAt;

  static final int coreCount = Platform.numberOfProcessors;

  /// Barcha jarayonlar. Xato bo'lsa bo'sh ro'yxat qaytadi.
  Future<List<ProcInfo>> list() async {
    if (Platform.isWindows) return _listWindows();
    final ProcessResult r;
    try {
      r = await Process.run('ps', [
        '-axo',
        'pid=,ppid=,user=,pcpu=,rss=,time=,stat=,comm=',
      ]);
    } catch (_) {
      return const [];
    }
    if (r.exitCode != 0) return const [];

    final now = DateTime.now();
    final elapsed = _prevAt == null
        ? 0.0
        : now.difference(_prevAt!).inMilliseconds / 1000.0;
    final next = <int, _Sample>{};
    final out = <ProcInfo>[];

    for (final line in (r.stdout as String).split('\n')) {
      final m = _psLine.firstMatch(line);
      if (m == null) continue;

      final procPid = int.parse(m.group(1)!);
      final ppid = int.parse(m.group(2)!);
      final user = m.group(3)!;
      final avgCpu = double.tryParse(m.group(4)!) ?? 0;
      final rssKb = int.tryParse(m.group(5)!) ?? 0;
      final cpuSeconds = _parseCpuTime(m.group(6)!);
      final state = m.group(7)!;
      final exe = m.group(8)!.trim();
      if (exe.isEmpty) continue;

      next[procPid] = _Sample(cpuSeconds, exe);

      // Oldingi o'lchov bor va shu pid o'sha jarayon bo'lsa — delta ishonchli.
      final before = _prev[procPid];
      double cpu;
      if (before != null && before.exe == exe && elapsed > 0.2) {
        cpu = ((cpuSeconds - before.cpuSeconds) / elapsed) * 100;
        if (cpu < 0) cpu = 0;
        final cap = 100.0 * coreCount;
        if (cpu > cap) cpu = cap;
      } else {
        cpu = avgCpu;
      }

      final appName = _appNameOf(exe);
      final name = appName ?? exe.split('/').last;
      out.add(
        ProcInfo(
          pid: procPid,
          ppid: ppid,
          user: user,
          executable: exe,
          name: name,
          appName: appName,
          kind: _kindOf(exe: exe, user: user, isApp: appName != null),
          cpu: cpu,
          cpuSeconds: cpuSeconds,
          memoryBytes: rssKb * 1024,
          state: state,
          protectedReason: ProcessSafety.reasonFor(
            procPid: procPid,
            name: name,
            user: user,
          ),
        ),
      );
    }

    _prev
      ..clear()
      ..addAll(next);
    _prevAt = now;
    return out;
  }

  Future<List<ProcInfo>> _listWindows() async {
    final rows = await WindowsHost.processes();
    final now = DateTime.now();
    final elapsed = _prevAt == null
        ? 0.0
        : now.difference(_prevAt!).inMilliseconds / 1000;
    final next = <int, _Sample>{};
    final out = <ProcInfo>[];
    for (final row in rows) {
      final id = row['pid'] as int;
      if (id == 0) continue;
      final name = row['name'] as String;
      final exe = row['exe'] as String? ?? name;
      final identity = '$exe|${row['identity']}';
      final seconds = (row['cpu'] as num).toDouble();
      final prev = _prev[id];
      final cpu = prev == null || prev.exe != identity || elapsed <= 0
          ? 0.0
          : ((seconds - prev.cpuSeconds) / elapsed * 100).clamp(
              0.0,
              100.0 * coreCount,
            );
      final user = row['user'] as String? ?? '';
      final protected = ProcessSafety.reasonFor(
        procPid: id,
        name: name,
        user: user,
      );
      next[id] = _Sample(seconds, identity);
      out.add(
        ProcInfo(
          pid: id,
          ppid: row['ppid'] as int,
          user: user,
          executable: exe,
          name: name,
          appName: row['app'] == true ? name : null,
          kind: protected != null && id != pid
              ? ProcKind.system
              : row['app'] == true
              ? ProcKind.app
              : ProcKind.background,
          cpu: cpu,
          cpuSeconds: seconds,
          memoryBytes: (row['memory'] as num).toInt(),
          state: 'R',
          protectedReason: protected,
        ),
      );
    }
    _prev
      ..clear()
      ..addAll(next);
    _prevAt = now;
    return out;
  }

  static final _psLine = RegExp(
    r'^\s*(\d+)\s+(\d+)\s+(\S+)\s+([\d.]+)\s+(\d+)\s+(\S+)\s+(\S+)\s+(.+)$',
  );

  /// `12:34.56`, `1:02:03` yoki `2-01:02:03` — hammasini soniyaga aylantiradi.
  static double _parseCpuTime(String raw) {
    var s = raw;
    var days = 0;
    final dash = s.indexOf('-');
    if (dash > 0) {
      days = int.tryParse(s.substring(0, dash)) ?? 0;
      s = s.substring(dash + 1);
    }
    final parts = s.split(':');
    var total = days * 86400.0;
    for (final p in parts) {
      total = total * 60 + (double.tryParse(p) ?? 0);
    }
    return total;
  }

  /// `/Applications/Foo.app/Contents/MacOS/Bar` -> `Foo`.
  static String? _appNameOf(String exe) {
    final i = exe.indexOf('.app/');
    if (i < 0) return null;
    final upTo = exe.substring(0, i);
    final name = upTo.split('/').last;
    return name.isEmpty ? null : name;
  }

  static ProcKind _kindOf({
    required String exe,
    required String user,
    required bool isApp,
  }) {
    final systemUser =
        user == 'root' ||
        user.startsWith('_') ||
        user == 'daemon' ||
        user == 'nobody';
    final systemPath =
        exe.startsWith('/System/') ||
        exe.startsWith('/usr/libexec/') ||
        exe.startsWith('/usr/sbin/') ||
        exe.startsWith('/sbin/') ||
        exe.startsWith('/Library/Apple/');
    if (systemUser || systemPath) return ProcKind.system;
    if (isApp) return ProcKind.app;
    return ProcKind.background;
  }

  // ------------------------------------------------------------------ tugatish

  /// Bitta jarayonni tugatadi. `null` — muvaffaqiyat, aks holda xato matni.
  static Future<String?> kill(int target, {bool force = false}) async {
    if (Platform.isWindows) {
      try {
        final list = await ProcessService().list();
        final matches = list.where((p) => p.pid == target);
        if (matches.isEmpty) return 'Jarayon allaqachon tugagan';
        if (matches.first.protectedReason != null) {
          return matches.first.protectedReason;
        }
        // No process-tree flag: each selected PID is checked separately.
        final result = await Process.run('taskkill.exe', [
          '/PID',
          '$target',
          if (force) '/F',
        ]);
        return result.exitCode == 0 ? null : '${result.stderr}'.trim();
      } catch (e) {
        return e.toString();
      }
    }
    try {
      final r = await Process.run('kill', [
        force ? '-KILL' : '-TERM',
        '$target',
      ]);
      if (r.exitCode == 0) return null;
      final err = (r.stderr as String).trim();
      if (err.contains('Operation not permitted')) {
        return 'Ruxsat yo\'q — administrator kerak';
      }
      if (err.contains('No such process')) return 'Jarayon allaqachon tugagan';
      return err.isEmpty ? 'kill xatosi (${r.exitCode})' : err;
    } catch (e) {
      return e.toString();
    }
  }

  /// Ruxsat yetmagan jarayonlarni administrator huquqi bilan tugatadi —
  /// macOS parol so'raydi. Foydalanuvchi o'zi tasdiqlagandagina chaqiriladi.
  static Future<String?> killAsAdmin(
    List<int> pids, {
    bool force = true,
  }) async {
    if (pids.isEmpty) return null;
    if (Platform.isWindows) {
      return 'Windows tizim jarayonlari himoyalangan. Faqat o‘z jarayonlaringizni tugatish mumkin.';
    }
    final sig = force ? '-9' : '-15';
    final cmd = '/bin/kill $sig ${pids.join(' ')}';
    try {
      final r = await Process.run('osascript', [
        '-e',
        'do shell script "$cmd" with administrator privileges',
      ]);
      if (r.exitCode == 0) return null;
      final err = (r.stderr as String).trim();
      if (err.contains('-128')) return 'Bekor qilindi';
      return err.isEmpty ? 'Bajarilmadi' : err;
    } catch (e) {
      return e.toString();
    }
  }

  // -------------------------------------------------------------------- RAM

  static Future<MemoryStats> memory() async {
    if (Platform.isWindows) {
      final raw = await WindowsHost.run(r'''
$o = Get-CimInstance Win32_OperatingSystem
[pscustomobject]@{total = [long]$o.TotalVisibleMemorySize * 1024; free = [long]$o.FreePhysicalMemory * 1024; swapTotal = ([long]$o.TotalVirtualMemorySize - [long]$o.TotalVisibleMemorySize) * 1024; swapUsed = ([long]$o.TotalVirtualMemorySize - [long]$o.FreeVirtualMemory - [long]$o.TotalVisibleMemorySize + [long]$o.FreePhysicalMemory) * 1024} | ConvertTo-Json -Compress
''');
      final m = jsonDecode(raw) as Map<String, dynamic>;
      final total = (m['total'] as num).toInt();
      final free = (m['free'] as num).toInt();
      return MemoryStats(
        total: total,
        app: total - free,
        wired: 0,
        compressed: 0,
        cachedFiles: 0,
        free: free,
        swapTotal: (m['swapTotal'] as num).toInt().clamp(0, 1 << 60),
        swapUsed: (m['swapUsed'] as num).toInt().clamp(0, 1 << 60),
      );
    }
    try {
      final results = await Future.wait([
        Process.run('vm_stat', const []),
        Process.run('sysctl', const ['-n', 'hw.memsize']),
        Process.run('sysctl', const ['-n', 'vm.swapusage']),
      ]);

      final vm = _parseVmStat(results[0].stdout as String);
      final pageSize = vm['__pagesize'] ?? 4096;
      final total = int.tryParse((results[1].stdout as String).trim()) ?? 0;
      final swap = _parseSwap(results[2].stdout as String);

      int pages(String key) => (vm[key] ?? 0) * pageSize;

      final anonymous = pages('Anonymous pages');
      final purgeable = pages('Pages purgeable');
      return MemoryStats(
        total: total,
        app: (anonymous - purgeable).clamp(0, total),
        wired: pages('Pages wired down'),
        compressed: pages('Pages occupied by compressor'),
        cachedFiles: pages('File-backed pages'),
        free: pages('Pages free') + pages('Pages speculative'),
        swapUsed: swap.$2,
        swapTotal: swap.$1,
      );
    } catch (_) {
      return MemoryStats.empty;
    }
  }

  static Map<String, int> _parseVmStat(String out) {
    final map = <String, int>{};
    final head = RegExp(r'page size of (\d+) bytes').firstMatch(out);
    map['__pagesize'] = int.tryParse(head?.group(1) ?? '') ?? 4096;
    for (final line in out.split('\n')) {
      final i = line.indexOf(':');
      if (i <= 0) continue;
      final key = line.substring(0, i).replaceAll('"', '').trim();
      final value = line.substring(i + 1).replaceAll('.', '').trim();
      final n = int.tryParse(value);
      if (n != null) map[key] = n;
    }
    return map;
  }

  /// `total = 6144.00M  used = 4710.12M  free = 1433.88M` -> (total, used).
  static (int, int) _parseSwap(String out) {
    int val(String key) {
      final m = RegExp('$key = ([\\d.]+)([MGK])').firstMatch(out);
      if (m == null) return 0;
      final n = double.tryParse(m.group(1)!) ?? 0;
      final mult = switch (m.group(2)) {
        'G' => 1024 * 1024 * 1024,
        'M' => 1024 * 1024,
        _ => 1024,
      };
      return (n * mult).round();
    }

    return (val('total'), val('used'));
  }
}

class _Sample {
  _Sample(this.cpuSeconds, this.exe);
  final double cpuSeconds;
  final String exe;
}
