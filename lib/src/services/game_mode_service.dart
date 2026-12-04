import 'dart:io';

import '../models/game_models.dart';
import '../models/process_models.dart';
import 'permissions.dart';
import 'process_service.dart';
import 'windows_host.dart';

/// O'yindan oldin RAM bo'shatish: nishonlarni topish va yopish.
///
/// `ps` ning to'liq buyruq satri o'qiladi, chunki nishonlar ko'pincha
/// argumentda yashiringan (masalan `java ... GradleDaemon`) — faqat
/// bajariluvchi fayl nomiga qarab topib bo'lmaydi.
class GameModeService {
  /// Barcha jarayonlar. Xato bo'lsa bo'sh ro'yxat.
  static Future<List<RunningProc>> snapshot() async {
    if (Platform.isWindows) {
      return [
        for (final p in await WindowsHost.processes())
          if ((p['pid'] as int) > 0)
            RunningProc(
              pid: p['pid'] as int,
              user: p['user'] as String? ?? '',
              memoryBytes: (p['memory'] as num).toInt(),
              command:
                  p['command'] as String? ??
                  p['exe'] as String? ??
                  p['name'] as String,
            ),
      ];
    }
    final ProcessResult r;
    try {
      r = await Process.run('ps', ['-axo', 'pid=,rss=,user=,args=']);
    } catch (_) {
      return const [];
    }
    if (r.exitCode != 0) return const [];

    final out = <RunningProc>[];
    for (final line in (r.stdout as String).split('\n')) {
      final m = _psLine.firstMatch(line);
      if (m == null) continue;
      final pid = int.parse(m.group(1)!);
      final rssKb = int.tryParse(m.group(2)!) ?? 0;
      final user = m.group(3)!;
      final command = m.group(4)!.trim();
      if (command.isEmpty) continue;
      out.add(
        RunningProc(
          pid: pid,
          user: user,
          memoryBytes: rssKb * 1024,
          command: command,
        ),
      );
    }
    return out;
  }

  static final _psLine = RegExp(r'^\s*(\d+)\s+(\d+)\s+(\S+)\s+(.+)$');

  /// Nishonlarni jarayonlarga solishtiradi.
  ///
  /// Xavfsizlik: faqat o'z foydalanuvchingizning jarayonlari, tizim uchun
  /// hayotiy muhimlari va Cleaner Pro'ning o'zi hech qachon tushmaydi.
  static List<TargetHit> match(
    List<GameTarget> targets,
    List<RunningProc> procs,
  ) {
    final safe = [
      for (final p in procs)
        if (_isTouchable(p)) p,
    ];
    return [
      for (final t in targets)
        TargetHit(
          target: t,
          procs: t.pattern.trim().isEmpty
              ? const []
              : [
                  for (final p in safe)
                    if (_matches(p.command, t.pattern)) p,
                ],
        ),
    ];
  }

  static bool _isTouchable(RunningProc p) {
    if (p.pid <= 1) return false;
    if (p.pid == pid) return false;
    if (currentUser.isNotEmpty && p.user != currentUser) return false;
    if (p.command.contains(Permissions.appBundlePath)) return false;
    return ProcessSafety.reasonFor(
          procPid: p.pid,
          name: p.shortName,
          user: p.user,
        ) ==
        null;
  }

  static bool _matches(String command, String pattern) => Platform.isWindows
      ? command
            .replaceAll(r'\', '/')
            .toLowerCase()
            .contains(pattern.replaceAll(r'\', '/').toLowerCase())
      : command.contains(pattern);

  /// Ilovani chiroyli yopadi — saqlanmagan ish bo'lsa ilovaning o'zi so'raydi.
  /// `true` — yopildi, `false` — [timeout] ichida yopilmadi.
  static Future<bool> quitApp(
    String appName,
    String pattern, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    if (Platform.isWindows) {
      // WM_CLOSE requests a normal close; never force-close here.
      for (final p in await snapshot()) {
        if (_isTouchable(p) && _matches(p.command, pattern)) {
          await WindowsHost.run(
            r'(Get-Process -Id ([int]$env:CLEANER_CLOSE_PID) -ErrorAction Stop).CloseMainWindow() | Out-Null',
            values: {'CLEANER_CLOSE_PID': '${p.pid}'},
          );
        }
      }
    } else {
      try {
        await Process.run('osascript', [
          '-e',
          'tell application "$appName" to quit',
        ]);
      } catch (_) {
        return false;
      }
    }
    final deadline = DateTime.now().add(timeout);
    while (DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      final left = await snapshot();
      final still = left.any(
        (p) => _isTouchable(p) && _matches(p.command, pattern),
      );
      if (!still) return true;
    }
    return false;
  }

  /// Jarayonlarga TERM yuboradi, so'ng qolganiga KILL.
  /// Qaytadi: hali ham tirik pid'lar.
  static Future<List<int>> stopProcesses(
    List<int> pids, {
    Duration grace = const Duration(seconds: 3),
  }) async {
    if (pids.isEmpty) return const [];
    for (final p in pids) {
      await ProcessService.kill(p);
    }
    await Future<void>.delayed(grace);

    final alive = await _aliveAmong(pids);
    if (alive.isEmpty) return const [];

    for (final p in alive) {
      await ProcessService.kill(p, force: true);
    }
    await Future<void>.delayed(const Duration(seconds: 1));
    return _aliveAmong(alive);
  }

  static Future<List<int>> _aliveAmong(List<int> pids) async {
    final now = await snapshot();
    final live = {for (final p in now) p.pid};
    return [
      for (final p in pids)
        if (live.contains(p)) p,
    ];
  }

  /// RAM sekin bo'shaydi — o'lchashdan oldin biroz kutamiz.
  static Future<MemoryStats> settleAndMeasure() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    return ProcessService.memory();
  }
}
