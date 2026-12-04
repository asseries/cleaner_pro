import 'dart:io';

import 'package:cleaner_pro/src/core/format.dart';
import 'package:cleaner_pro/src/models/models.dart';
import 'package:cleaner_pro/src/services/scanner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Qasddan konteyner papka: ichida ko'p loyiha bor, o'zi loyiha emas.
  // Skaner shundan ham versiyalarni topa olishi kerak.
  late Directory fixture;
  late List<ProjectEntry> projects;
  setUp(() {
    fixture = Directory.systemTemp.createTempSync('cleaner_gradle_');
    final wrapper = File(
      '${fixture.path}/app/android/gradle/wrapper/gradle-wrapper.properties',
    );
    wrapper.parent.createSync(recursive: true);
    wrapper.writeAsStringSync(
      'distributionUrl=https://services.gradle.org/distributions/gradle-8.12-all.zip',
    );
    projects = [ProjectEntry(path: fixture.path)];
  });
  tearDown(() => fixture.deleteSync(recursive: true));

  test('ishlatilayotgan Gradle versiyalari aniqlanadi', () {
    final inUse = Scanner.gradleVersionsInUse(projects);
    // ignore: avoid_print
    print('Ishlatilayotgan Gradle versiyalari: $inUse');
    expect(inUse, contains('8.12'));
  });

  // Haqiqiy diskni kezadi — cache katta bo'lganda standart 30 soniya yetmaydi.
  test('ishlatilayotgan Gradle cache belgilanmaydi', () async {
    final inUse = Scanner.gradleVersionsInUse(projects);
    final items = await Scanner.scanDeveloper(projects: projects);
    final gradle = items.where((i) => i.groupId == 'gradle').toList();

    for (final i in gradle) {
      // ignore: avoid_print
      print(
        '${i.selected ? "[x]" : "[ ]"} ${formatBytes(i.bytes).padLeft(9)}  '
        '${i.title} — ${i.detail}',
      );
    }

    for (final version in inUse) {
      final protectedItems = gradle.where((i) => i.title.contains(version));
      for (final i in protectedItems) {
        expect(
          i.selected,
          isFalse,
          reason: '${i.title} ishlatilmoqda, belgilanmasligi kerak',
        );
      }
    }
  }, timeout: const Timeout(Duration(minutes: 3)));
}
