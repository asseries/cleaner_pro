import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/process_models.dart';
import '../../state/process_state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'process_rules_dialog.dart';

/// Activity Monitor'ning tozalovchi ilova ichidagi ko'rinishi: jonli
/// jarayonlar, RAM taqsimoti, filtr/saralash, ko'p tanlab bir bosishda
/// tugatish, smart belgilash va avtomatik qoidalar.
class ProcessesPage extends StatefulWidget {
  const ProcessesPage({super.key, required this.monitor, required this.accent});

  final ProcessMonitor monitor;
  final Color accent;

  @override
  State<ProcessesPage> createState() => _ProcessesPageState();
}

class _ProcessesPageState extends State<ProcessesPage> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    widget.monitor.start();
  }

  @override
  void dispose() {
    widget.monitor.stop();
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final m = widget.monitor;
    return AnimatedBuilder(
      animation: m,
      builder: (context, _) {
        final rows = m.rows;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Header(monitor: m, accent: widget.accent),
            const SizedBox(height: 16),
            _MemoryPanel(memory: m.memory, accent: widget.accent),
            const SizedBox(height: 12),
            _Toolbar(
              monitor: m,
              accent: widget.accent,
              search: _search,
              onRules: () => showDialog<void>(
                context: context,
                builder: (_) => ProcessRulesDialog(monitor: m),
              ),
              onLog: () => showDialog<void>(
                context: context,
                builder: (_) => KillLogDialog(monitor: m),
              ),
              onSmart: () {
                final n = m.smartSelect();
                _toast(
                  n == 0
                      ? 'Og\'ir jarayon topilmadi — hammasi me\'yorda'
                      : '$n ta og\'ir jarayon belgilandi '
                            '(${formatBytes(m.selectedMemory)})',
                );
              },
            ),
            const SizedBox(height: 10),
            _TableHeader(monitor: m, accent: widget.accent),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Text(
                        m.loading
                            ? 'Jarayonlar o\'qilmoqda…'
                            : 'Filtрga mos jarayon yo\'q',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textFaint,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(right: 6, top: 6),
                      itemCount: rows.length,
                      itemBuilder: (_, i) => _ProcRowTile(
                        row: rows[i],
                        monitor: m,
                        accent: widget.accent,
                        onKill: (force) => _kill(rows[i].pids, force: force),
                      ),
                    ),
            ),
            const SizedBox(height: 12),
            _ActionBar(
              monitor: m,
              accent: widget.accent,
              onKill: (force) => _kill(m.selected.toList(), force: force),
            ),
          ],
        );
      },
    );
  }

  Future<void> _kill(List<int> pids, {required bool force}) async {
    if (pids.isEmpty) return;
    final m = widget.monitor;
    final byPid = {for (final p in m.procs) p.pid: p};
    final victims = [
      for (final pid in pids)
        if (byPid[pid] != null) byPid[pid]!,
    ];
    if (victims.isEmpty) return;

    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _KillConfirmDialog(victims: victims, force: force),
    );
    if (ok != true || !mounted) return;

    final outcome = await m.killPids(pids, force: force);
    if (!mounted) return;

    if (outcome.needAdmin.isNotEmpty) {
      final retry = await showDialog<bool>(
        context: context,
        builder: (ctx) => _AdminDialog(count: outcome.needAdmin.length),
      );
      if (retry == true && mounted) {
        final err = await m.killAsAdmin(outcome.needAdmin);
        if (!mounted) return;
        _toast(
          err == null
              ? '${outcome.needAdmin.length} ta jarayon administrator huquqi '
                    'bilan tugatildi'
              : 'Bajarilmadi: $err',
          error: err != null,
        );
        return;
      }
    }

    _toast(
      outcome.failures.isEmpty
          ? '${outcome.killed} ta jarayon tugatildi · '
                '${formatBytes(outcome.freedBytes)} RAM bo\'shadi'
          : '${outcome.killed} ta tugatildi · '
                '${outcome.failures.length} ta bo\'lmadi '
                '(${outcome.failures.values.first})',
      error: outcome.failures.isNotEmpty,
    );
  }

  void _toast(String message, {bool error = false}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: error
            ? const Color(0xFF3A1E28)
            : const Color(0xFF14332B),
        behavior: SnackBarBehavior.floating,
        width: 520,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(message, style: const TextStyle(fontSize: 13)),
      ),
    );
  }
}

