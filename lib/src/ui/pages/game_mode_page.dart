import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/game_models.dart';
import '../../models/process_models.dart';
import '../../state/game_state.dart';
import '../theme.dart';
import '../widgets/glass.dart';

/// O'yindan oldin RAM bo'shatish bo'limi.
class GameModePage extends StatefulWidget {
  const GameModePage({super.key, required this.game, required this.accent});

  final GameMode game;
  final Color accent;

  @override
  State<GameModePage> createState() => _GameModePageState();
}

class _GameModePageState extends State<GameModePage> {
  /// Ma'lumot eskirgan bo'lsagina qayta o'lchaymiz — bo'limga qayta
  /// kirganda ro'yxat sakrab ketmasligi uchun.
  static const _staleAfter = Duration(seconds: 5);

  @override
  void initState() {
    super.initState();
    final last = widget.game.lastScan;
    if (last == null || DateTime.now().difference(last) > _staleAfter) {
      widget.game.refresh();
    }
  }

  Future<void> _boost() async {
    final g = widget.game;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _ConfirmDialog(game: g, accent: widget.accent),
    );
    if (ok == true) await g.boost();
  }

  Future<void> _addCustom() async {
    final res = await showDialog<_CustomDraft>(
      context: context,
      builder: (_) => _CustomDialog(accent: widget.accent),
    );
    if (res == null) return;
    widget.game.addCustom(
      title: res.title,
      pattern: res.pattern,
      kind: res.kind,
      appName: res.appName,
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.game;
    return AnimatedBuilder(
      animation: g,
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(game: g, accent: widget.accent),
            const SizedBox(height: 16),
            _MemoryStrip(memory: g.memory, accent: widget.accent),
            if (g.result != null) ...[
              const SizedBox(height: 12),
              _ResultPanel(result: g.result!, onClose: g.dismissResult),
            ],
            const SizedBox(height: 14),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 4),
                children: [
                  for (final t in g.targets) ...[
                    _TargetTile(
                      target: t,
                      hit: g.hitFor(t),
                      accent: widget.accent,
                      busy: g.boosting,
                      onToggle: (v) => g.setEnabled(t, v),
                      onDelete: t.builtIn ? null : () => g.removeCustom(t),
                    ),
                    const SizedBox(height: 8),
                  ],
                  _AddTile(onTap: _addCustom),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _ActionBar(
              game: g,
              accent: widget.accent,
              onBoost: g.canBoost ? _boost : null,
            ),
          ],
        );
      },
    );
  }
}

// ------------------------------------------------------------------ sarlavha

class _Header extends StatelessWidget {
  const _Header({required this.game, required this.accent});

  final GameMode game;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final sub = game.scanning
        ? 'Tekshirilmoqda...'
        : game.foundTargets == 0
        ? 'Yopadigan narsa yo\'q — hammasi toza'
        : '${game.foundTargets} ta nishon · ${game.foundProcs} ta jarayon · '
              '${formatBytes(game.hits.fold(0, (a, h) => a + h.memoryBytes))} band';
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
          child: Icon(Icons.sports_esports_rounded, color: accent, size: 21),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Game Mode',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                sub,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textFaint,
                ),
              ),
            ],
          ),
        ),
        if (game.scanning)
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
      ],
    );
  }
}

// -------------------------------------------------------------- RAM chizig'i

class _MemoryStrip extends StatelessWidget {
  const _MemoryStrip({required this.memory, required this.accent});

