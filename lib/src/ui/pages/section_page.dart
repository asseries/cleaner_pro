import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/models.dart';
import '../../services/cleaner.dart';
import '../../services/safety.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/item_tile.dart';
import '../widgets/permission_banner.dart';
import '../widgets/scan_orb.dart';

/// Barcha bo'limlar uchun umumiy sahifa: sarlavha, orb, ro'yxat, amal paneli.
class SectionPage extends StatelessWidget {
  const SectionPage({
    super.key,
    required this.state,
    required this.section,
    required this.accent,
    required this.subtitle,
    this.emptyHint,
    this.header,
    this.canScan = true,
  });

  final AppState state;
  final ScanSection section;
  final Color accent;
  final String subtitle;

  /// Ro'yxat bo'sh bo'lganda ko'rsatiladigan maslahat.
  final String? emptyHint;

  /// Ro'yxat ustidagi qo'shimcha panel (masalan loyihalar boshqaruvi).
  final Widget? header;

  final bool canScan;

  @override
  Widget build(BuildContext context) {
    final items = state.itemsOf(section);
    final scanning = state.scanningSection == section;
    final selectedBytes = state.selectedBytes(section);
    final maxBytes = items.isEmpty ? 0 : items.first.bytes;

    final denied = state.deniedOf(section);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Header(section: section, subtitle: subtitle, accent: accent),
        if (denied.isNotEmpty) ...[
          const SizedBox(height: 16),
          PermissionBanner(
            denied: denied,
            fullDiskAccess: state.fullDiskAccess,
            onRecheck: state.refreshPermissions,
          ),
        ],
        if (header != null) ...[const SizedBox(height: 18), header!],
        const SizedBox(height: 18),
        Expanded(
          child: items.isEmpty
              ? _EmptyState(
                  state: state,
                  section: section,
                  accent: accent,
                  scanning: scanning,
                  hint: emptyHint,
                  canScan: canScan,
                )
              : _ResultList(
                  state: state,
                  section: section,
                  accent: accent,
                  maxBytes: maxBytes,
                ),
        ),
        if (items.isNotEmpty) ...[
          const SizedBox(height: 14),
          _ActionBar(
            state: state,
            section: section,
            accent: accent,
            selectedBytes: selectedBytes,
          ),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.section,
    required this.subtitle,
    required this.accent,
  });