// --------------------------------------------------------------------- header

class _Header extends StatelessWidget {
  const _Header({required this.monitor, required this.accent});

  final ProcessMonitor monitor;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final t = monitor.lastRefresh;
    final auto = monitor.autoKillEnabled
        ? '${monitor.rules.where((r) => r.enabled && r.isUsable).length} ta '
              'avtomatik qoida yoqilgan'
        : 'Avtomatika o\'chirilgan';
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
          child: Icon(Icons.memory_rounded, color: accent, size: 21),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Jarayonlar',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${monitor.procs.length} ta jarayon · $auto'
                '${t == null ? '' : ' · yangilandi ${_clock(t)}'}',
                style: const TextStyle(
                  fontSize: 12.5,
                  color: AppColors.textFaint,
                ),
              ),
            ],
          ),
        ),
        if (monitor.live)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppColors.success.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: const BoxDecoration(
                    color: AppColors.success,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  'jonli · ${(monitor.intervalMs / 1000).toStringAsFixed(0)}s',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.success,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

String _clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:'
    '${t.minute.toString().padLeft(2, '0')}:'
    '${t.second.toString().padLeft(2, '0')}';

// ---------------------------------------------------------------- RAM paneli

class _MemoryPanel extends StatelessWidget {
  const _MemoryPanel({required this.memory, required this.accent});

  final MemoryStats memory;
  final Color accent;

  static const _appColor = Color(0xFF00D2FF);
  static const _wiredColor = Color(0xFF8B7CFF);
  static const _compColor = Color(0xFFFFB020);
  static const _cacheColor = Color(0xFF2DD4A7);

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
    final pressureColor = pressure < 0.6
        ? AppColors.success
        : (pressure < 0.8 ? AppColors.warning : AppColors.danger);

    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(18, 15, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'RAM',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.2,
                  color: AppColors.textDim,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${formatBytes(m.used)} / ${formatBytes(m.total)} band',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (m.swapTotal > 0)
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text(
                    'Swap ${formatBytes(m.swapUsed)}',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: m.swapUsed > m.swapTotal * 0.6
                          ? AppColors.warning
                          : AppColors.textFaint,
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: pressureColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(7),
                ),
                child: Text(
                  'Bosim ${(pressure * 100).round()}%',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: pressureColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  _seg(m.app, m.total, _appColor),
                  _seg(m.wired, m.total, _wiredColor),
                  _seg(m.compressed, m.total, _compColor),
                  _seg(m.cachedFiles, m.total, _cacheColor),
                  Expanded(
                    flex: _flex(
                      (m.total - m.used - m.cachedFiles).clamp(0, m.total),
                      m.total,
                    ),
                    child: Container(color: AppColors.stroke),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 11),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            children: [
              _Legend('Ilovalar', m.app, _appColor),
              _Legend('Tizim (wired)', m.wired, _wiredColor),
              _Legend('Siqilgan', m.compressed, _compColor),
              _Legend('Fayl cache', m.cachedFiles, _cacheColor),
              _Legend('Bo\'sh', m.free, AppColors.textFaint),
            ],
          ),
        ],
      ),
    );
  }

  static int _flex(int part, int total) =>
      total == 0 ? 0 : (part / total * 1000).round().clamp(0, 1000);

  Widget _seg(int part, int total, Color color) {
    final f = _flex(part, total);
    if (f == 0) return const SizedBox.shrink();
    return Expanded(
      flex: f,
      child: Container(color: color),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.label, this.bytes, this.color);

  final String label;
  final int bytes;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(
        '$label ${formatBytes(bytes)}',
        style: const TextStyle(fontSize: 11.5, color: AppColors.textDim),
      ),
    ],
  );
}

