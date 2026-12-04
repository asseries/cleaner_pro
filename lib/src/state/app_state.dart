import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/models.dart';
import '../services/cleaner.dart';
import '../services/permissions.dart';
import '../services/safety.dart';
import '../services/scanner.dart';
import '../services/store.dart';

/// Ilovaning butun holati — bo'limlar, topilgan elementlar, skaner jarayoni.
class AppState extends ChangeNotifier {
  AppState(this._store) {
    projects = _store.loadProjects();
    mode = _store.loadMode();
    totalFreed = _store.loadTotalFreed();
    largeRoots = _store.loadLargeRoots().toList();
    if (largeRoots.isEmpty) largeRoots = _defaultLargeRoots();
    largeMinBytes = _store.loadLargeMinBytes();
    largeMinAgeDays = _store.loadLargeMinAgeDays();
    // Sinxron va so'rovsiz — TCC oynasi faqat foydalanuvchi shu bo'limga
    // kirganda chiqadi.
    fullDiskAccess = Permissions.hasFullDiskAccess();
    refreshDisk();
  }

  /// Birinchi ishga tushirishda Katta & Eski bo'limi bo'sh turmasin.
  static List<String> _defaultLargeRoots() {
    final home = Safety.home;
    return [
      for (final d in const ['Downloads', 'Desktop', 'Movies'])
        if (Directory('$home/$d').existsSync()) '$home/$d',
    ];
  }

  final Store _store;

  List<ProjectEntry> projects = [];
  List<String> largeRoots = [];
  int largeMinBytes = 200 * 1024 * 1024;
  int largeMinAgeDays = 90;
  CleanMode mode = CleanMode.toTrash;
  int totalFreed = 0;

  int freeDisk = 0;
  int totalDisk = 0;

  /// Bo'lim -> topilgan elementlar.
  final Map<ScanSection, List<CleanItem>> results = {};

  /// Kamida bir marta skanerlangan bo'limlar — "hech narsa topilmadi" ni
  /// "hali skanerlanmagan" dan ajratish uchun.
  final Set<ScanSection> scanned = {};

  bool hasScanned(ScanSection s) => scanned.contains(s);

  ScanSection? scanningSection;
  bool get isScanning => scanningSection != null;
  ScanProgress progress = const ScanProgress(current: 0, total: 0, label: '');

  bool isCleaning = false;
  CleanResult? lastResult;

  /// Bo'lim -> o'qib bo'lmagan yo'llar. Bo'sh bo'lmasa bo'limda ruxsat
  /// muammosi bor va foydalanuvchiga aniq nima qilish kerakligi aytiladi.
  final Map<ScanSection, List<AccessResult>> denied = {};

  bool fullDiskAccess = false;

  List<AccessResult> deniedOf(ScanSection s) => denied[s] ?? const [];

  /// Ruxsatlarni qaytadan tekshiradi — Sozlamalardan qaytgach chaqiriladi.
  Future<void> refreshPermissions() async {
    fullDiskAccess = Permissions.hasFullDiskAccess();
    denied[ScanSection.largeFiles] = await Permissions.unreadable(largeRoots);
    final trash = await Permissions.probeTrash();
    denied[ScanSection.trash] = trash.readable ? const [] : [trash];
    notifyListeners();
  }

  // ---------------------------------------------------------------- loyihalar

  Future<void> addProject(String path) async {
    if (projects.any((p) => p.path == path)) return;
    projects = [...projects, ProjectEntry(path: path)];
    await _store.saveProjects(projects);
    notifyListeners();
  }

  Future<void> removeProject(String path) async {
    projects = projects.where((p) => p.path != path).toList();
    results[ScanSection.projects]?.removeWhere((i) => i.path.startsWith(path));
    await _store.saveProjects(projects);
    notifyListeners();
  }

  Future<void> toggleProject(String path, bool enabled) async {
    for (final p in projects) {
      if (p.path == path) p.enabled = enabled;
    }
    await _store.saveProjects(projects);
    notifyListeners();
  }

  Future<void> addLargeRoot(String path) async {
    if (largeRoots.contains(path)) return;
    largeRoots = [...largeRoots, path];
    await _store.saveLargeRoots(largeRoots);
    denied[ScanSection.largeFiles] = await Permissions.unreadable(largeRoots);
    notifyListeners();
  }

  Future<void> removeLargeRoot(String path) async {
    largeRoots = largeRoots.where((p) => p != path).toList();
    await _store.saveLargeRoots(largeRoots);
    denied[ScanSection.largeFiles] = await Permissions.unreadable(largeRoots);
    notifyListeners();
  }

  Future<void> setLargeMinBytes(int bytes) async {
    largeMinBytes = bytes;
    await _store.saveLargeMinBytes(bytes);
    notifyListeners();
  }

  Future<void> setLargeMinAgeDays(int days) async {
    largeMinAgeDays = days;
    await _store.saveLargeMinAgeDays(days);
    notifyListeners();
  }

  Future<void> setMode(CleanMode m) async {
    mode = m;
    await _store.saveMode(m);
    notifyListeners();
  }

  // ------------------------------------------------------------------ skaner

