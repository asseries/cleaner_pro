import 'dart:io';

import 'package:cleaner_pro/src/models/models.dart';
import 'package:cleaner_pro/src/services/cleaner.dart';
import 'package:cleaner_pro/src/services/safety.dart';
import 'package:cleaner_pro/src/services/scanner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Windows path guards reject roots, aliases and secrets', () {
    final home = Safety.home;
    for (final path in [
      home,
      '$home/Documents',
      '$home/AppData',
      '$home/AppData/Local/Temp',
      '$home/.ssh/key',
      '$home/.git/config',
      '$home/Documents/../test',
      '$home/Documents/test:stream',
      '$home/Documents/test.',
      r'C:\Windows\Temp',
      r'\\server\share\build',
    ]) {
      expect(Safety.check(path).allowed, isFalse, reason: path);
    }
    expect(Safety.check('$home/Documents/cleaner-example.bin').allowed, isTrue);
    expect(Safety.check('$home/documents').allowed, isFalse);
  }, skip: !Platform.isWindows);

  test(
    'external project artifacts require registered project and preserve source',
    () async {
      final root = Directory.current.createTempSync('cleaner_fixture_');
      addTearDown(() => root.deleteSync(recursive: true));
      final artifact = Directory('${root.path}/node_modules')..createSync();
      File('${artifact.path}/test.js').writeAsStringSync('cache');
      final source = File('${root.path}/lib/main.dart');
      source.parent.createSync();
      source.writeAsStringSync('source');
      final items = await Scanner.scanProjects([ProjectEntry(path: root.path)]);
      expect(items, hasLength(1));
      expect(Safety.checkProjectArtifact(artifact.path).allowed, isFalse);
      expect(
        Safety.checkProjectArtifact(
          artifact.path,
          projectRoots: [root.path],
        ).allowed,
        isTrue,
      );
      expect(
        Safety.checkProjectArtifact(
          source.parent.path,
          projectRoots: [root.path],
        ).allowed,
        isFalse,
      );
      final denied = await Cleaner.clean(items, mode: CleanMode.toTrash);
      expect(denied.succeeded, 0);
      expect(artifact.existsSync(), isTrue);
      final recycled = await Cleaner.clean(
        items,
        mode: CleanMode.toTrash,
        projectRoots: [root.path],
      );
      expect(recycled.failures, isEmpty);
      expect(recycled.succeeded, 1);
      expect(artifact.existsSync(), isFalse);
      expect(source.readAsStringSync(), 'source');
    },
    skip: !Platform.isWindows,
  );
}