  final MemoryStats memory;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final m = memory;
    if (m.total == 0) {
      return const GlassPanel(
        padding: EdgeInsets.all(16),
        child: Text(
          'RAM ma\'lumoti o\'qilmadi',
          style: TextStyle(fontSize: 12, color: AppColors.textFaint),
        ),
      );
    }
    final pressure = m.pressure;
    final color = pressure < 0.6
        ? AppColors.success
        : pressure < 0.8
        ? AppColors.warning
        : AppColors.danger;
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Stat(label: 'Band', value: formatBytes(m.used), color: color),
              _Stat(
                label: 'Siqilgan',
                value: formatBytes(m.compressed),
                color: AppColors.warning,
              ),
              _Stat(
                label: 'Bo\'sh',
                value: formatBytes(m.free),
                color: AppColors.success,
              ),
              _Stat(
                label: 'Swap',
                value: m.swapTotal == 0
                    ? '—'
                    : '${formatBytes(m.swapUsed)} / ${formatBytes(m.swapTotal)}',
                color: AppColors.textDim,
              ),
              _Stat(
                label: 'Jami',
                value: formatBytes(m.total),
                color: AppColors.textDim,
                last: true,
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 7,
              child: Row(
                children: [
                  Expanded(
                    flex: (m.used / m.total * 1000).round().clamp(1, 1000),
                    child: ColoredBox(color: color),
                  ),
                  Expanded(
                    flex: ((m.total - m.used) / m.total * 1000).round().clamp(
                      1,
                      1000,
                    ),
                    child: const ColoredBox(color: AppColors.surfaceStrong),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.color,
    this.last = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool last;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Padding(
      padding: EdgeInsets.only(right: last ? 0 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
              color: AppColors.textFaint,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------- natija

class _ResultPanel extends StatelessWidget {
  const _ResultPanel({required this.result, required this.onClose});

  final BoostResult result;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final r = result;
    final ok = r.failures.isEmpty;
    final color = ok ? AppColors.success : AppColors.warning;
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 16),
      borderColor: color.withValues(alpha: 0.4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                ok ? Icons.check_circle_rounded : Icons.info_rounded,
                color: color,
                size: 18,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  r.freedBytes > 0
                      ? '${formatBytes(r.freedBytes)} bo\'shadi · '
                            '${r.closedProcs} ta jarayon yopildi'
                      : '${r.closedProcs} ta jarayon yopildi',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
              IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, size: 16),
                color: AppColors.textFaint,
                splashRadius: 16,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Bo\'sh RAM: ${formatBytes(r.before.free)} → '
            '${formatBytes(r.after.free)}   ·   '
            'Siqilgan: ${formatBytes(r.before.compressed)} → '
            '${formatBytes(r.after.compressed)}',
            style: const TextStyle(fontSize: 12, color: AppColors.textFaint),
          ),
          if (r.closed.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in r.closed)
                  _Chip(text: c, color: AppColors.success),
              ],
            ),
          ],
          if (r.failures.isNotEmpty) ...[
            const SizedBox(height: 10),
            for (final e in r.failures.entries)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  '${e.key} — ${e.value}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.warning,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 8),
          const Text(
            'Swap hali to\'la ko\'rinsa xavotir olmang — u asta bo\'shaydi.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textFaint),
          ),
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: color.withValues(alpha: 0.3)),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    ),
  );
}

// ------------------------------------------------------------------ nishon

class _TargetTile extends StatefulWidget {
  const _TargetTile({
    required this.target,
    required this.hit,
    required this.accent,
    required this.busy,
    required this.onToggle,
    required this.onDelete,
  });

  final GameTarget target;
  final TargetHit hit;
  final Color accent;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onDelete;

  @override
  State<_TargetTile> createState() => _TargetTileState();
}

