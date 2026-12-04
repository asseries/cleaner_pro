import 'dart:io';

import 'package:flutter/material.dart';

import 'process_models.dart';

/// Nishon qanday yopilishi.
enum TargetKind {
  /// TERM, keyin qolganiga KILL.
  daemon('Fon jarayoni', Icons.settings_ethernet_rounded),

  /// Avval `quit` — saqlanmagan ish uchun ilovaning o'zi so'raydi.
  app('Ilova', Icons.window_rounded);

  const TargetKind(this.title, this.icon);
  final String title;
  final IconData icon;
}

/// Yopilishi mumkin bo'lgan bitta nishon.
///
/// [pattern] — jarayonning to'liq buyruq satrida qidiriladigan bo'lak,
/// `pgrep -f` bilan bir xil mantiq.
class GameTarget {
  GameTarget({
    required this.id,
    required this.title,
    required this.hint,
    required this.pattern,
    required this.kind,
    this.appName,
    this.builtIn = false,
    this.enabled = true,
  });

  final String id;
  final String title;
  final String hint;
  final String pattern;
  final TargetKind kind;

  /// `tell application "..." to quit` uchun nom. Faqat [TargetKind.app] da.
  final String? appName;

  final bool builtIn;
  bool enabled;

  GameTarget copyWith({bool? enabled}) => GameTarget(
    id: id,
    title: title,
    hint: hint,
    pattern: pattern,
    kind: kind,
    appName: appName,
    builtIn: builtIn,
    enabled: enabled ?? this.enabled,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'hint': hint,
    'pattern': pattern,
    'kind': kind.name,
    'appName': appName,
    'enabled': enabled,
  };

