import 'package:flutter/material.dart';

/// Tozalash bo'limlari — chap paneldagi bo'limlar bilan bir xil.
enum ScanSection {
  smart('Smart Scan', Icons.auto_awesome_rounded),
  projects('Loyihalar', Icons.folder_special_rounded),
  developer('Developer Junk', Icons.terminal_rounded),
  system('Tizim axlati', Icons.cleaning_services_rounded),
  largeFiles('Katta & Eski', Icons.inventory_2_rounded),
  privacy('Maxfiylik', Icons.shield_moon_rounded),
  trash('Chiqindi qutisi', Icons.delete_sweep_rounded);

  const ScanSection(this.title, this.icon);
  final String title;
  final IconData icon;
}

/// Chap paneldagi sahifalar. Tozalash bo'limlaridan tashqari monitor
/// sahifalari ham bor — ular fayl emas, RAM va CPU bilan ishlaydi.
enum AppPage {
  smart(ScanSection.smart),
  projects(ScanSection.projects),
  developer(ScanSection.developer),
  system(ScanSection.system),
  largeFiles(ScanSection.largeFiles),
  privacy(ScanSection.privacy),
  trash(ScanSection.trash),
  processes(null, 'Jarayonlar', Icons.memory_rounded),
  gameMode(null, 'Game Mode', Icons.sports_esports_rounded);

  const AppPage(this.section, [this._title, this._icon]);

  /// `null` — bu sahifa skanerlash bo'limi emas.
  final ScanSection? section;
  final String? _title;
  final IconData? _icon;

  String get title => section?.title ?? _title!;
  IconData get icon => section?.icon ?? _icon!;
}

/// Bitta o'chirilishi mumkin bo'lgan element.
class CleanItem {
  CleanItem({
    required this.path,
    required this.title,
    required this.detail,
    required this.bytes,
    required this.section,
    required this.groupId,
    required this.groupTitle,
    this.modified,
    this.selected = true,
    this.special,
  });

  final String path;
  final String title;
  final String detail;
  final int bytes;
  final ScanSection section;

  /// Qaysi qoida bu elementni topgani — o'chirishdan oldin qayta tekshiriladi.
  final String groupId;
  final String groupTitle;
  final DateTime? modified;

  /// Fayl tizimidan tashqari amal (masalan `simctl delete unavailable`).
  final SpecialAction? special;

  bool selected;

  CleanItem copyWith({int? bytes, bool? selected}) => CleanItem(
    path: path,
    title: title,
    detail: detail,
    bytes: bytes ?? this.bytes,
    section: section,
    groupId: groupId,
    groupTitle: groupTitle,
    modified: modified,
    selected: selected ?? this.selected,
    special: special,
  );
}

/// Fayl o'chirish emas, tashqi buyruq talab qiladigan amallar.
enum SpecialAction { deleteUnavailableSimulators }

/// Foydalanuvchi qo'shgan loyiha papkasi (eslab qolinadi).
class ProjectEntry {
  ProjectEntry({
    required this.path,
    this.enabled = true,
    this.lastCleaned,
    this.lastFreedBytes = 0,
  });

  final String path;
  bool enabled;
  DateTime? lastCleaned;
  int lastFreedBytes;

  String get name =>
      path.replaceAll(r'\', '/').split('/').where((s) => s.isNotEmpty).last;

  Map<String, dynamic> toJson() => {
    'path': path,
    'enabled': enabled,
    'lastCleaned': lastCleaned?.toIso8601String(),
    'lastFreedBytes': lastFreedBytes,
  };

  static ProjectEntry fromJson(Map<String, dynamic> j) => ProjectEntry(
    path: j['path'] as String,
    enabled: j['enabled'] as bool? ?? true,
    lastCleaned: j['lastCleaned'] == null
        ? null
        : DateTime.tryParse(j['lastCleaned'] as String),
    lastFreedBytes: (j['lastFreedBytes'] as num?)?.toInt() ?? 0,
  );
}

/// Skanerlash jarayonining holati.
class ScanProgress {
  const ScanProgress({
    required this.current,
    required this.total,
    required this.label,
  });

  final int current;
  final int total;
  final String label;

  double get fraction => total == 0 ? 0 : (current / total).clamp(0.0, 1.0);
}
