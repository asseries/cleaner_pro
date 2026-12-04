import 'dart:io';

import 'package:cleaner_pro/src/core/format.dart';
import 'package:cleaner_pro/src/models/models.dart';
import 'package:cleaner_pro/src/services/safety.dart';
import 'package:cleaner_pro/src/services/scanner.dart';
import 'package:flutter_test/flutter_test.dart';

/// Skanerlash mantig'ini sandbox'siz muhitda tekshiradi.
/// `flutter test` host VM da ishlaydi — App Sandbox yo'q.
void main() {
  // Haqiqiy diskni kezadi — cache katta bo'lganda standart 30 soniya yetmaydi.
  test('developer junk topiladi', () async {
    final items = await Scanner.scanDeveloper();
    debugPrintItems('DEVELOPER', items);
    expect(items, isNotEmpty, reason: 'developer cache topilmadi');
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('tizim axlati topiladi', () async {
    final items = await Scanner.scanSystem();
    debugPrintItems('SYSTEM', items);
    expect(items, isNotEmpty, reason: 'tizim cache topilmadi');
  });

  test('loyiha artefaktlari topiladi', () async {
    final root = '${Safety.home}/D/projects/flutter/mittiso_agent';
    if (!Directory(root).existsSync()) {
      // ignore: avoid_print
      print('SKIP: $root yo\'q');
      return;
    }
    final items = await Scanner.scanProjects([ProjectEntry(path: root)]);
    debugPrintItems('PROJECTS', items);
    expect(items, isNotEmpty, reason: 'loyiha artefakti topilmadi');
  });
}

void debugPrintItems(String label, List<CleanItem> items) {
  final total = items.fold<int>(0, (a, i) => a + i.bytes);
  // ignore: avoid_print
  print('--- $label: ${items.length} ta, jami ${formatBytes(total)}');
  for (final i in items.take(8)) {
    // ignore: avoid_print
    print('    ${formatBytes(i.bytes).padLeft(9)}  ${i.title}');
  }
}