// ------------------------------------------------------------------ toolbar

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.monitor,
    required this.accent,
    required this.search,
    required this.onRules,
    required this.onLog,
    required this.onSmart,
  });

  final ProcessMonitor monitor;
  final Color accent;
  final TextEditingController search;
  final VoidCallback onRules;
  final VoidCallback onLog;
  final VoidCallback onSmart;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            SizedBox(
              width: 240,
              height: 36,
              child: TextField(
                controller: search,
                onChanged: monitor.setQuery,
                style: const TextStyle(fontSize: 13),
                decoration: InputDecoration(
                  hintText: 'Nom yoki PID bo\'yicha qidirish',
                  hintStyle: const TextStyle(
                    fontSize: 12.5,
                    color: AppColors.textFaint,
                  ),
                  prefixIcon: const Icon(Icons.search_rounded, size: 17),
                  prefixIconConstraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  isDense: true,
                  filled: true,
                  fillColor: AppColors.surface,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.stroke),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppColors.stroke),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: accent),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in ProcFilter.values)
                    _Pill(
                      label: f.title,
                      active: monitor.filter == f,
                      accent: accent,
                      onTap: () => monitor.setFilter(f),
                    ),
                ],
              ),
            ),
            _IconToggle(
              icon: Icons.account_tree_rounded,
              tooltip: monitor.grouped
                  ? 'Guruhlash yoqilgan — ilova va uning yordamchilari birga'
                  : 'Guruhlash o\'chirilgan',
              active: monitor.grouped,
              accent: accent,
              onTap: () => monitor.setGrouped(!monitor.grouped),
            ),
            const SizedBox(width: 6),
            _IconToggle(
              icon: monitor.live
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              tooltip: monitor.live
                  ? 'Jonli yangilanishni to\'xtatish'
                  : 'Jonli yangilashni yoqish',
              active: monitor.live,
              accent: accent,
              onTap: () => monitor.setLive(!monitor.live),
            ),
            const SizedBox(width: 6),
            _IntervalPicker(monitor: monitor),
          ],
        ),
        const SizedBox(height: 10),
        // Tor oynada tugmalar keyingi qatorga o'tsin.
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.start,
          children: [
            GhostButton(
              label: 'Smart belgilash',
              icon: Icons.auto_awesome_rounded,
              onPressed: onSmart,
            ),
            GhostButton(
              label: monitor.selected.isEmpty
                  ? 'Ko\'rinayotganini belgilash'
                  : 'Tanlovni tozalash',
              icon: monitor.selected.isEmpty
                  ? Icons.done_all_rounded
                  : Icons.remove_done_rounded,
              onPressed: () => monitor.selected.isEmpty
                  ? monitor.selectAllVisible(true)
                  : monitor.clearSelection(),
            ),
            GhostButton(
              label: monitor.autoKillEnabled
                  ? 'Avtomatika yoqilgan'
                  : 'Avtomatik qoidalar',
              icon: Icons.bolt_rounded,
              danger: monitor.autoKillEnabled,
              onPressed: onRules,
            ),
            GhostButton(
              label: 'Tarix',
              icon: Icons.history_rounded,
              onPressed: onLog,
            ),
            GhostButton(
              label: 'Yangilash',
              icon: Icons.refresh_rounded,
              onPressed: monitor.refresh,
            ),
          ],
        ),
      ],
    );
  }
}

class _IntervalPicker extends StatelessWidget {
  const _IntervalPicker({required this.monitor});

  final ProcessMonitor monitor;

