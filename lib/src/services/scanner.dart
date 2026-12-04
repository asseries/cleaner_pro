import 'dart:io';
import 'dart:isolate';

import '../core/format.dart';
import '../models/models.dart';
import 'safety.dart';

/// Papka hajmini rekursiv hisoblaydi. Isolate ichida ishlatiladi.
int _dirSizeSync(String path) {
  var total = 0;
  final dir = Directory(path);
  if (!dir.existsSync()) return 0;
  try {
    for (final e in dir.listSync(recursive: true, followLinks: false)) {
      if (e is File) {
        try {
          total += e.lengthSync();
        } catch (_) {
          /* ruxsat yo'q — o'tkazib yuboramiz */
        }
      }
    }
  } catch (_) {
    /* ruxsat yo'q */
  }
  return total;
}

/// Bir nechta yo'lning hajmini bitta isolate'da hisoblaydi.
Map<String, int> _dirSizesSync(List<String> paths) => {
  for (final p in paths) p: _dirSizeSync(p),
};

Future<int> pathSize(String path) async {
  final t = FileSystemEntity.typeSync(path, followLinks: false);
  if (t == FileSystemEntityType.notFound) return 0;
  if (t == FileSystemEntityType.file) {
    try {
      return File(path).lengthSync();
    } catch (_) {
      return 0;
    }
  }
  if (t == FileSystemEntityType.link) return 0;
  return Isolate.run(() => _dirSizeSync(path));
}

Future<Map<String, int>> pathSizes(List<String> paths) async {
  if (paths.isEmpty) return {};
  return Isolate.run(() => _dirSizesSync(paths));
}

typedef ProgressCallback = void Function(ScanProgress p);

class Scanner {
  static final String home = Safety.home;