  static GameTarget fromJson(Map<String, dynamic> j) => GameTarget(
    id: j['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
    title: j['title'] as String? ?? 'Nomsiz',
    hint: j['hint'] as String? ?? '',
    pattern: j['pattern'] as String? ?? '',
    kind: TargetKind.values.firstWhere(
      (k) => k.name == j['kind'],
      orElse: () => TargetKind.daemon,
    ),
    appName: j['appName'] as String?,
    enabled: j['enabled'] as bool? ?? true,
  );

  /// Tayyor nishonlar ro'yxati. Birinchi oltitasi — `game-mode.sh` dagilar.
  static List<GameTarget> builtIns() =>
      [
            GameTarget(
              id: 'gradle-daemon',
              title: 'Gradle daemon',
              hint: 'Android build fonida turadi, bir necha GB ushlaydi',
              pattern: 'GradleDaemon',
              kind: TargetKind.daemon,
              builtIn: true,
            ),
            GameTarget(
              id: 'kotlin-daemon',
              title: 'Kotlin compile daemon',
              hint: 'Kotlin kompilyatori fon jarayoni',
              pattern: 'KotlinCompileDaemon',
              kind: TargetKind.daemon,
              builtIn: true,
            ),
            GameTarget(
              id: 'java-ls',
              title: 'Java language server',
              hint: 'VS Code ichidagi Red Hat Java kengaytmasi',
              pattern: '.vscode/extensions/redhat.java',
              kind: TargetKind.daemon,
              builtIn: true,
            ),
            GameTarget(
              id: 'codeium-ls',
              title: 'Codeium language server',
              hint: 'VS Code avtoto\'ldirish serveri',
              pattern: '.vscode/extensions/codeium',
              kind: TargetKind.daemon,
              builtIn: true,
            ),
            GameTarget(
              id: 'dart-toolchain',
              title: 'Dart / Flutter toolchain',
              hint: 'Analyzer va Flutter daemon',
              pattern: 'flutter/bin/cache/dart-sdk',
              kind: TargetKind.daemon,
              builtIn: true,
            ),
            GameTarget(
              id: 'gradle-wrapper',
              title: 'Gradle wrapper JVM',
              hint: 'Loyiha ichidan ishga tushgan Gradle JVM',
              pattern: '.gradle/caches',
              kind: TargetKind.daemon,
              builtIn: true,
            ),
            GameTarget(
              id: 'vscode',
              title: 'Visual Studio Code',
              hint: 'Saqlanmagan fayl bo\'lsa o\'zi so\'raydi',
              pattern: 'Visual Studio Code',
              kind: TargetKind.app,
              appName: 'Visual Studio Code',
              builtIn: true,
            ),
            GameTarget(
              id: 'android-emulator',
              title: 'Android emulyator',
              hint: 'qemu — odatda eng ko\'p RAM yeydigan jarayon',
              pattern: 'qemu-system',
              kind: TargetKind.daemon,
              builtIn: true,
              enabled: false,
            ),
            GameTarget(
              id: 'ios-simulator',
              title: 'iOS Simulator',
              hint: 'Ochiq simulyator va uning xizmatlari',
              pattern: 'Simulator.app',
              kind: TargetKind.app,
              appName: 'Simulator',
              builtIn: true,
              enabled: false,
            ),
            GameTarget(
              id: 'xcode',
              title: 'Xcode',
              hint: 'Indekslash fonida ham RAM ushlaydi',
              pattern: 'Xcode.app/Contents/MacOS/Xcode',
              kind: TargetKind.app,
              appName: 'Xcode',
              builtIn: true,
              enabled: false,
            ),
            GameTarget(
              id: 'docker',
              title: 'Docker Desktop',
              hint: 'Linux VM — ajratilgan RAM to\'liq band bo\'ladi',
              pattern: 'com.docker.backend',
              kind: TargetKind.app,
              appName: 'Docker Desktop',
              builtIn: true,
              enabled: false,
            ),
            GameTarget(
              id: 'chrome',
              title: 'Google Chrome',
              hint: 'Barcha tab va helper jarayonlari bilan',
              pattern: 'Google Chrome',
              kind: TargetKind.app,
              appName: 'Google Chrome',
              builtIn: true,
              enabled: false,
            ),
          ]
          .where(
            (t) =>
                !Platform.isWindows ||
                !['ios-simulator', 'xcode'].contains(t.id),
          )
          .map(
            (t) => Platform.isWindows && t.id == 'chrome'
                ? GameTarget(
                    id: t.id,
                    title: t.title,
                    hint: t.hint,
                    pattern: 'chrome.exe',
                    kind: t.kind,
                    appName: t.appName,
                    builtIn: t.builtIn,
                    enabled: t.enabled,
                  )
                : t,
          )
          .toList();
}

/// `ps` dan olingan yengil qator — buyruq satri bilan.
class RunningProc {
  const RunningProc({
    required this.pid,
    required this.user,
    required this.memoryBytes,
    required this.command,
  });

  final int pid;
  final String user;
  final int memoryBytes;

  /// To'liq buyruq satri — `pgrep -f` shu matn ustida qidiradi.
  final String command;

  /// Ro'yxatda ko'rsatish uchun qisqa nom.
  String get shortName {
    final first = command.split(' ').first;
    final base = first.replaceAll(r'\', '/').split('/').last;
    return base.isEmpty ? first : base;
  }
}

/// Bitta nishonga mos kelgan jarayonlar.
class TargetHit {
  const TargetHit({required this.target, required this.procs});

  final GameTarget target;
  final List<RunningProc> procs;

  int get count => procs.length;
  int get memoryBytes => procs.fold(0, (a, p) => a + p.memoryBytes);
  List<int> get pids => [for (final p in procs) p.pid];
  bool get found => procs.isNotEmpty;
}

/// Bo'shatish natijasi.
class BoostResult {
  const BoostResult({
    required this.at,
    required this.before,
    required this.after,
    required this.closed,
    required this.closedProcs,
    required this.failures,
  });

  final DateTime at;
  final MemoryStats before;
  final MemoryStats after;

  /// Yopilgan nishon nomlari.
  final List<String> closed;

  /// Yopilgan jarayonlar soni.
  final int closedProcs;

  /// Yopilmagan nishonlar — nomi va sababi.
  final Map<String, String> failures;

  /// Haqiqiy o'lchov: band RAM qanchaga kamaydi.
  int get freedBytes {
    final d = before.used - after.used;
    return d > 0 ? d : 0;
  }
}
