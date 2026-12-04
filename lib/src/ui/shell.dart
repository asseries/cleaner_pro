import 'package:flutter/material.dart';

import '../core/format.dart';
import '../models/models.dart';
import '../services/cleaner.dart';
import '../state/app_state.dart';
import '../state/game_state.dart';
import '../state/process_state.dart';
import 'pages/game_mode_page.dart';
import 'pages/large_files_page.dart';
import 'pages/processes_page.dart';
import 'pages/projects_page.dart';
import 'pages/section_page.dart';
import 'theme.dart';
import 'widgets/aurora_background.dart';

class Shell extends StatefulWidget {
  const Shell({
    super.key,
    required this.state,
    required this.monitor,
    required this.game,
  });

  final AppState state;
  final ProcessMonitor monitor;
  final GameMode game;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  AppPage _page = AppPage.smart;

  /// Ruxsat talab qiladigan bo'limga kirganda holatni yangilaymiz —
  /// macOS so'rov oynasi aynan shu paytda chiqadi.
  void _select(AppPage page) {
    setState(() => _page = page);
    if (page == AppPage.largeFiles || page == AppPage.trash) {
      widget.state.refreshPermissions();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    return AnimatedBuilder(
      animation: state,
      builder: (context, _) {
        return Scaffold(
          backgroundColor: AppColors.bg,
          body: AuroraBackground(
            intensity: state.isScanning ? 1.6 : 1,
            child: Row(
              children: [
                _Sidebar(state: state, current: _page, onSelect: _select),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(26, 26, 26, 22),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 260),
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position:
                              Tween(
                                begin: const Offset(0.02, 0),
                                end: Offset.zero,
                              ).animate(
                                CurvedAnimation(
                                  parent: anim,
                                  curve: Curves.easeOutCubic,
                                ),
                              ),
                          child: child,
                        ),
                      ),
                      child: KeyedSubtree(
                        key: ValueKey(_page),
                        child: _buildPage(state),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPage(AppState state) {
    final accent = AppColors.forSection(_page.index);
    switch (_page) {
      case AppPage.processes:
        return ProcessesPage(monitor: widget.monitor, accent: accent);
      case AppPage.gameMode:
        return GameModePage(game: widget.game, accent: accent);
      case AppPage.projects:
        return ProjectsPage(state: state, accent: accent);
      case AppPage.largeFiles:
        return LargeFilesPage(state: state, accent: accent);
      case AppPage.smart:
        return SectionPage(
          state: state,
          section: ScanSection.smart,
          accent: accent,
          subtitle:
              'Barcha bo\'limlarni bir yo\'la tekshiradi — loyihalar, '
              'developer cache, tizim axlati, brauzer va chiqindi.',
          emptyHint: 'Bir bosishda hammasini tekshiring',
        );
      case AppPage.developer:
        return SectionPage(
          state: state,
          section: ScanSection.developer,
          accent: accent,
          subtitle:
              'Xcode, Gradle, npm, CocoaPods cache\'lari va ishlamaydigan '
              'simulyatorlar.',
        );
      case AppPage.system:
        return SectionPage(
          state: state,
          section: ScanSection.system,
          accent: accent,
          subtitle: 'Ilova cache\'lari, loglar va vaqtinchalik fayllar.',
        );
      case AppPage.privacy:
        return SectionPage(
          state: state,
          section: ScanSection.privacy,
          accent: accent,
          subtitle:
              'Faqat brauzer cache\'lari tozalanadi. Tarix, parol va '
              'cookie\'larga tegilmaydi.',
        );
      case AppPage.trash:
        return SectionPage(
          state: state,
          section: ScanSection.trash,
          accent: accent,
          subtitle:
              'Chiqindi qutisidagi elementlar. Tanlaganlaringiz butunlay '
              'o\'chiriladi.',
          emptyHint: 'Chiqindi qutisini tekshiring',
        );
    }
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.state,
    required this.current,
    required this.onSelect,
  });

  final AppState state;
  final AppPage current;
  final ValueChanged<AppPage> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 246,
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: AppColors.stroke)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 34),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Image.asset(
                  'assets/branding/cleaner-pro.png',
                  width: 42,
                  height: 42,
                  filterQuality: FilterQuality.high,
                  semanticLabel: 'Cleaner Pro logotipi',
                ),
                const SizedBox(width: 10),
                const Flexible(
                  child: Text(
                    'Cleaner Pro',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                // Tozalash bo'limlari — fayl o'chiradiganlari.
                const _NavCaption('TOZALASH'),
                for (final p in AppPage.values)
                  if (p.section != null)
                    _NavItem(
                      page: p,
                      selected: p == current,
                      scanning: state.scanningSection == p.section,
                      badge: _badgeFor(state, p),
                      onTap: () => onSelect(p),
                    ),
                const SizedBox(height: 10),
                const Divider(height: 1),
                // Monitor — fayl emas, RAM va CPU bilan ishlaydi.
                const _NavCaption('MONITOR'),
                for (final p in AppPage.values)
                  if (p.section == null)
                    _NavItem(
                      page: p,
                      selected: p == current,
                      scanning: false,
                      badge: _badgeFor(state, p),
                      onTap: () => onSelect(p),
                    ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Divider(height: 1),
          ),
          _DiskGauge(state: state),
          _ModeSwitch(state: state),
          const SizedBox(height: 14),
        ],
      ),
    );
  }

  String? _badgeFor(AppState state, AppPage p) {
    final section = p.section;
    if (section == null) return null;
    if (state.deniedOf(section).isNotEmpty) return 'yopiq';
    final bytes = state.totalBytes(section);
    return bytes > 0 ? formatBytes(bytes, decimals: 0) : null;
  }
}

/// Chap paneldagi guruh sarlavhasi.
class _NavCaption extends StatelessWidget {
  const _NavCaption(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.3,
        color: AppColors.textFaint,
      ),
    ),
  );
}