class _TargetTileState extends State<_TargetTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final t = widget.target;
    final hit = widget.hit;
    final active = t.enabled && hit.found;
    final dim = !hit.found;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.busy ? null : () => widget.onToggle(!t.enabled),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 160),
          opacity: dim ? 0.55 : 1,
          child: GlassPanel(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            radius: 14,
            borderColor: active
                ? widget.accent.withValues(alpha: 0.45)
                : (_hover ? AppColors.strokeStrong : AppColors.stroke),
            child: Row(
              children: [
                _Check(
                  value: t.enabled,
                  color: widget.accent,
                  onChanged: widget.busy ? null : widget.onToggle,
                ),
                const SizedBox(width: 12),
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceStrong,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    t.kind.icon,
                    size: 15,
                    color: hit.found ? widget.accent : AppColors.textFaint,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              t.title,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (!t.builtIn) ...[
                            const SizedBox(width: 7),
                            _Chip(text: 'siz', color: AppColors.accent2),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        t.hint.isEmpty ? t.pattern : t.hint,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textFaint,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      hit.found ? formatBytes(hit.memoryBytes) : 'topilmadi',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: hit.found ? AppColors.text : AppColors.textFaint,
                      ),
                    ),
                    if (hit.found) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${hit.count} ta jarayon',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textFaint,
                        ),
                      ),
                    ],
                  ],
                ),
                if (widget.onDelete != null) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: widget.busy ? null : widget.onDelete,
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    color: AppColors.textFaint,
                    splashRadius: 15,
                    tooltip: 'Qoidani o\'chirish',
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Check extends StatelessWidget {
  const _Check({
    required this.value,
    required this.color,
    required this.onChanged,
  });

  final bool value;
  final Color color;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onChanged == null ? null : () => onChanged!(!value),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 140),
      width: 19,
      height: 19,
      decoration: BoxDecoration(
        color: value ? color : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: value ? color : AppColors.strokeStrong,
          width: 1.4,
        ),
      ),
      child: value
          ? const Icon(Icons.check_rounded, size: 13, color: Colors.white)
          : null,
    ),
  );
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: DottedPanel(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.add_rounded, size: 16, color: AppColors.textFaint),
            SizedBox(width: 8),
            Text(
              'O\'z qoidangizni qo\'shing',
              style: TextStyle(fontSize: 13, color: AppColors.textFaint),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Chiziqli ramkali qo'shish maydoni.
class DottedPanel extends StatelessWidget {
  const DottedPanel({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.stroke),
      color: AppColors.surface,
    ),
    child: child,
  );
}

// ------------------------------------------------------------- pastki panel

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.game,
    required this.accent,
    required this.onBoost,
  });

  final GameMode game;
  final Color accent;
  final VoidCallback? onBoost;

  @override
  Widget build(BuildContext context) {
    final g = game;
    final summary = g.boosting
        ? g.phase
        : g.chosen.isEmpty
        ? 'Yopish uchun nishon tanlanmagan'
        : 'Tanlangan: ${g.chosen.length} ta nishon · ${g.chosenProcs} ta '
              'jarayon · ${formatBytes(g.chosenBytes)}';
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
      strong: true,
      child: Row(
        children: [
          Expanded(
            child: Text(
              summary,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: g.chosen.isEmpty && !g.boosting
                    ? AppColors.textFaint
                    : AppColors.textDim,
              ),
            ),
          ),
          GhostButton(
            label: g.chosen.isEmpty ? 'Hammasini belgilash' : 'Bekor qilish',
            icon: g.chosen.isEmpty
                ? Icons.done_all_rounded
                : Icons.remove_done_rounded,
            onPressed: g.boosting
                ? null
                : (g.chosen.isEmpty ? g.selectAllFound : g.clearSelection),
          ),
          const SizedBox(width: 8),
          GhostButton(
            label: 'Yangilash',
            icon: Icons.refresh_rounded,
            onPressed: g.boosting || g.scanning ? null : g.refresh,
          ),
          const SizedBox(width: 10),
          GradientButton(
            label: 'RAM bo\'shatish',
            icon: Icons.bolt_rounded,
            busy: g.boosting,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [accent, AppColors.accent],
            ),
            onPressed: onBoost,
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ oynalar

class _ConfirmDialog extends StatelessWidget {
  const _ConfirmDialog({required this.game, required this.accent});

  final GameMode game;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final list = game.chosen;
    final apps = list.where((h) => h.target.kind == TargetKind.app).toList();
    return AlertDialog(
      backgroundColor: AppColors.bgAlt,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.stroke),
      ),
      title: const Text('Yopilsinmi?', style: TextStyle(fontSize: 17)),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${game.chosenProcs} ta jarayon yopiladi, taxminan '
              '${formatBytes(game.chosenBytes)} bo\'shaydi.',
              style: const TextStyle(fontSize: 13, color: AppColors.textDim),
            ),
            const SizedBox(height: 12),
            for (final h in list)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '· ${h.target.title} — ${h.count} ta · '
                  '${formatBytes(h.memoryBytes)}',
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
            if (apps.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Ilovalar chiroyli yopiladi — saqlanmagan fayl bo\'lsa '
                'ilovaning o\'zi so\'raydi.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.warning.withValues(alpha: 0.9),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        GhostButton(
          label: 'Bekor',
          onPressed: () => Navigator.of(context).pop(false),
        ),
        GradientButton(
          label: 'Ha, yopilsin',
          compact: true,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    );
  }
}