  static const _options = {1000: '1s', 2000: '2s', 5000: '5s', 10000: '10s'};

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.stroke),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: _options.containsKey(monitor.intervalMs)
              ? monitor.intervalMs
              : 2000,
          isDense: true,
          dropdownColor: const Color(0xFF141222),
          borderRadius: BorderRadius.circular(10),
          icon: const Icon(Icons.expand_more_rounded, size: 15),
          style: const TextStyle(fontSize: 12, color: AppColors.text),
          items: [
            for (final e in _options.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) {
            if (v != null) monitor.setInterval(v);
          },
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: active ? accent.withValues(alpha: 0.16) : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: active ? accent.withValues(alpha: 0.45) : AppColors.stroke,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? AppColors.text : AppColors.textDim,
            ),
          ),
        ),
      ),
    );
  }
}

class _IconToggle extends StatelessWidget {
  const _IconToggle({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: active
                  ? accent.withValues(alpha: 0.16)
                  : AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: active
                    ? accent.withValues(alpha: 0.45)
                    : AppColors.stroke,
              ),
            ),
            child: Icon(
              icon,
              size: 17,
              color: active ? accent : AppColors.textDim,
            ),
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------------- jadval

const double _kUserWidth = 96;
const double _kCpuWidth = 74;
const double _kMemWidth = 92;
const double _kActionWidth = 34;

class _TableHeader extends StatelessWidget {
  const _TableHeader({required this.monitor, required this.accent});

  final ProcessMonitor monitor;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final visible = monitor.rows;
    final allSelected =
        visible.isNotEmpty &&
        visible.every(
          (r) => r.proc.isProtected || monitor.isSelected(r.proc.pid),
        );

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.stroke)),
      ),
      child: Row(
        children: [
          _Check(
            value: allSelected && visible.isNotEmpty,
            accent: accent,
            onChanged: monitor.selectAllVisible,
          ),
          const SizedBox(width: 13),
          const SizedBox(width: 20),
          Expanded(
            child: _SortLabel(
              label: 'Nom',
              sort: ProcSort.name,
              monitor: monitor,
              accent: accent,
            ),
          ),
          SizedBox(
            width: _kUserWidth,
            child: _SortLabel(
              label: 'Egasi',
              sort: ProcSort.pid,
              monitor: monitor,
              accent: accent,
              alignEnd: false,
            ),
          ),
          SizedBox(
            width: _kCpuWidth,
            child: _SortLabel(
              label: 'CPU',
              sort: ProcSort.cpu,
              monitor: monitor,
              accent: accent,
              alignEnd: true,
            ),
          ),
          SizedBox(
            width: _kMemWidth,
            child: _SortLabel(
              label: 'Xotira',
              sort: ProcSort.memory,
              monitor: monitor,
              accent: accent,
              alignEnd: true,
            ),
          ),
          const SizedBox(width: _kActionWidth),
        ],
      ),
    );
  }
}

class _SortLabel extends StatelessWidget {
  const _SortLabel({
    required this.label,
    required this.sort,
    required this.monitor,
    required this.accent,
    this.alignEnd = false,
  });

  final String label;
  final ProcSort sort;
  final ProcessMonitor monitor;
  final Color accent;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final active = monitor.sort == sort;
    return GestureDetector(
      onTap: () => monitor.setSort(sort),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Row(
          mainAxisAlignment: alignEnd
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                  color: active ? accent : AppColors.textFaint,
                ),
              ),
            ),
            if (active)
              Icon(
                monitor.descending
                    ? Icons.arrow_drop_down_rounded
                    : Icons.arrow_drop_up_rounded,
                size: 16,
                color: accent,
              ),
          ],
        ),
      ),
    );
  }
}

class _ProcRowTile extends StatefulWidget {
  const _ProcRowTile({
    required this.row,
    required this.monitor,
    required this.accent,
    required this.onKill,
  });

  final ProcRow row;
  final ProcessMonitor monitor;
  final Color accent;
  final ValueChanged<bool> onKill;

  @override
  State<_ProcRowTile> createState() => _ProcRowTileState();
}