  /// Loyiha papkalari ichidagi qayta yaratiluvchi artefaktlarni topadi.
  ///
  /// Har bir loyihada ildizdan boshlab 3 daraja chuqurlikkacha qidiradi
  /// (monorepo va `packages/*` uchun yetarli), topilgan artefakt ichiga
  /// kirmaydi (node_modules ichidagi node_modules qayta sanalmasin).
  static Future<List<CleanItem>> scanProjects(
    List<ProjectEntry> projects, {
    ProgressCallback? onProgress,
  }) async {
    final enabled = projects.where((p) => p.enabled).toList();
    final found = <String, String>{}; // path -> loyiha nomi
    for (var i = 0; i < enabled.length; i++) {
      final proj = enabled[i];
      onProgress?.call(
        ScanProgress(current: i, total: enabled.length, label: proj.name),
      );
      _collectArtifacts(Directory(proj.path), 0, proj.name, found);
      await Future<void>.delayed(Duration.zero);
    }

    final sizes = await pathSizes(found.keys.toList());
    final items = <CleanItem>[];
    found.forEach((path, projectName) {
      final size = sizes[path] ?? 0;
      if (size <= 0) return;
      final rel = path.startsWith('$home/')
          ? path.substring(home.length + 1)
          : path;
      items.add(
        CleanItem(
          path: path,
          title: rel,
          detail: _artifactHint(path.replaceAll(r'\', '/').split('/').last),
          bytes: size,
          section: ScanSection.projects,
          groupId: 'project:$projectName',
          groupTitle: projectName,
          modified: _modifiedOf(path),
        ),
      );
    });
    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    return items;
  }

  static void _collectArtifacts(
    Directory dir,
    int depth,
    String projectName,
    Map<String, String> out,
  ) {
    if (depth > 3) return;
    List<FileSystemEntity> children;
    try {
      children = dir.listSync(followLinks: false);
    } catch (_) {
      return;
    }
    for (final e in children) {
      if (e is! Directory) continue;
      final name = e.path.replaceAll(r'\', '/').split('/').last;
      if (name == '.git') continue;
      if (Safety.regenerableDirNames.contains(name)) {
        if (Safety.checkProjectArtifact(
          e.path,
          projectRoots: [dir.absolute.path],
        ).allowed) {
          out[Safety.normalize(e.path)] = projectName;
        }
        continue; // ichiga kirmaymiz
      }
      if (name.startsWith('.') && name != '.symlinks') continue;
      _collectArtifacts(e, depth + 1, projectName, out);
    }
  }

  static String _artifactHint(String name) {
    switch (name) {
      case 'build':
        return 'Build natijasi — flutter/gradle qayta yaratadi';
      case '.dart_tool':
        return 'Dart tool cache — pub get qayta yaratadi';
      case '.gradle':
        return 'Gradle loyiha cache';
      case 'Pods':
        return 'CocoaPods — pod install qayta yaratadi';
      case 'node_modules':
        return 'npm paketlari — npm install qayta yaratadi';
      case 'target':
        return 'Rust/Maven build natijasi';
      case '__pycache__':
      case '.pytest_cache':
      case '.mypy_cache':
        return 'Python cache';
      case 'DerivedData':
        return 'Xcode build cache';
      case '.next':
      case '.nuxt':
      case 'dist':
      case '.turbo':
      case '.parcel-cache':
        return 'Frontend build natijasi';
      default:
        return 'Qayta yaratiluvchi artefakt';
    }
  }

  static DateTime? _modifiedOf(String path) {
    try {
      return FileStat.statSync(path).modified;
    } catch (_) {
      return null;
    }
  }

  /// Loyihalar qaysi Gradle versiyalarini ishlatishini `gradle-wrapper.properties`
  /// dan aniqlaydi — ular hech qachon avtomatik belgilanmaydi.
  static Set<String> gradleVersionsInUse(List<ProjectEntry> projects) {
    final versions = <String>{};
    for (final p in projects) {
      _collectGradleVersions(Directory(p.path), 0, versions);
    }
    return versions;
  }

  static final _gradleDistRe = RegExp(
    r'gradle-(\d+(?:\.\d+)*)-(?:all|bin)\.zip',
  );

  /// Qo'shilgan papka loyihaning o'zi ham, loyihalar konteyneri ham bo'lishi
  /// mumkin — shuning uchun `gradle-wrapper.properties` ni 4 daraja
  /// chuqurlikkacha qidiramiz.
  static void _collectGradleVersions(
    Directory dir,
    int depth,
    Set<String> out,
  ) {
    if (depth > 4) return;

    final wrapper = File(
      '${dir.path}/gradle/wrapper/gradle-wrapper.properties',
    );
    if (wrapper.existsSync()) {
      try {
        final m = _gradleDistRe.firstMatch(wrapper.readAsStringSync());
        if (m != null) out.add(m.group(1)!);
      } catch (_) {
        /* o'qib bo'lmadi */
      }
    }

    List<FileSystemEntity> children;
    try {
      children = dir.listSync(followLinks: false);
    } catch (_) {
      return;
    }
    for (final e in children) {
      if (e is! Directory) continue;
      final name = e.path.replaceAll(r'\', '/').split('/').last;
      if (name.startsWith('.')) continue;
      if (Safety.regenerableDirNames.contains(name)) continue;
      _collectGradleVersions(e, depth + 1, out);
    }
  }

  /// Developer cache'lari — Xcode, Gradle, npm, CocoaPods, simulyatorlar.
  ///
  /// [projects] berilsa, ular ishlatadigan Gradle versiyalari himoyalanadi.
  static Future<List<CleanItem>> scanDeveloper({
    List<ProjectEntry> projects = const [],
    ProgressCallback? onProgress,
  }) async {
    if (Platform.isWindows) {
      final items = await _scanWindowsSpecs(
        _windowsDeveloperSpecs,
        ScanSection.developer,
      );
      items.addAll(await _scanGradleVersions(gradleVersionsInUse(projects)));
      items.sort((a, b) => b.bytes.compareTo(a.bytes));
      return items;
    }
    final specs = <_Spec>[
      _Spec(
        '$home/Library/Developer/Xcode/DerivedData',
        'Xcode DerivedData',
        'Har build da qayta yaratiladi',
        'xcode',
      ),
      _Spec(
        '$home/Library/Developer/Xcode/Archives',
        'Xcode Archives',
        'App Store uchun arxivlar — kerak bo\'lishi mumkin',
        'xcode',
        defaultOn: false,
      ),
      _Spec(
        '$home/Library/Developer/Xcode/iOS DeviceSupport',
        'iOS DeviceSupport',
        'Ulangan qurilma symbol fayllari',
        'xcode',
      ),
      _Spec(
        '$home/Library/Developer/CoreSimulator/Caches',
        'Simulyator cache',
        'Simulyator vaqtinchalik fayllari',
        'simulator',
      ),
      _Spec(
        '$home/Library/Caches/CocoaPods',
        'CocoaPods cache',
        'pod install qayta yuklaydi',
        'cocoapods',
      ),
      _Spec(
        '$home/.gradle/daemon',
        'Gradle daemon loglari',
        'Faqat log fayllari',
        'gradle',
      ),
      _Spec('$home/.npm/_cacache', 'npm cache', 'npm qayta yuklaydi', 'node'),
      _Spec(
        '$home/Library/Caches/Yarn',
        'Yarn cache',
        'yarn qayta yuklaydi',
        'node',
      ),
      _Spec(
        '$home/Library/pnpm/store',
        'pnpm store',
        'pnpm qayta yuklaydi',
        'node',
        defaultOn: false,
      ),
      _Spec(
        '$home/Library/Caches/JetBrains',
        'JetBrains cache',
        'IDE indekslari qayta quriladi',
        'ide',
      ),
      _Spec(
        '$home/Library/Application Support/Code/Cache',
        'VS Code cache',
        'Qayta yaratiladi',
        'ide',
      ),
      _Spec(
        '$home/.pub-cache',
        'Dart pub-cache',
        'Barcha Dart paketlari — pub get qayta yuklaydi (sekin)',
        'dart',
        defaultOn: false,
      ),
    ];

    final items = <CleanItem>[];
    final existing = specs
        .where((s) => Directory(s.path).existsSync())
        .toList();
    onProgress?.call(
      ScanProgress(current: 0, total: 3, label: 'Developer cache'),
    );
    final sizes = await pathSizes(existing.map((e) => e.path).toList());
    for (final s in existing) {
      final size = sizes[s.path] ?? 0;
      if (size <= 0) continue;
      items.add(
        CleanItem(
          path: s.path,
          title: s.title,
          detail: s.detail,
          bytes: size,
          section: ScanSection.developer,
          groupId: s.group,
          groupTitle: _groupTitle(s.group),
          modified: _modifiedOf(s.path),
          selected: s.defaultOn,
        ),
      );
    }

    onProgress?.call(
      ScanProgress(current: 1, total: 3, label: 'Gradle versiyalari'),
    );
    items.addAll(await _scanGradleVersions(gradleVersionsInUse(projects)));

    onProgress?.call(
      ScanProgress(current: 2, total: 3, label: 'Simulyatorlar'),
    );
    final sim = await _scanUnavailableSimulators();
    if (sim != null) items.add(sim);

    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    return items;
  }

  /// Eski Gradle versiyalari. Loyihangiz ishlatadiganlari [inUse] da bo'ladi va
  /// hech qachon belgilanmaydi; qolganlaridan 60 kun tegilmaganlari belgilanadi.
  static Future<List<CleanItem>> _scanGradleVersions(Set<String> inUse) async {
    final roots = ['$home/.gradle/caches', '$home/.gradle/wrapper/dists'];
    final dirs = <String>[];
    for (final root in roots) {
      final d = Directory(root);
      if (!d.existsSync()) continue;
      try {
        for (final e in d.listSync(followLinks: false)) {
          if (e is! Directory) continue;
          final name = e.path.replaceAll(r'\', '/').split('/').last;
          final isVersioned =
              RegExp(r'^\d+(\.\d+)*$').hasMatch(name) ||
              name.startsWith('gradle-');
          if (isVersioned) dirs.add(Safety.normalize(e.path));
        }
      } catch (_) {
        /* ruxsat yo'q */
      }
    }
    if (dirs.isEmpty) return [];
    final sizes = await pathSizes(dirs);
    final cutoff = DateTime.now().subtract(const Duration(days: 60));
    final out = <CleanItem>[];
    for (final p in dirs) {
      final size = sizes[p] ?? 0;
      if (size <= 0) continue;
      final mod = _modifiedOf(p);
      final name = p.replaceAll(r'\', '/').split('/').last;
      final version = _gradleVersionOf(name);
      final protected = version != null && inUse.contains(version);
      final stale = mod != null && mod.isBefore(cutoff);
      out.add(
        CleanItem(
          path: p,
          title: 'Gradle $name',
          detail: protected
              ? 'Loyihangiz shu versiyani ishlatadi — saqlang'
              : stale
              ? 'Ishlatilmagan: ${formatAge(mod)}'
              : 'Yaqinda ishlatilgan (${formatAge(mod)}) — ehtiyot bo\'ling',
          bytes: size,
          section: ScanSection.developer,
          groupId: 'gradle',
          groupTitle: _groupTitle('gradle'),
          modified: mod,
          selected: stale && !protected,
        ),
      );
    }
    return out;
  }

  /// `8.12` yoki `gradle-8.12-all` dan versiya raqamini ajratadi.
  static String? _gradleVersionOf(String dirName) {
    final m = RegExp(
      r'^(?:gradle-)?(\d+(?:\.\d+)*)(?:-(?:all|bin))?$',
    ).firstMatch(dirName);
    return m?.group(1);
  }

  static Future<CleanItem?> _scanUnavailableSimulators() async {
    final root = Directory('$home/Library/Developer/CoreSimulator/Devices');
    if (!root.existsSync()) return null;
    String out;
    try {
      final r = await Process.run('xcrun', ['simctl', 'list', 'devices']);
      out = r.stdout as String;
    } catch (_) {
      return null;
    }
    final ids = <String>[];
    var inUnavailable = false;
    for (final line in out.split('\n')) {
      if (line.trimLeft().startsWith('--')) {
        inUnavailable = line.toLowerCase().contains('unavailable');
        continue;
      }
      if (!inUnavailable) continue;
      final m = RegExp(
        r'\(([0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12})\)',
      ).firstMatch(line);
      if (m != null) ids.add(m.group(1)!);
    }
    if (ids.isEmpty) return null;
    final sizes = await pathSizes(ids.map((id) => '${root.path}/$id').toList());
    final total = sizes.values.fold<int>(0, (a, b) => a + b);
    return CleanItem(
      path: root.path,
      title: '${ids.length} ta ishlamaydigan simulyator',
      detail: 'Runtime o\'chirilgan — qurilmalar foydasiz qolgan',
      bytes: total,
      section: ScanSection.developer,
      groupId: 'simulator',
      groupTitle: _groupTitle('simulator'),
      special: SpecialAction.deleteUnavailableSimulators,
    );
  }

  static String get _local => Safety.normalize(
    Platform.environment['LOCALAPPDATA'] ?? '$home/AppData/Local',
  );
  static String get _roaming => Safety.normalize(
    Platform.environment['APPDATA'] ?? '$home/AppData/Roaming',
  );
  static List<_Spec> get _windowsDeveloperSpecs => [
    _Spec('$_local/npm-cache/_cacache', 'npm cache', 'Qayta yuklanadi', 'node'),
    _Spec('$_local/Yarn/Cache', 'Yarn cache', 'Qayta yuklanadi', 'node'),
    _Spec('$_roaming/Code/Cache', 'VS Code cache', 'Qayta yaratiladi', 'ide'),
    _Spec(
      '$_roaming/Code/CachedData',
      'VS Code cached data',
      'Qayta yaratiladi',
      'ide',
    ),
    _Spec(
      '$_local/Pub/Cache',
      'Dart pub-cache',
      'pub get qayta yuklaydi',
      'dart',
      defaultOn: false,
    ),
    _Spec(
      '$home/.gradle/daemon',
      'Gradle daemon loglari',
      'Loglar',
      'gradle',
      defaultOn: false,
    ),
  ];

  static Future<List<CleanItem>> _scanWindowsSpecs(
    List<_Spec> specs,
    ScanSection section,
  ) async {
    final items = <CleanItem>[];
    for (final s in specs) {
      if (!Directory(s.path).existsSync()) continue;
      final bytes = await pathSize(s.path);
      if (bytes == 0) continue;
      items.add(
        CleanItem(
          path: s.path,
          title: s.title,
          detail: s.detail,
          bytes: bytes,
          section: section,
          groupId: s.group,
          groupTitle: _groupTitle(s.group),
          selected: s.defaultOn,
        ),
      );
    }
    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    return items;
  }

  static String _groupTitle(String id) => switch (id) {
    'xcode' => 'Xcode',
    'simulator' => 'Simulyatorlar',
    'gradle' => 'Gradle',
    'node' => 'Node / npm',
    'cocoapods' => 'CocoaPods',
    'ide' => 'IDE',
    'dart' => 'Dart / Flutter',
    'caches' => 'Ilova cache\'lari',
    'logs' => 'Loglar',
    'temp' => 'Vaqtinchalik fayllar',
    'mail' => 'Mail',
    'browser' => 'Brauzerlar',
    _ => id,
  };

  /// Tizim axlati — ilova cache'lari, loglar, vaqtinchalik fayllar.
  static Future<List<CleanItem>> scanSystem({
    ProgressCallback? onProgress,
  }) async {
    final items = <CleanItem>[];

    onProgress?.call(
      ScanProgress(current: 0, total: 3, label: 'Ilova cache\'lari'),
    );
    if (Platform.isWindows) {
      final root = Directory('$_local/Temp');
      final specs = <_Spec>[];
      if (root.existsSync()) {
        for (final e in root.listSync(followLinks: false)) {
          if (e is! Directory || !Safety.check(e.path).allowed) continue;
          // Keep recent temporary data used by running applications.
          if (!e.statSync().modified.isBefore(
            DateTime.now().subtract(const Duration(days: 7)),
          )) {
            continue;
          }
          specs.add(
            _Spec(
              e.path,
              Safety.normalize(e.path).split('/').last,
              'Eski vaqtinchalik papka',
              'temp',
              defaultOn: false,
            ),
          );
        }
      }
      specs.add(
        _Spec(
          '$_local/CrashDumps',
          'Crash hisobotlari',
          'Nosozlik hisobotlari',
          'logs',
          defaultOn: false,
        ),
      );
      return _scanWindowsSpecs(specs, ScanSection.system);
    }
    final cacheRoot = Directory('$home/Library/Caches');
    final cacheDirs = <String>[];
    if (cacheRoot.existsSync()) {
      try {
        for (final e in cacheRoot.listSync(followLinks: false)) {
          if (e is Directory) cacheDirs.add(Safety.normalize(e.path));
        }
      } catch (_) {
        /* ruxsat yo'q */
      }
    }
    final cacheSizes = await pathSizes(cacheDirs);
    for (final p in cacheDirs) {
      final size = cacheSizes[p] ?? 0;
      // 5 MB dan kichiklarini ko'rsatmaymiz.
      if (size < 5 * 1024 * 1024) {
        continue;
      }
      items.add(
        CleanItem(
          path: p,
          title: p.replaceAll(r'\', '/').split('/').last,
          detail: 'Ilova cache — ilova qayta yaratadi',
          bytes: size,
          section: ScanSection.system,
          groupId: 'caches',
          groupTitle: _groupTitle('caches'),
          modified: _modifiedOf(p),
        ),
      );
    }

    onProgress?.call(ScanProgress(current: 1, total: 3, label: 'Loglar'));
    for (final spec in [
      _Spec(
        '$home/Library/Logs',
        'Foydalanuvchi loglari',
        'Ilova loglari',
        'logs',
      ),
      _Spec(
        '$home/Library/Application Support/CrashReporter',
        'Crash hisobotlari',
        'Nosozlik loglari',
        'logs',
      ),
      _Spec(
        '$home/Library/Containers/com.apple.mail/Data/Library/Mail Downloads',
        'Mail yuklamalari',
        'Xat ilovalarining nusxalari',
        'mail',
        defaultOn: false,
      ),
    ]) {
      if (!Directory(spec.path).existsSync()) continue;
      final size = await pathSize(spec.path);
      if (size <= 0) continue;
      items.add(
        CleanItem(
          path: spec.path,
          title: spec.title,
          detail: spec.detail,
          bytes: size,
          section: ScanSection.system,
          groupId: spec.group,
          groupTitle: _groupTitle(spec.group),
          modified: _modifiedOf(spec.path),
          selected: spec.defaultOn,
        ),
      );
    }

    onProgress?.call(
      ScanProgress(current: 2, total: 3, label: 'Vaqtinchalik fayllar'),
    );
    final tmp = Directory.systemTemp.path;
    if (tmp.startsWith('/private/var/folders/')) {
      final size = await pathSize(tmp);
      if (size > 0) {
        items.add(
          CleanItem(
            path: tmp,
            title: 'Vaqtinchalik fayllar',
            detail: 'Tizim temp papkasi',
            bytes: size,
            section: ScanSection.system,
            groupId: 'temp',
            groupTitle: _groupTitle('temp'),
            selected: false,
          ),
        );
      }
    }

    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    return items;
  }

  /// Maxfiylik — faqat brauzer cache'lari. Tarix, parol, cookie'ga tegilmaydi.
  static Future<List<CleanItem>> scanPrivacy({
    ProgressCallback? onProgress,
  }) async {
    if (Platform.isWindows) {
      final specs = <_Spec>[];
      for (final browser in {
        'Google/Chrome': 'Chrome',
        'Microsoft/Edge': 'Edge',
        'BraveSoftware/Brave-Browser': 'Brave',
      }.entries) {
        final root = Directory('$_local/${browser.key}/User Data');
        if (!root.existsSync()) continue;
        for (final profile
            in root.listSync(followLinks: false).whereType<Directory>()) {
          final name = Safety.normalize(profile.path).split('/').last;
          if (name != 'Default' && !name.startsWith('Profile ')) continue;
          for (final cache in ['Cache', 'Code Cache', 'GPUCache']) {
            specs.add(
              _Spec(
                '${profile.path}/$cache',
                '${browser.value} $name $cache',
                'Tarix, cookie va parollarga tegilmaydi',
                'browser',
                defaultOn: false,
              ),
            );
          }
        }
      }
      return _scanWindowsSpecs(specs, ScanSection.privacy);
    }
    final specs = [
      _Spec(
        '$home/Library/Caches/Google/Chrome',
        'Chrome cache',
        'Tarix va parollarga tegilmaydi',
        'browser',
      ),
      _Spec(
        '$home/Library/Caches/com.apple.Safari',
        'Safari cache',
        'Tarix va parollarga tegilmaydi',
        'browser',
      ),
      _Spec(
        '$home/Library/Caches/Firefox',
        'Firefox cache',
        'Tarix va parollarga tegilmaydi',
        'browser',
      ),
      _Spec(
        '$home/Library/Caches/BraveSoftware',
        'Brave cache',
        'Tarix va parollarga tegilmaydi',
        'browser',
      ),
      _Spec(
        '$home/Library/Caches/com.microsoft.edgemac',
        'Edge cache',
        'Tarix va parollarga tegilmaydi',
        'browser',
      ),
    ];
    onProgress?.call(
      ScanProgress(current: 0, total: 1, label: 'Brauzer cache'),
    );
    final existing = specs.where((s) => Directory(s.path).existsSync());
    final sizes = await pathSizes(existing.map((e) => e.path).toList());
    final items = <CleanItem>[];
    for (final s in existing) {
      final size = sizes[s.path] ?? 0;
      if (size <= 0) continue;
      items.add(
        CleanItem(
          path: s.path,
          title: s.title,
          detail: s.detail,
          bytes: size,
          section: ScanSection.privacy,
          groupId: 'browser',
          groupTitle: _groupTitle('browser'),
          modified: _modifiedOf(s.path),
        ),
      );
    }
    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    return items;
  }

  /// Chiqindi qutisi — har bir element alohida ko'rsatiladi.
  ///
  /// `~/.Trash` macOS'da alohida himoyalangan: Full Disk Access bo'lmasa
  /// `listSync` xato beradi. Xatoni yutib yubormaymiz — bo'lim bo'sh ko'rinib,
  /// "ishlamayapti" degan taassurot qolmasligi uchun holat yuqoriga uzatiladi.
  static Future<List<CleanItem>> scanTrash() async {
    if (Platform.isWindows) return [];
    final trash = Directory('$home/.Trash');
    if (!trash.existsSync()) return [];

    final List<FileSystemEntity> entries;
    try {
      entries = trash.listSync(followLinks: false);
    } catch (_) {
      // Ruxsat yo'q — AppState buni Permissions orqali aniqlaydi.
      return [];
    }
    if (entries.isEmpty) return [];

    final paths = [for (final e in entries) Safety.normalize(e.path)];
    final sizes = await pathSizes(paths);
    final items = <CleanItem>[];
    for (final p in paths) {
      final name = p.replaceAll(r'\', '/').split('/').last;
      final mod = _modifiedOf(p);
      final isDir =
          FileSystemEntity.typeSync(p, followLinks: false) ==
          FileSystemEntityType.directory;
      items.add(
        CleanItem(
          path: p,
          title: name,
          detail: isDir
              ? 'Papka · ${formatAge(mod)} chiqindiga tushgan'
              : 'Fayl · ${formatAge(mod)} chiqindiga tushgan',
          bytes: sizes[p] ?? 0,
          section: ScanSection.trash,
          groupId: 'trash',
          groupTitle: 'Chiqindi qutisi',
          modified: mod,
          selected: false,
        ),
      );
    }
    items.sort((a, b) => b.bytes.compareTo(a.bytes));
    return items;
  }

  /// Katta va eski fayllar. Bular foydalanuvchi fayllari — hech qachon
  /// avtomatik belgilanmaydi.
  static Future<List<CleanItem>> scanLargeFiles({
    required List<String> roots,
    int minBytes = 200 * 1024 * 1024,
    int minAgeDays = 90,
    ProgressCallback? onProgress,
  }) async {
    final results = <CleanItem>[];
    // minAgeDays == 0 — "muddat muhim emas": hamma fayl o'tadi.
    final cutoff = minAgeDays <= 0
        ? DateTime.now().add(const Duration(days: 1))
        : DateTime.now().subtract(Duration(days: minAgeDays));
    for (var i = 0; i < roots.length; i++) {
      final root = roots[i];
      onProgress?.call(
        ScanProgress(
          current: i,
          total: roots.length,
          label: root.replaceAll(r'\', '/').split('/').last,
        ),
      );
      if (!Directory(root).existsSync()) continue;
      final found = await Isolate.run(
        () => _largeFilesSync(root, minBytes, cutoff),
      );
      for (final f in found) {
        results.add(
          CleanItem(
            path: f.path,
            title: f.path.replaceAll(r'\', '/').split('/').last,
            detail:
                '${f.path.replaceFirst('$home/', '~/')} · ${formatAge(f.modified)}',
            bytes: f.size,
            section: ScanSection.largeFiles,
            groupId: 'large',
            groupTitle: 'Katta fayllar',
            modified: f.modified,
            selected: false,
          ),
        );
      }
    }
    results.sort((a, b) => b.bytes.compareTo(a.bytes));
    return results.take(500).toList();
  }
}

class _LargeFile {
  _LargeFile(this.path, this.size, this.modified);
  final String path;
  final int size;
  final DateTime modified;
}

List<_LargeFile> _largeFilesSync(String root, int minBytes, DateTime cutoff) {
  final out = <_LargeFile>[];
  try {
    for (final e in Directory(
      root,
    ).listSync(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      try {
        final st = e.statSync();
        if (st.size >= minBytes && st.modified.isBefore(cutoff)) {
          out.add(_LargeFile(e.path, st.size, st.modified));
        }
      } catch (_) {
        /* ruxsat yo'q */
      }
    }
  } catch (_) {
    /* ruxsat yo'q */
  }
  return out;
}

class _Spec {
  _Spec(
    this.path,
    this.title,
    this.detail,
    this.group, {
    this.defaultOn = true,
  });
  final String path;
  final String title;
  final String detail;
  final String group;
  final bool defaultOn;
}