  final ScanSection section;
  final String subtitle;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: accent.withValues(alpha: 0.3)),
          ),
          child: Icon(section.icon, color: accent, size: 21),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                section.title,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textFaint,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.state,
    required this.section,
    required this.accent,
    required this.scanning,
    required this.canScan,
    this.hint,
  });

  final AppState state;
  final ScanSection section;
  final Color accent;
  final bool scanning;
  final bool canScan;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final p = state.progress;
    // Skan tugagan, lekin ro'yxat bo'sh — bu ham natija, aytib turishimiz kerak.
    final clean = !scanning && state.hasScanned(section);

    final String top;
    final String bottom;
    if (scanning) {
      top = '${(p.fraction * 100).round()}%';
      bottom = p.label.isEmpty ? 'Skanerlanmoqda…' : p.label;
    } else if (clean) {
      top = state.deniedOf(section).isEmpty ? 'Toza' : 'Yopiq';
      bottom = _cleanMessage();
    } else {
      top = 'Tayyor';
      bottom = hint ?? 'Skanerlashni boshlang';
    }

    // Oyna past bo'lsa orb kichrayadi — pastdan chiqib ketmasin.
    return LayoutBuilder(
      builder: (context, box) {
        final orbSize = (box.maxHeight - 130).clamp(120.0, 236.0);
        return SingleChildScrollView(
          child: SizedBox(
            height: box.maxHeight,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ScanOrb(
                    size: orbSize,
                    scanning: scanning,
                    progress: scanning ? p.fraction : (clean ? 1 : 0),
                    accent: clean ? AppColors.success : accent,
                    centerTop: top,
                    centerBottom: bottom,
                    onTap: scanning || !canScan
                        ? null
                        : () => state.scan(section),
                  ),
                  SizedBox(height: orbSize > 200 ? 30 : 18),
                  if (!canScan)
                    Text(
                      hint ?? 'Skanerlash uchun avval papka qo\'shing',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.warning,
                      ),
                    )
                  else
                    GradientButton(
                      label: scanning
                          ? 'Skanerlanmoqda…'
                          : (clean ? 'Qayta skanerlash' : 'Skanerlash'),
                      icon: clean ? Icons.refresh_rounded : Icons.radar_rounded,
                      busy: scanning,
                      gradient: clean ? AppColors.successGradient : null,
                      onPressed: scanning ? null : () => state.scan(section),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  /// Bo'sh natijaning sababi — foydalanuvchi nima bo'lganini bilsin.
  String _cleanMessage() {
    if (state.deniedOf(section).isNotEmpty) return 'Ruxsat yo\'q';
    return _emptyMessage();
  }

  String _emptyMessage() => switch (section) {
    ScanSection.trash => 'Chiqindi qutisi allaqachon bo\'sh',
    ScanSection.largeFiles =>
      'Chegaralarga mos fayl yo\'q — hajm yoki muddatni pasaytiring',
    ScanSection.projects => 'Loyihalarda tozalanadigan artefakt yo\'q',
    ScanSection.privacy => 'Brauzer cache\'lari toza',
    _ => 'Tozalanadigan narsa topilmadi',
  };
}

class _ResultList extends StatelessWidget {
  const _ResultList({
    required this.state,
    required this.section,
    required this.accent,
    required this.maxBytes,
  });

  final AppState state;
  final ScanSection section;
  final Color accent;
  final int maxBytes;

  @override
  Widget build(BuildContext context) {
    // Guruhlar bo'yicha ajratamiz.
    final items = state.itemsOf(section);
    final groups = <String, List<CleanItem>>{};
    for (final i in items) {
      groups.putIfAbsent(i.groupId, () => []).add(i);
    }
    final entries = groups.entries.toList()
      ..sort((a, b) {
        final sa = a.value.fold<int>(0, (x, i) => x + i.bytes);
        final sb = b.value.fold<int>(0, (x, i) => x + i.bytes);
        return sb.compareTo(sa);
      });

    var index = 0;
    return ListView(
      padding: const EdgeInsets.only(right: 6),
      children: [
        for (final e in entries) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 9, top: 4),
            child: Row(
              children: [
                Text(
                  e.value.first.groupTitle,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: AppColors.textDim,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(child: Container(height: 1, color: AppColors.stroke)),
                const SizedBox(width: 10),
                Text(
                  formatBytes(e.value.fold<int>(0, (x, i) => x + i.bytes)),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textFaint,
                  ),
                ),
              ],
            ),
          ),
          for (final item in e.value)
            ItemTile(
              item: item,
              maxBytes: maxBytes,
              accent: accent,
              index: index++,
              onToggle: (v) => state.toggleItem(item, v),
            ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.state,
    required this.section,
    required this.accent,
    required this.selectedBytes,
  });

  final AppState state;
  final ScanSection section;
  final Color accent;
  final int selectedBytes;

  @override
  Widget build(BuildContext context) {
    final selected = state.selectedOf(section).length;
    final total = state.itemsOf(section).length;
    final busy = state.isCleaning;
    // Chiqindidagi elementni qayta chiqindiga yuborib bo'lmaydi.
    final permanent =
        state.mode == CleanMode.permanent || section == ScanSection.trash;

    return GlassPanel(
      strong: true,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: selectedBytes.toDouble()),
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                builder: (_, v, _) => ShaderMask(
                  shaderCallback: (r) =>
                      AppColors.accentGradient.createShader(r),
                  child: Text(
                    formatBytes(v.round()),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      letterSpacing: -0.6,
                    ),
                  ),
                ),
              ),
              Text(
                '$selected / $total element tanlangan',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textFaint,
                ),
              ),
            ],
          ),
          const Spacer(),
          GhostButton(
            label: selected == total ? 'Bekor qilish' : 'Hammasi',
            icon: selected == total
                ? Icons.remove_done_rounded
                : Icons.done_all_rounded,
            onPressed: busy
                ? null
                : () => state.setAll(section, selected != total),
          ),
          const SizedBox(width: 9),
          GhostButton(
            label: 'Qayta skan',
            icon: Icons.refresh_rounded,
            onPressed: busy || state.isScanning
                ? null
                : () => state.scan(section),
          ),
          const SizedBox(width: 12),
          GradientButton(
            label: permanent ? 'Butunlay o\'chirish' : 'Chiqindiga yuborish',
            icon: Icons.auto_delete_rounded,
            busy: busy,
            gradient: permanent
                ? const LinearGradient(
                    colors: [AppColors.danger, Color(0xFFFF8A5C)],
                  )
                : null,
            onPressed: selected == 0 || busy
                ? null
                : () => _confirmAndClean(context),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmAndClean(BuildContext context) async {
    final items = state.selectedOf(section);
    final permanent =
        state.mode == CleanMode.permanent || section == ScanSection.trash;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => _ConfirmDialog(
        count: items.length,
        bytes: selectedBytes,
        permanent: permanent,
        sample: items.take(6).map((e) => e.path).toList(),
      ),
    );
    if (ok != true || !context.mounted) return;

    final result = await state.cleanSection(section);
    if (!context.mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: result.failures.isEmpty
            ? const Color(0xFF14332B)
            : const Color(0xFF3A1E28),
        behavior: SnackBarBehavior.floating,
        width: 460,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(
          result.failures.isEmpty
              ? '${formatBytes(result.freedBytes)} bo\'shatildi · '
                    '${result.succeeded} element'
              : '${formatBytes(result.freedBytes)} bo\'shatildi · '
                    '${result.failures.length} ta xato',
          style: const TextStyle(fontSize: 13),
        ),
      ),
    );
  }
}

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({
    required this.count,
    required this.bytes,
    required this.permanent,
    required this.sample,
  });

  final int count;
  final int bytes;
  final bool permanent;
  final List<String> sample;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: GlassPanel(
          strong: true,
          padding: const EdgeInsets.all(24),
          borderColor: permanent
              ? AppColors.danger.withValues(alpha: 0.4)
              : AppColors.strokeStrong,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    permanent
                        ? Icons.warning_amber_rounded
                        : Icons.delete_outline_rounded,
                    color: permanent ? AppColors.danger : AppColors.accent2,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    permanent ? 'Butunlay o\'chirish' : 'Chiqindiga yuborish',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                '$count ta element · ${formatBytes(bytes)}',
                style: const TextStyle(fontSize: 14, color: AppColors.textDim),
              ),
              const SizedBox(height: 6),
              Text(
                permanent
                    ? 'Bu amalni orqaga qaytarib bo\'lmaydi.'
                    : 'Tizim chiqindi qutisiga ko\'chiriladi — kerak bo\'lsa '
                          'qaytarib olasiz.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: permanent ? AppColors.danger : AppColors.textFaint,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                constraints: const BoxConstraints(maxHeight: 150),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final p in sample)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            p.replaceFirst(Safety.home, '~'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textFaint,
                              fontFamily: 'Menlo',
                            ),
                          ),
                        ),
                      if (count > sample.length)
                        Text(
                          '… va yana ${count - sample.length} ta',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textFaint,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  GhostButton(
                    label: 'Bekor',
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: 10),
                  GradientButton(
                    label: 'Tasdiqlash',
                    compact: true,
                    gradient: permanent
                        ? const LinearGradient(
                            colors: [AppColors.danger, Color(0xFFFF8A5C)],
                          )
                        : null,
                    onPressed: () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