class _ProcRowTileState extends State<_ProcRowTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final row = widget.row;
    final p = row.proc;
    final m = widget.monitor;
    final selected = row.pids.any(m.isSelected);
    final protectedRow = row.isGroup ? row.group!.allProtected : p.isProtected;
    final heavyCpu = row.cpu >= 50;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: protectedRow ? null : () => m.toggle(row.pids, !selected),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          margin: EdgeInsets.only(bottom: 4, left: row.isChild ? 26 : 0),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: _hover ? AppColors.surfaceStrong : AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? widget.accent.withValues(alpha: 0.5)
                  : AppColors.stroke,
            ),
          ),
          child: Row(
            children: [
              Opacity(
                opacity: protectedRow ? 0.3 : 1,
                child: _Check(
                  value: selected,
                  accent: widget.accent,
                  onChanged: protectedRow ? null : (v) => m.toggle(row.pids, v),
                ),
              ),
              const SizedBox(width: 13),
              SizedBox(
                width: 20,
                child: row.isGroup
                    ? GestureDetector(
                        onTap: () => m.toggleExpanded(row.group!.key),
                        child: Icon(
                          row.expanded
                              ? Icons.expand_more_rounded
                              : Icons.chevron_right_rounded,
                          size: 18,
                          color: AppColors.textDim,
                        ),
                      )
                    : Icon(
                        _iconFor(p.kind),
                        size: 14,
                        color: AppColors.textFaint,
                      ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            row.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (row.isGroup) ...[
                          const SizedBox(width: 7),
                          _Tag('${row.group!.members.length} jarayon'),
                        ],
                        if (p.isZombie) ...[
                          const SizedBox(width: 7),
                          const _Tag('zombi', color: AppColors.danger),
                        ],
                        if (protectedRow) ...[
                          const SizedBox(width: 7),
                          const _Tag('himoyalangan'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      row.isGroup
                          ? '${row.group!.kind.title} · PID '
                                '${row.group!.pids.take(4).join(', ')}'
                                '${row.group!.pids.length > 4 ? '…' : ''}'
                          : '${p.kind.title} · PID ${p.pid} · ${p.executable}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textFaint,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                width: _kUserWidth,
                child: Text(
                  p.user,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textFaint,
                  ),
                ),
              ),
              SizedBox(
                width: _kCpuWidth,
                child: Text(
                  '${row.cpu.toStringAsFixed(1)}%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: heavyCpu ? AppColors.warning : AppColors.textDim,
                  ),
                ),
              ),
              SizedBox(
                width: _kMemWidth,
                child: Text(
                  formatBytes(row.memoryBytes),
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: row.memoryBytes >= ProcessMonitor.smartMemoryBytes
                        ? AppColors.text
                        : AppColors.textDim,
                  ),
                ),
              ),
              SizedBox(
                width: _kActionWidth,
                child: protectedRow
                    ? Tooltip(
                        message: p.protectedReason ?? 'Himoyalangan',
                        child: const Icon(
                          Icons.lock_outline_rounded,
                          size: 14,
                          color: AppColors.textFaint,
                        ),
                      )
                    : (_hover
                          ? Tooltip(
                              message: 'Tugatish (uzoq bosish — majburiy)',
                              child: GestureDetector(
                                onTap: () => widget.onKill(false),
                                onLongPress: () => widget.onKill(true),
                                child: const Icon(
                                  Icons.power_settings_new_rounded,
                                  size: 16,
                                  color: AppColors.danger,
                                ),
                              ),
                            )
                          : const SizedBox.shrink()),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _iconFor(ProcKind kind) => switch (kind) {
    ProcKind.app => Icons.window_rounded,
    ProcKind.background => Icons.settings_ethernet_rounded,
    ProcKind.system => Icons.shield_outlined,
  };
}

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.color = AppColors.textFaint});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 9.5,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    ),
  );
}

class _Check extends StatelessWidget {
  const _Check({
    required this.value,
    required this.accent,
    required this.onChanged,
  });