class _NavItem extends StatefulWidget {
  const _NavItem({
    required this.page,
    required this.selected,
    required this.scanning,
    required this.onTap,
    this.badge,
  });

  final AppPage page;
  final bool selected;
  final bool scanning;
  final VoidCallback onTap;
  final String? badge;

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.forSection(widget.page.index);
    final active = widget.selected;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 170),
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: active
                ? accent.withValues(alpha: 0.14)
                : (_hover ? AppColors.surface : Colors.transparent),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: active
                  ? accent.withValues(alpha: 0.35)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            children: [
              Icon(
                widget.page.icon,
                size: 17,
                color: active ? accent : AppColors.textDim,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  widget.page.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: active ? AppColors.text : AppColors.textDim,
                  ),
                ),
              ),
              if (widget.scanning)
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: accent,
                  ),
                )
              else if (widget.badge != null)
                Text(
                  widget.badge!,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiskGauge extends StatelessWidget {
  const _DiskGauge({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final total = state.totalDisk;
    final free = state.freeDisk;
    final used = total > 0 ? (total - free) / total : 0.0;
    final low = free > 0 && free < 10 * 1024 * 1024 * 1024;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'DISK',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: AppColors.textFaint,
                ),
              ),
              const Spacer(),
              Text(
                '${formatBytes(free)} bo\'sh',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: low ? AppColors.danger : AppColors.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: used),
              duration: const Duration(milliseconds: 800),
              curve: Curves.easeOutCubic,
              builder: (_, v, _) => LinearProgressIndicator(
                value: v,
                minHeight: 5,
                backgroundColor: AppColors.stroke,
                valueColor: AlwaysStoppedAnimation(
                  low ? AppColors.danger : AppColors.accent2,
                ),
              ),
            ),
          ),
          if (state.totalFreed > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Jami bo\'shatilgan: ${formatBytes(state.totalFreed)}',
              style: const TextStyle(
                fontSize: 10.5,
                color: AppColors.textFaint,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final permanent = state.mode == CleanMode.permanent;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Tooltip(
              message: permanent
                  ? 'Fayllar butunlay o\'chiriladi — joy darhol bo\'shaydi'
                  : 'Fayllar chiqindi qutisiga ko\'chiriladi — qaytarish mumkin',
              child: Text(
                permanent ? 'Butunlay o\'chirish' : 'Chiqindiga yuborish',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: permanent ? AppColors.danger : AppColors.textDim,
                ),
              ),
            ),
          ),
          Switch(
            value: permanent,
            activeThumbColor: AppColors.danger,
            onChanged: (v) =>
                state.setMode(v ? CleanMode.permanent : CleanMode.toTrash),
          ),
        ],
      ),
    );
  }
}
