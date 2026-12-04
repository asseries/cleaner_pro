import 'dart:io';

import 'package:cleaner_pro/src/models/process_models.dart';
import 'package:cleaner_pro/src/services/process_service.dart';
import 'package:cleaner_pro/src/services/store.dart';
import 'package:cleaner_pro/src/state/process_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ps chiqishini o\'qiydi', () async {
    final svc = ProcessService();
    final list = await svc.list();
    expect(list, isNotEmpty, reason: 'ps hech narsa qaytarmadi');
    expect(list.every((p) => p.pid > 0), isTrue);
    expect(list.any((p) => p.memoryBytes > 0), isTrue);
    expect(
      list.any((p) => p.executable.contains(Platform.isWindows ? ':' : '/')),
      isTrue,
    );
  });

  test('himoyalangan jarayonlarga tegilmaydi', () async {
    final list = await ProcessService().list();
    final launchd = list.where((p) => p.pid == (Platform.isWindows ? 4 : 1));
    expect(launchd, isNotEmpty);
    expect(launchd.first.isProtected, isTrue);

    // Ilovaning o'zi ham tugatilmaydi.
    final self = list.where((p) => p.pid == pid);
    if (self.isNotEmpty) expect(self.first.isProtected, isTrue);
  });

  test('CPU foizi ikkinchi o\'lchovda hisoblanadi', () async {
    final svc = ProcessService();
    await svc.list();
    await Future<void>.delayed(const Duration(milliseconds: 700));
    final second = await svc.list();
    final cap = 100.0 * ProcessService.coreCount;
    expect(second.every((p) => p.cpu >= 0 && p.cpu <= cap), isTrue);
  });

  test('RAM statistikasi to\'g\'ri o\'qiladi', () async {
    final m = await ProcessService.memory();
    expect(m.total, greaterThan(0));
    expect(m.used, greaterThan(0));
    expect(m.used, lessThanOrEqualTo(m.total));
    expect(m.pressure, inInclusiveRange(0, 1));
  });

  test('qoida shartlari va JSON', () {
    final p = ProcInfo(
      pid: 4242,
      ppid: 1,
      user: 'test',
      executable: '/Applications/Foo.app/Contents/MacOS/Foo',
      name: 'Foo',
      appName: 'Foo',
      kind: ProcKind.app,
      cpu: 12,
      cpuSeconds: 100,
      memoryBytes: 900 * 1024 * 1024,
      state: 'S',
      protectedReason: null,
    );

    expect(AutoKillRule(id: 'a').isUsable, isFalse);
    expect(AutoKillRule(id: 'a').matches(p), isFalse);
    expect(AutoKillRule(id: 'a', minMemoryMB: 800).matches(p), isTrue);
    expect(AutoKillRule(id: 'a', minMemoryMB: 1200).matches(p), isFalse);
    expect(AutoKillRule(id: 'a', namePattern: 'foo').matches(p), isTrue);
    expect(AutoKillRule(id: 'a', namePattern: 'bar').matches(p), isFalse);
    expect(AutoKillRule(id: 'a', minCpu: 50).matches(p), isFalse);
    expect(
      AutoKillRule(id: 'a', enabled: false, minMemoryMB: 1).matches(p),
      isFalse,
    );

    final r = AutoKillRule(
      id: 'x',
      namePattern: 'node',
      minMemoryMB: 512,
      minCpu: 30,
      sustainSeconds: 45,
      force: true,
    );
    final back = AutoKillRule.fromJson(r.toJson());
    expect(back.namePattern, 'node');
    expect(back.minMemoryMB, 512);
    expect(back.minCpu, 30);
    expect(back.sustainSeconds, 45);
    expect(back.force, isTrue);
  });

  test('monitor filtrlaydi va saralaydi', () async {
    SharedPreferences.setMockInitialValues({});
    final monitor = ProcessMonitor(await Store.open());
    await monitor.refresh();
    expect(monitor.procs, isNotEmpty);

    // Standart holat — xotira bo'yicha kamayish tartibida.
    expect(monitor.sort, ProcSort.memory);
    expect(monitor.descending, isTrue);
    final rows = monitor.rows;
    expect(rows, isNotEmpty);
    for (var i = 1; i < rows.length; i++) {
      expect(
        rows[i - 1].memoryBytes,
        greaterThanOrEqualTo(rows[i].memoryBytes),
      );
    }

    // Bir ustunni qayta bosish yo'nalishni almashtiradi.
    monitor.setSort(ProcSort.memory);
    expect(monitor.descending, isFalse);
    final asc = monitor.rows;
    for (var i = 1; i < asc.length; i++) {
      expect(asc[i - 1].memoryBytes, lessThanOrEqualTo(asc[i].memoryBytes));
    }
    monitor.setSort(ProcSort.memory);

    monitor.setFilter(ProcFilter.system);
    expect(monitor.rows.every((r) => r.proc.kind == ProcKind.system), isTrue);

    monitor.setFilter(ProcFilter.all);
    monitor.setQuery('launchd');
    expect(
      monitor.rows.every(
        (r) =>
            r.proc.name.toLowerCase().contains('launchd') ||
            r.proc.executable.toLowerCase().contains('launchd'),
      ),
      isTrue,
    );

    // Smart belgilash himoyalangan yoki tizim jarayonini tanlamaydi.
    monitor.setQuery('');
    monitor.smartSelect();
    final chosen = monitor.selectedProcs;
    expect(chosen.every((p) => !p.isProtected), isTrue);
    expect(chosen.every((p) => p.kind != ProcKind.system), isTrue);
    expect(chosen.every((p) => p.user == currentUser), isTrue);

    monitor.dispose();
  });
}