class _CustomDraft {
  _CustomDraft(this.title, this.pattern, this.kind, this.appName);
  final String title;
  final String pattern;
  final TargetKind kind;
  final String? appName;
}

class _CustomDialog extends StatefulWidget {
  const _CustomDialog({required this.accent});

  final Color accent;

  @override
  State<_CustomDialog> createState() => _CustomDialogState();
}

class _CustomDialogState extends State<_CustomDialog> {
  final _title = TextEditingController();
  final _pattern = TextEditingController();
  final _appName = TextEditingController();
  TargetKind _kind = TargetKind.daemon;

  @override
  void dispose() {
    _title.dispose();
    _pattern.dispose();
    _appName.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid =
        _title.text.trim().isNotEmpty && _pattern.text.trim().isNotEmpty;
    return AlertDialog(
      backgroundColor: AppColors.bgAlt,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.stroke),
      ),
      title: const Text('Yangi qoida', style: TextStyle(fontSize: 17)),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Field(
              controller: _title,
              label: 'Nomi',
              hint: 'masalan: Node dev server',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            _Field(
              controller: _pattern,
              label: 'Buyruq satridagi bo\'lak',
              hint: 'masalan: node_modules/.bin',
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 6),
            const Text(
              'Jarayonning to\'liq buyruq satrida shu matn qidiriladi — '
              'terminaldagi `pgrep -f` bilan bir xil.',
              style: TextStyle(fontSize: 11.5, color: AppColors.textFaint),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (final k in TargetKind.values) ...[
                  GestureDetector(
                    onTap: () => setState(() => _kind = k),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _kind == k
                            ? widget.accent.withValues(alpha: 0.16)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(
                          color: _kind == k
                              ? widget.accent.withValues(alpha: 0.5)
                              : AppColors.stroke,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(k.icon, size: 14, color: AppColors.textDim),
                          const SizedBox(width: 7),
                          Text(k.title, style: const TextStyle(fontSize: 12.5)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
            if (_kind == TargetKind.app) ...[
              const SizedBox(height: 12),
              _Field(
                controller: _appName,
                label: 'Ilova nomi (ixtiyoriy)',
                hint: 'Dock\'dagi nomi — bo\'sh qolsa yuqoridagi nom',
                onChanged: (_) => setState(() {}),
              ),
            ],
          ],
        ),
      ),
      actions: [
        GhostButton(
          label: 'Bekor',
          onPressed: () => Navigator.of(context).pop(),
        ),
        GradientButton(
          label: 'Qo\'shish',
          compact: true,
          onPressed: valid
              ? () => Navigator.of(context).pop(
                  _CustomDraft(
                    _title.text,
                    _pattern.text,
                    _kind,
                    _appName.text,
                  ),
                )
              : null,
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label.toUpperCase(),
        style: const TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
          color: AppColors.textFaint,
        ),
      ),
      const SizedBox(height: 6),
      TextField(
        controller: controller,
        onChanged: onChanged,
        style: const TextStyle(fontSize: 13.5),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 13, color: AppColors.textFaint),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 11,
          ),
          filled: true,
          fillColor: AppColors.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.stroke),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.stroke),
          ),
        ),
      ),
    ],
  );
}
