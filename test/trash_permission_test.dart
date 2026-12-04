import 'dart:io';

import 'package:cleaner_pro/src/models/models.dart';
import 'package:cleaner_pro/src/services/permissions.dart';
import 'package:cleaner_pro/src/services/safety.dart';
import 'package:cleaner_pro/src/services/scanner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final home = Safety.home;

  test('chiqindi elementi tekshiruvi', () {
    expect(Safety.checkTrashItem('$home/.Trash/eski.zip').allowed, isTrue);
    // Chiqindidagi ".git" ham o'chiriladi — u allaqachon tashlangan.
    expect(Safety.checkTrashItem('$home/.Trash/repo/.git').allowed, isTrue);
    expect(Safety.checkTrashItem('$home/.Trash').allowed, isFalse);
    expect(Safety.checkTrashItem('$home/Documents/x').allowed, isFalse);
    expect(Safety.checkTrashItem('/tmp/x').allowed, isFalse);
    expect(Safety.checkTrashItem('$home/.Trash/../Documents').allowed, isFalse);
  });

  test('ruxsat tekshiruvi papkani ajratadi', () async {
    final tmp = Directory.systemTemp.createTempSync('cleaner_probe');
    addTearDown(() => tmp.deleteSync(recursive: true));

    expect((await Permissions.probe(tmp.path)).readable, isTrue);
    expect((await Permissions.probe('${tmp.path}/yoq')).readable, isFalse);
    expect(await Permissions.unreadable([tmp.path]), isEmpty);
  });

  test('chiqindi skani va ruxsat holati mos keladi', () async {
    final access = await Permissions.probeTrash();
    final items = await Scanner.scanTrash();

    if (!access.readable) {
      // Ruxsat yo'q — ro'yxat bo'sh bo'ladi, lekin buni foydalanuvchiga
      // aytish uchun holat mavjud.
      expect(items, isEmpty);
      expect(access.error, isNotNull);
      return;
    }

    final entries = Directory(
      Permissions.trashPath,
    ).listSync(followLinks: false);
    expect(items.length, entries.length);
    expect(items.every((i) => i.section == ScanSection.trash), isTrue);
    // Chiqindidagi hech narsa avtomatik belgilanmaydi.
    expect(items.every((i) => !i.selected), isTrue);
    for (final i in items) {
      expect(Safety.checkTrashItem(i.path).allowed, isTrue);
    }
  });

  test('katta fayllar chegarasi ishlaydi', () async {
    final tmp = Directory.systemTemp.createTempSync('cleaner_large');
    addTearDown(() => tmp.deleteSync(recursive: true));

    final big = File('${tmp.path}/katta.bin')
      ..writeAsBytesSync(List.filled(3 * 1024 * 1024, 7));
    File('${tmp.path}/kichik.bin').writeAsBytesSync(List.filled(1024, 7));

    final found = await Scanner.scanLargeFiles(
      roots: [tmp.path],
      minBytes: 2 * 1024 * 1024,
      minAgeDays: 0,
    );
    expect(
      found.map((f) => Safety.normalize(f.path)),
      contains(Safety.normalize(big.path)),
    );
    expect(found.length, 1);
    expect(found.first.selected, isFalse);

    final none = await Scanner.scanLargeFiles(
      roots: [tmp.path],
      minBytes: 8 * 1024 * 1024,
      minAgeDays: 0,
    );
    expect(none, isEmpty);
  });
}