  Future<void> scan(ScanSection section) async {
    if (isScanning) return;
    scanningSection = section;
    progress = ScanProgress(current: 0, total: 1, label: 'Boshlanmoqda…');
    notifyListeners();

    void onProgress(ScanProgress p) {
      progress = p;
      notifyListeners();
    }

    try {
      switch (section) {
        case ScanSection.smart:
          await _smartScan(onProgress);
        case ScanSection.projects:
          results[section] = await Scanner.scanProjects(
            projects,
            onProgress: onProgress,
          );
        case ScanSection.developer:
          results[section] = await Scanner.scanDeveloper(
            projects: projects,
            onProgress: onProgress,
          );
        case ScanSection.system:
          results[section] = await Scanner.scanSystem(onProgress: onProgress);
        case ScanSection.privacy:
          results[section] = await Scanner.scanPrivacy(onProgress: onProgress);
        case ScanSection.trash:
          results[section] = await Scanner.scanTrash();
        case ScanSection.largeFiles:
          results[section] = await Scanner.scanLargeFiles(
            roots: largeRoots,
            minBytes: largeMinBytes,
            minAgeDays: largeMinAgeDays,
            onProgress: onProgress,
          );
      }
      // Bo'sh natija ruxsat yo'qligidanmi yoki chindan ham toza-mi —
      // shuni aniqlab qo'yamiz.
      if (section == ScanSection.largeFiles ||
          section == ScanSection.trash ||
          section == ScanSection.smart) {
        await refreshPermissions();
      }
    } finally {
      scanned.add(section);
      scanningSection = null;
      notifyListeners();
    }
    await refreshDisk();
  }

  Future<void> _smartScan(ProgressCallback onProgress) async {
    final sections = [
      ScanSection.projects,
      ScanSection.developer,
      ScanSection.system,
      ScanSection.privacy,
      ScanSection.trash,
    ];
    for (var i = 0; i < sections.length; i++) {
      final s = sections[i];
      onProgress(
        ScanProgress(current: i, total: sections.length, label: s.title),
      );
      switch (s) {
        case ScanSection.projects:
          results[s] = await Scanner.scanProjects(projects);
        case ScanSection.developer:
          results[s] = await Scanner.scanDeveloper(projects: projects);
        case ScanSection.system:
          results[s] = await Scanner.scanSystem();
        case ScanSection.privacy:
          results[s] = await Scanner.scanPrivacy();
        case ScanSection.trash:
          results[s] = await Scanner.scanTrash();
        default:
          break;
      }
      scanned.add(s);
      notifyListeners();
    }
    results[ScanSection.smart] = [for (final s in sections) ...?results[s]]
      ..sort((a, b) => b.bytes.compareTo(a.bytes));
  }

  // ---------------------------------------------------------------- tanlovlar

  List<CleanItem> itemsOf(ScanSection s) => results[s] ?? const [];

  List<CleanItem> selectedOf(ScanSection s) =>
      itemsOf(s).where((i) => i.selected).toList();

  int selectedBytes(ScanSection s) =>
      selectedOf(s).fold(0, (a, i) => a + i.bytes);

  int totalBytes(ScanSection s) => itemsOf(s).fold(0, (a, i) => a + i.bytes);

  void toggleItem(CleanItem item, bool value) {
    item.selected = value;
    // Smart Scan boshqa bo'limlar bilan bir xil obyektlarni ko'rsatadi.
    notifyListeners();
  }

  void setAll(ScanSection s, bool value) {
    for (final i in itemsOf(s)) {
      i.selected = value;
    }
    notifyListeners();
  }

  // --------------------------------------------------------------- tozalash

  Future<CleanResult> cleanSection(ScanSection section) async {
    final items = selectedOf(section);
    if (items.isEmpty || isCleaning) {
      return CleanResult(freedBytes: 0, succeeded: 0, failures: {});
    }
    isCleaning = true;
    progress = ScanProgress(current: 0, total: items.length, label: '');
    notifyListeners();

    final result = await Cleaner.clean(
      items,
      mode: mode,
      projectRoots: projects
          .where((p) => p.enabled)
          .map((p) => p.path)
          .toList(),
      onProgress: (p) {
        progress = p;
        notifyListeners();
      },
    );

    // Muvaffaqiyatli o'chirilganlarni ro'yxatdan olib tashlaymiz.
    final failed = result.failures.keys.toSet();
    for (final entry in results.entries) {
      entry.value.removeWhere(
        (i) => items.contains(i) && !failed.contains(i.path),
      );
    }

    totalFreed += result.freedBytes;
    await _store.addFreed(result.freedBytes);

    // Loyiha statistikasi.
    final now = DateTime.now();
    for (final p in projects) {
      final freedHere = items
          .where(
            (i) => i.path.startsWith('${p.path}/') && !failed.contains(i.path),
          )
          .fold<int>(0, (a, i) => a + i.bytes);
      if (freedHere > 0) {
        p.lastCleaned = now;
        p.lastFreedBytes = freedHere;
      }
    }
    await _store.saveProjects(projects);

    isCleaning = false;
    lastResult = result;
    notifyListeners();
    await refreshDisk();
    return result;
  }

  Future<void> refreshDisk() async {
    freeDisk = await Cleaner.freeDiskBytes();
    totalDisk = await Cleaner.totalDiskBytes();
    notifyListeners();
  }
}
