import 'dart:io';

import '../models/models.dart';
import 'safety.dart';
import 'windows_host.dart';

enum CleanMode {
  /// Chiqindi qutisiga ko'chiradi — orqaga qaytarish mumkin (tavsiya etiladi).
  toTrash,

  /// Butunlay o'chiradi — joy darhol bo'shaydi.
  permanent,
}

class CleanResult {
  CleanResult({
    required this.freedBytes,
    required this.succeeded,
    required this.failures,
  });

  final int freedBytes;
  final int succeeded;

  /// path -> sabab
  final Map<String, String> failures;
}

class Cleaner {
  /// Tanlangan elementlarni o'chiradi.
  ///
  /// Har bir element o'chirishdan oldin [Safety] dan qayta o'tadi — skanerdagi
  /// xato ham foydalanuvchi fayllariga yetib bormasligi uchun.
  static Future<CleanResult> clean(
    List<CleanItem> items, {
    required CleanMode mode,
    List<String> projectRoots = const [],
    void Function(ScanProgress)? onProgress,
  }) async {
    var freed = 0;
    var ok = 0;
    final failures = <String, String>{};

    for (var i = 0; i < items.length; i++) {
      final item = items[i];
      onProgress?.call(
        ScanProgress(current: i, total: items.length, label: item.title),
      );

      try {
        if (item.special != null) {
          final err = await _runSpecial(item.special!);
          if (err == null) {
            freed += item.bytes;
            ok++;
          } else {
            failures[item.path] = err;
          }
          continue;
        }

        final verdict = switch (item.section) {
          ScanSection.projects => Safety.checkProjectArtifact(
            item.path,
            projectRoots: projectRoots,
          ),
          ScanSection.trash => Safety.checkTrashItem(item.path),
          _ => Safety.check(item.path),
        };
        if (!verdict.allowed) {
          failures[item.path] = verdict.reason;
          continue;
        }

        final type = FileSystemEntity.typeSync(item.path, followLinks: false);
        if (type == FileSystemEntityType.notFound) {
          failures[item.path] = 'Topilmadi';
          continue;
        }

        // Chiqindidagi elementni yana chiqindiga ko'chirib bo'lmaydi —
        // bu bo'lim doim butunlay o'chiradi.
        final permanent =
            mode == CleanMode.permanent || item.section == ScanSection.trash;
        if (permanent) {
          await _deletePermanently(item.path, type);
        } else {
          await _moveToTrash(item.path);
        }
        freed += item.bytes;
        ok++;
      } catch (e) {
        failures[item.path] = e.toString();
      }
      await Future<void>.delayed(Duration.zero);
    }

    return CleanResult(freedBytes: freed, succeeded: ok, failures: failures);
  }

  static Future<void> _deletePermanently(
    String path,
    FileSystemEntityType type,
  ) async {
    if (type == FileSystemEntityType.directory) {
      await Directory(path).delete(recursive: true);
    } else {
      await File(path).delete();
    }
  }

  /// Finder orqali chiqindi qutisiga ko'chiradi — Finder "Put Back" ni
  /// qo'llab-quvvatlaydi, ya'ni xato bo'lsa qaytarish mumkin.
  ///
  /// Foydalanuvchi Automation ruxsatini bermagan bo'lsa Finder ishlamaydi;
  /// bunday holda faylni `~/.Trash` ga o'zimiz ko'chiramiz (Put Back
  /// ishlamaydi, lekin fayl yo'qolmaydi).
  static Future<void> _moveToTrash(String path) async {
    if (Platform.isWindows) return WindowsHost.recycle(path);
    final script =
        'tell application "Finder" to delete POSIX file ${_asAppleScriptString(path)}';
    final r = await Process.run('osascript', ['-e', script]);
    if (r.exitCode == 0) return;

    final moved = await _moveIntoTrashFolder(path);
    if (!moved) {
      final err = (r.stderr as String).trim();
      throw Exception(
        'Chiqindiga ko\'chirib bo\'lmadi'
        '${err.isEmpty ? '' : ': $err'}',
      );
    }
  }

  /// Zaxira yo'l: `mv ~/.Trash/<nom>`; nom band bo'lsa raqam qo'shiladi.
  static Future<bool> _moveIntoTrashFolder(String path) async {
    try {
      final trash = Directory('${Safety.home}/.Trash');
      if (!trash.existsSync()) return false;
      final name = Safety.normalize(path).split('/').last;
      var target = '${trash.path}/$name';
      var n = 1;
      while (FileSystemEntity.typeSync(target, followLinks: false) !=
          FileSystemEntityType.notFound) {
        target = '${trash.path}/$name ($n)';
        n++;
        if (n > 200) return false;
      }
      final r = await Process.run('mv', [path, target]);
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  static String _asAppleScriptString(String s) =>
      '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

  /// `null` — bajarildi, aks holda xato matni.
  static Future<String?> _runSpecial(SpecialAction action) async {
    switch (action) {
      case SpecialAction.deleteUnavailableSimulators:
        final r = await Process.run('xcrun', [
          'simctl',
          'delete',
          'unavailable',
        ]);
        if (r.exitCode == 0) return null;
        final err = (r.stderr as String).trim();
        return err.isEmpty ? 'simctl xatosi (${r.exitCode})' : err;
    }
  }

  /// Diskdagi bo'sh joy (bayt).
  static Future<int> freeDiskBytes() async {
    if (Platform.isWindows) return WindowsHost.diskBytes(free: true);
    try {
      final r = await Process.run('df', ['-k', '/']);
      final lines = (r.stdout as String).trim().split('\n');
      if (lines.length < 2) return 0;
      final parts = lines.last.split(RegExp(r'\s+'));
      // df -k: Filesystem 1024-blocks Used Available ...
      final avail = int.tryParse(parts[3]) ?? 0;
      return avail * 1024;
    } catch (_) {
      return 0;
    }
  }

  static Future<int> totalDiskBytes() async {
    if (Platform.isWindows) return WindowsHost.diskBytes(free: false);
    try {
      final r = await Process.run('df', ['-k', '/']);
      final lines = (r.stdout as String).trim().split('\n');
      if (lines.length < 2) return 0;
      final parts = lines.last.split(RegExp(r'\s+'));
      return (int.tryParse(parts[1]) ?? 0) * 1024;
    } catch (_) {
      return 0;
    }
  }
}
