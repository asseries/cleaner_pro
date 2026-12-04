import 'dart:io';

import 'package:cleaner_pro/src/models/game_models.dart';
import 'package:cleaner_pro/src/models/process_models.dart';
import 'package:cleaner_pro/src/services/game_mode_service.dart';
import 'package:cleaner_pro/src/services/store.dart';
import 'package:cleaner_pro/src/state/game_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  RunningProc proc(int pid, String command, {String? user, int mb = 100}) =>
      RunningProc(
        pid: pid,
        user: user ?? currentUser,
        memoryBytes: mb * 1024 * 1024,
        command: command,
      );

  test('buyruq satri bo\'yicha topadi — argumentdagi nom ham', () async {
    final targets = [
      GameTarget(
        id: 'g',
        title: 'Gradle',
        hint: '',
        pattern: 'GradleDaemon',
        kind: TargetKind.daemon,
      ),
    ];
    final hits = GameModeService.match(targets, [
      proc(4001, '/usr/bin/java -Xmx2g ... org.gradle.launcher.GradleDaemon'),
      proc(4002, '/usr/bin/java -jar boshqa.jar'),
    ]);
    expect(hits.single.count, 1);
    expect(hits.single.pids, [4001]);
    expect(hits.single.memoryBytes, 100 * 1024 * 1024);
  });

  test('begona va himoyalangan jarayonlarga tegmaydi', () async {
    final targets = [
      GameTarget(
        id: 'a',
        title: 'Hamma java',
        hint: '',
        pattern: 'java',
        kind: TargetKind.daemon,
      ),
    ];
    final hits = GameModeService.match(targets, [
      proc(5001, '/usr/bin/java meniki'),
      proc(5002, '/usr/bin/java begona', user: 'boshqa_user'),
      proc(1, '/usr/bin/java launchd'),
      // Cleaner Pro'ning o'zi hech qachon tushmasligi kerak.
      proc(pid, '/usr/bin/java ozimiz'),
    ]);
    expect(hits.single.pids, [5001]);
  });

  test('bo\'sh naqsh hech narsaga mos kelmaydi', () {
    final hits = GameModeService.match(
      [
        GameTarget(
          id: 'x',
          title: 'Bo\'sh',
          hint: '',
          pattern: '   ',
          kind: TargetKind.daemon,
        ),
      ],
      [proc(6001, 'har qanday jarayon')],
    );
    expect(hits.single.found, isFalse);
  });

  test('ps to\'liq buyruq satrini o\'qiydi', () async {
    final procs = await GameModeService.snapshot();
    expect(procs, isNotEmpty);
    // Kamida bitta jarayonda argument bo'lishi kerak — comm= da bo'lmaydi.
    expect(procs.any((p) => p.command.contains(' ')), isTrue);
    expect(procs.every((p) => p.pid > 0), isTrue);
  });

  test('nishonlar saqlanadi va tiklanadi', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    final game = GameMode(store);

    final gradle = game.targets.firstWhere((t) => t.id == 'gradle-daemon');
    expect(gradle.enabled, isTrue, reason: 'standart holatda yoqilgan');
    await game.setEnabled(gradle, false);
    await game.addCustom(
      title: 'Node server',
      pattern: 'node_modules/.bin',
      kind: TargetKind.daemon,
    );

    // Yangi sessiya — saqlangan holat qaytishi kerak.
    final again = GameMode(store);
    expect(
      again.targets.firstWhere((t) => t.id == 'gradle-daemon').enabled,
      isFalse,
    );
    final custom = again.targets.where((t) => !t.builtIn).toList();
    expect(custom, hasLength(1));
    expect(custom.single.title, 'Node server');
    expect(custom.single.pattern, 'node_modules/.bin');

    await again.removeCustom(custom.single);
    final third = GameMode(store);
    expect(third.targets.where((t) => !t.builtIn), isEmpty);

    game.dispose();
    again.dispose();
    third.dispose();
  });

  test('tanlov faqat topilganlarni hisoblaydi', () async {
    SharedPreferences.setMockInitialValues({});
    final store = await Store.open();
    final game = GameMode(store)
      ..targets = [
        GameTarget(
          id: 'bor',
          title: 'Bor',
          hint: '',
          pattern: 'bor-jarayon',
          kind: TargetKind.daemon,
        ),
        GameTarget(
          id: 'yoq',
          title: 'Yo\'q',
          hint: '',
          pattern: 'yoq-jarayon',
          kind: TargetKind.daemon,
        ),
      ];
    game.hits = GameModeService.match(game.targets, [
      proc(7001, 'bor-jarayon ishlayapti', mb: 250),
    ]);

    expect(game.foundTargets, 1);
    expect(game.chosen, hasLength(1));
    expect(game.chosenProcs, 1);
    expect(game.chosenBytes, 250 * 1024 * 1024);

    await game.clearSelection();
    expect(game.chosen, isEmpty);
    expect(game.canBoost, isFalse);

    await game.selectAllFound();
    expect(game.chosen, hasLength(1));
    // Topilmagan nishon belgilanmaydi.
    expect(game.targets.firstWhere((t) => t.id == 'yoq').enabled, isFalse);

    game.dispose();
  });

  test('bo\'shagan RAM manfiy bo\'lmaydi', () {
    const before = MemoryStats(
      total: 100,
      app: 10,
      wired: 10,
      compressed: 10,
      cachedFiles: 0,
      free: 70,
      swapUsed: 0,
      swapTotal: 0,
    );
    const after = MemoryStats(
      total: 100,
      app: 20,
      wired: 10,
      compressed: 10,
      cachedFiles: 0,
      free: 60,
      swapUsed: 0,
      swapTotal: 0,
    );
    final grew = BoostResult(
      at: DateTime.now(),
      before: before,
      after: after,
      closed: const [],
      closedProcs: 0,
      failures: const {},
    );
    expect(grew.freedBytes, 0);

    final freed = BoostResult(
      at: DateTime.now(),
      before: after,
      after: before,
      closed: const ['X'],
      closedProcs: 1,
      failures: const {},
    );
    expect(freed.freedBytes, 10);
  });
}
