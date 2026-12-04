import 'dart:io';

/// Ikkinchi himoya qatlami.
///
/// Skaner faqat ma'lum qoidalar bo'yicha element qo'shadi, lekin o'chirishdan
/// oldin har bir yo'l shu yerdan yana bir marta o'tadi. Qoidada xato bo'lsa
/// ham foydalanuvchi fayllari o'chib ketmasligi uchun.
class Safety {
  Safety._();

  static final String home = normalize(
    Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? '',
  );

  /// Bu papkalarning o'zini hech qachon o'chirmaymiz (ichidagi junk mumkin).
  static final Set<String> _neverDelete = {
    '/',
    '/System',
    '/Library',
    '/Applications',
    '/Users',
    '/private',
    '/usr',
    '/bin',
    '/etc',
    '/opt',
    '/var',
    home,
    '$home/Documents',
    '$home/Desktop',
    '$home/Downloads',
    '$home/Pictures',
    '$home/Movies',
    '$home/Music',
    '$home/Library',
    '$home/Library/Application Support',
    '$home/Library/Preferences',
    '$home/Library/Keychains',
    '$home/Library/Caches',
    '$home/Library/Containers',
    '$home/Library/Mobile Documents',
    '$home/.ssh',
    '$home/.gnupg',
    '$home/.gradle',
    '$home/.config',
    '$home/.pub-cache',
  };

  /// Yo'lda uchrashi taqiqlangan bo'laklar — manba kodi va sirlar.
  static final List<String> _forbiddenSegments = [
    '/.ssh/',
    '/.gnupg/',
    '/Keychains/',
    '/Mobile Documents/',
    '/.git/', // .git ning o'zi ham, ichi ham
  ];

  /// Loyiha ichida o'chirilishi mumkin bo'lgan papka nomlari.
  /// Skaner faqat shu nomlarni topadi, guard shu ro'yxatga qarab tasdiqlaydi.
  static const Set<String> regenerableDirNames = {
    'build',
    '.dart_tool',
    '.gradle',
    'Pods',
    '.symlinks',
    'node_modules',
    '.next',
    '.nuxt',
    '.turbo',
    '.parcel-cache',
    'dist',
    'target',
    '__pycache__',
    '.pytest_cache',
    '.mypy_cache',
    'DerivedData',
    '.expo',
    'Carthage',
    '.cxx',
  };

