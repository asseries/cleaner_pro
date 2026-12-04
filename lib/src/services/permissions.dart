import 'dart:io';

import 'safety.dart';

/// macOS ruxsat panellari — `open` orqali to'g'ridan-to'g'ri ochiladi.
enum PrivacyPane {
  fullDisk(
    'Full Disk Access',
    'x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles',
  ),
  filesAndFolders(
    'Files and Folders',
    'x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders',
  ),
  automation(
    'Automation',
    'x-apple.systempreferences:com.apple.preference.security?Privacy_Automation',
  );

  const PrivacyPane(this.title, this.url);
  final String title;
  final String url;
}

/// Bitta yo'lning o'qish holati.
class AccessResult {
  const AccessResult(this.path, this.readable, [this.error]);

  final String path;
  final bool readable;
  final String? error;

  String get shortPath => path.replaceFirst(Safety.home, '~');
}

/// Sandbox o'chirilgan bo'lsa ham macOS TCC `~/Desktop`, `~/Downloads`,
/// `~/Documents` va `~/.Trash` ga kirishni alohida so'raydi. Ruxsat
/// berilmagan bo'lsa `listSync` xato beradi va skan bo'sh natija qaytaradi —
/// foydalanuvchi buni "ishlamayapti" deb tushunadi. Shu holatni aniq
/// aniqlaymiz va nima qilish kerakligini ko'rsatamiz.
class Permissions {
  Permissions._();

  /// Full Disk Access berilganmi? TCC ma'lumotlar bazasini o'qib ko'ramiz —
  /// bu faylni faqat FDA ga ega ilova o'qiy oladi.
  static bool hasFullDiskAccess() {
    if (Platform.isWindows) return true;
    for (final p in [
      '${Safety.home}/Library/Application Support/com.apple.TCC/TCC.db',
      '/Library/Application Support/com.apple.TCC/TCC.db',
    ]) {
      try {
        final f = File(p);
        if (!f.existsSync()) continue;
        final raf = f.openSync();
        raf.closeSync();
        return true;
      } catch (_) {
        /* ruxsat yo'q — keyingisini sinaymiz */
      }
    }
    return false;
  }

  /// Papkani o'qib ko'radi. Birinchi elementdan keyin to'xtaydi — katta
  /// papkalarda ham tez. Ruxsat yo'q bo'lsa macOS so'rov oynasini shu yerda
  /// ko'rsatadi.
  static Future<AccessResult> probe(String path) async {
    final dir = Directory(path);
    if (!dir.existsSync()) {
      return AccessResult(path, false, 'Papka yo\'q');
    }
    try {
      await for (final _ in dir.list(followLinks: false)) {
        break;
      }
      return AccessResult(path, true);
    } on FileSystemException catch (e) {
      return AccessResult(path, false, e.osError?.message ?? e.message);
    } catch (e) {
      return AccessResult(path, false, e.toString());
    }
  }

  /// [paths] ichidan o'qib bo'lmaydiganlarini qaytaradi.
  static Future<List<AccessResult>> unreadable(Iterable<String> paths) async {
    final out = <AccessResult>[];
    for (final p in paths) {
      final r = await probe(p);
      if (!r.readable) out.add(r);
    }
    return out;
  }

  static String get trashPath => '${Safety.home}/.Trash';

  /// Chiqindi qutisi o'qiladimi?
  static Future<AccessResult> probeTrash() async => Platform.isWindows
      ? AccessResult(
          'Recycle Bin',
          false,
          'Chiqindi qutisini Explorer orqali boshqaring',
        )
      : probe(trashPath);

  /// Tizim sozlamalarining kerakli bo'limini ochadi.
  static Future<void> openPane(PrivacyPane pane) async {
    try {
      if (Platform.isWindows) {
        await Process.start('explorer.exe', ['shell:RecycleBinFolder']);
      } else {
        await Process.run('open', [pane.url]);
      }
    } catch (_) {
      /* ochib bo'lmadi — foydalanuvchi qo'lda ochadi */
    }
  }

  /// `.../Cleaner Pro.app/Contents/MacOS/Cleaner Pro` -> `.../Cleaner Pro.app`
  static String get appBundlePath {
    final exe = Platform.resolvedExecutable;
    final i = exe.indexOf('.app/');
    return i > 0 ? exe.substring(0, i + 4) : exe;
  }

  /// Ilovaning o'zini Finder'da ko'rsatadi — foydalanuvchi ro'yxatga
  /// sudrab qo'shishi uchun.
  static Future<void> revealApp() async {
    try {
      await Process.run(
        Platform.isWindows ? 'explorer.exe' : 'open',
        Platform.isWindows
            ? ['/select,', appBundlePath]
            : ['-R', appBundlePath],
      );
    } catch (_) {
      /* muhim emas */
    }
  }

  /// Ilovani yopib qaytadan ochadi. macOS berilgan ruxsatni faqat jarayon
  /// qayta ishga tushgandan keyin qo'llaydi — shuning uchun bu tugma kerak.
  static Future<void> restartApp() async {
    if (Platform.isWindows) {
      await Process.start(
        Platform.resolvedExecutable,
        [],
        mode: ProcessStartMode.detached,
      );
      exit(0);
    }
    final bundle = appBundlePath;
    if (!bundle.endsWith('.app')) return;
    try {
      // Biz chiqib bo'lgandan keyin ochilsin.
      await Process.start('/bin/sh', [
        '-c',
        'sleep 1; open ${_shellQuote(bundle)}',
      ], mode: ProcessStartMode.detached);
    } catch (_) {
      return;
    }
    exit(0);
  }

  static String _shellQuote(String s) => "'${s.replaceAll("'", r"'''")}'";
}