  final bool value;
  final Color accent;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          color: value ? accent : Colors.transparent,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: value ? accent : AppColors.strokeStrong,
            width: 1.5,
          ),
        ),
        child: value
            ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
            : null,
      ),
    );
  }
}

// ---------------------------------------------------------------- amal paneli

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.monitor,
    required this.accent,
    required this.onKill,
  });

  final ProcessMonitor monitor;
  final Color accent;
  final ValueChanged<bool> onKill;

  @override
  Widget build(BuildContext context) {
    final count = monitor.selected.length;
    final bytes = monitor.selectedMemory;

    return GlassPanel(
      strong: true,
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: bytes.toDouble()),
                  duration: const Duration(milliseconds: 380),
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
                  count == 0
                      ? 'Tugatish uchun jarayon tanlang'
                      : '$count ta jarayon tanlangan — shuncha RAM bo\'shaydi',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textFaint,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          GhostButton(
            label: 'Majburiy tugatish',
            icon: Icons.flash_on_rounded,
            danger: true,
            onPressed: count == 0 ? null : () => onKill(true),
          ),
          const SizedBox(width: 12),
          GradientButton(
            label: 'Tugatish',
            icon: Icons.power_settings_new_rounded,
            gradient: const LinearGradient(
              colors: [AppColors.danger, Color(0xFFFF8A5C)],
            ),
            onPressed: count == 0 ? null : () => onKill(false),
          ),
        ],
      ),
    );
  }
}

class _KillConfirmDialog extends StatelessWidget {
  const _KillConfirmDialog({required this.victims, required this.force});

  final List<ProcInfo> victims;
  final bool force;

  @override
  Widget build(BuildContext context) {
    final bytes = victims.fold<int>(0, (a, p) => a + p.memoryBytes);
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: GlassPanel(
          strong: true,
          padding: const EdgeInsets.all(24),
          borderColor: AppColors.danger.withValues(alpha: 0.4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    force
                        ? Icons.flash_on_rounded
                        : Icons.power_settings_new_rounded,
                    color: AppColors.danger,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    force ? 'Majburiy tugatish' : 'Jarayonni tugatish',
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                '${victims.length} ta jarayon · ${formatBytes(bytes)} RAM',
                style: const TextStyle(fontSize: 14, color: AppColors.textDim),
              ),
              const SizedBox(height: 6),
              Text(
                force
                    ? 'SIGKILL yuboriladi — ilova saqlanmagan ishini yo\'qotadi.'
                    : 'SIGTERM yuboriladi — ilova o\'zini tartibli yopadi.',
                style: TextStyle(
                  fontSize: 12.5,
                  color: force ? AppColors.danger : AppColors.textFaint,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                constraints: const BoxConstraints(maxHeight: 170),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final p in victims.take(12))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '${p.pid}  ${p.name}  ·  '
                            '${formatBytes(p.memoryBytes)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.textFaint,
                              fontFamily: 'Menlo',
                            ),
                          ),
                        ),
                      if (victims.length > 12)
                        Text(
                          '… va yana ${victims.length - 12} ta',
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
                    label: 'Tugatish',
                    compact: true,
                    gradient: const LinearGradient(
                      colors: [AppColors.danger, Color(0xFFFF8A5C)],
                    ),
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

class _AdminDialog extends StatelessWidget {
  const _AdminDialog({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: GlassPanel(
          strong: true,
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.admin_panel_settings_outlined,
                    color: AppColors.warning,
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Ruxsat yetmadi',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                '$count ta jarayon boshqa foydalanuvchiga tegishli. '
                'Administrator huquqi bilan tugatilsinmi? Tizim administrator ruxsatini so‘rashi mumkin.',
                style: const TextStyle(fontSize: 13, color: AppColors.textDim),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  GhostButton(
                    label: 'Kerak emas',
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: 10),
                  GradientButton(
                    label: 'Davom etish',
                    compact: true,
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