  static String normalize(String path) {
    var p = path.replaceAll(r'\', '/');
    while (p.length > 1 && p.endsWith('/')) {
      p = p.substring(0, p.length - 1);
    }
    return p;
  }

  static SafetyVerdict _checkWindows(
    String path, {
    List<String> projectRoots = const [],
  }) {
    final p = path.toLowerCase();
    if (!RegExp(r'^[a-z]:/').hasMatch(p) ||
        p.contains('//') ||
        p
            .split('/')
            .any(
              (s) =>
                  s == '..' || s == '.' || s.endsWith(' ') || s.endsWith('.'),
            ) ||
        p.substring(2).contains(':')) {
      return const SafetyVerdict.blocked('Noto‘g‘ri yoki nisbiy yo‘l');
    }
    final h = home.toLowerCase();
    for (final root in [
      Platform.environment['WINDIR'],
      Platform.environment['ProgramFiles'],
      Platform.environment['ProgramFiles(x86)'],
      Platform.environment['ProgramData'],
    ]) {
      if (root == null || root.isEmpty) continue;
      final r = normalize(root).toLowerCase();
      if (p == r || p.startsWith('$r/')) {
        return const SafetyVerdict.blocked('Windows tizim papkasi');
      }
    }
    final insideProject = projectRoots.any((root) {
      final r = normalize(root).toLowerCase();
      return RegExp(r'^[a-z]:/').hasMatch(r) &&
          r.length > 3 &&
          p.startsWith('$r/');
    });
    if (h.isEmpty || (!p.startsWith('$h/') && !insideProject)) {
      return const SafetyVerdict.blocked('Foydalanuvchi papkasidan tashqarida');
    }
    final protected = {
      ..._neverDelete.map((e) => normalize(e).toLowerCase()),
      '$h/appdata',
      '$h/appdata/local',
      '$h/appdata/roaming',
      '$h/appdata/locallow',
      '$h/appdata/local/temp',
      '$h/videos',
      '$h/onedrive',
      '$h/saved games',
      '$h/contacts',
      '$h/favorites',
    };
    if (protected.contains(p) ||
        p
            .split('/')
            .any(
              (s) => [
                '.git',
                '.ssh',
                '.gnupg',
                'credentials',
                'vault',
                'protect',
              ].contains(s),
            )) {
      return const SafetyVerdict.blocked('Himoyalangan papka');
    }
    // Reject junctions and symlinks in every ancestor as well as the target.
    var current = Directory(path).absolute.path;
    while (true) {
      if (FileSystemEntity.isLinkSync(current)) {
        return const SafetyVerdict.blocked('Symlink yoki junction');
      }
      try {
        final type = FileSystemEntity.typeSync(current, followLinks: false);
        if (type != FileSystemEntityType.notFound) {
          final resolved = normalize(
            type == FileSystemEntityType.directory
                ? Directory(current).resolveSymbolicLinksSync()
                : File(current).resolveSymbolicLinksSync(),
          ).toLowerCase();
          if (resolved != normalize(current).toLowerCase()) {
            return const SafetyVerdict.blocked(
              'Yo‘l boshqa joyga yo‘naltirilgan',
            );
          }
        }
      } on FileSystemException {
        return const SafetyVerdict.blocked('Yo‘lni tekshirib bo‘lmadi');
      }
      final parent = Directory(current).parent.path;
      if (parent == current) break;
      current = parent;
    }
    return const SafetyVerdict.allowed();
  }

  static bool isSymlink(String path) =>
      FileSystemEntity.isLinkSync(normalize(path));

  /// Yo'lni o'chirish xavfsizmi?
  static SafetyVerdict check(String path) {
    final p = normalize(path);

    if (Platform.isWindows) return _checkWindows(p);
    if (p.isEmpty || !p.startsWith('/')) {
      return const SafetyVerdict.blocked('Yo\'l absolut emas');
    }
    if (p.contains('/../') || p.endsWith('/..')) {
      return const SafetyVerdict.blocked('Yo\'lda ".." bor');
    }
    if (_neverDelete.contains(p)) {
      return const SafetyVerdict.blocked('Himoyalangan papkaning o\'zi');
    }
    for (final seg in _forbiddenSegments) {
      if ('$p/'.contains(seg)) {
        return SafetyVerdict.blocked('Taqiqlangan bo\'lak: $seg');
      }
    }
    // Chuqurlik: /Users/name/x — kamida 4 bo'lak.
    final depth = p.split('/').where((s) => s.isNotEmpty).length;
    if (depth < 3) {
      return const SafetyVerdict.blocked('Juda yuqori darajadagi papka');
    }
    // Uy papkasidan yoki /private/var/folders dan tashqarida ishlamaymiz.
    if (!p.startsWith('$home/') && !p.startsWith('/private/var/folders/')) {
      return const SafetyVerdict.blocked('Uy papkasidan tashqarida');
    }
    if (isSymlink(p)) {
      return const SafetyVerdict.blocked('Symlink — asl fayl xavf ostida');
    }
    return const SafetyVerdict.allowed();
  }

  /// Chiqindi qutisidagi element. `~/.Trash/` ichida bo'lishi shart —
  /// u yerda `.git` yoki boshqa "taqiqlangan" nomli papka bo'lishi normal,
  /// chunki foydalanuvchi uni allaqachon o'chirgan.
  static SafetyVerdict checkTrashItem(String path) {
    final p = normalize(path);
    final root = '$home/.Trash';
    if (!p.startsWith('$root/')) {
      return const SafetyVerdict.blocked('Chiqindi qutisidan tashqarida');
    }
    if (p.contains('/../') || p.endsWith('/..')) {
      return const SafetyVerdict.blocked('Yo\'lda ".." bor');
    }
    if (p == root) {
      return const SafetyVerdict.blocked('Chiqindi papkasining o\'zi');
    }
    return const SafetyVerdict.allowed();
  }

  /// Loyiha ichidagi papka uchun qo'shimcha tekshiruv: nomi qayta
  /// yaratiluvchilar ro'yxatida bo'lishi shart.
  static SafetyVerdict checkProjectArtifact(
    String path, {
    List<String> projectRoots = const [],
  }) {
    final base = Platform.isWindows
        ? _checkWindows(normalize(path), projectRoots: projectRoots)
        : check(path);
    if (!base.allowed) return base;
    final name = normalize(path).split('/').last;
    if (!regenerableDirNames.contains(name)) {
      return SafetyVerdict.blocked('"$name" qayta yaratiluvchi papka emas');
    }
    return const SafetyVerdict.allowed();
  }
}

class SafetyVerdict {
  const SafetyVerdict.allowed() : allowed = true, reason = '';
  const SafetyVerdict.blocked(this.reason) : allowed = false;

  final bool allowed;
  final String reason;
}
