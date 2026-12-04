import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/format.dart';
import '../../models/process_models.dart';
import '../../state/process_state.dart';
import '../theme.dart';
import '../widgets/glass.dart';

/// Avtomatik tugatish qoidalari.
///
/// Activity Monitor'da har bir jarayonni qo'lda tugatish kerak. Bu yerda
/// qoida yozib qo'yasiz — masalan "nomida `node` bo'lgan va 2 GB dan oshgan
/// jarayon 60 soniya shu holatda tursa tugatilsin" — va u o'zi ishlaydi.
class ProcessRulesDialog extends StatefulWidget {
  const ProcessRulesDialog({super.key, required this.monitor});

  final ProcessMonitor monitor;

  @override
  State<ProcessRulesDialog> createState() => _ProcessRulesDialogState();
}

class _ProcessRulesDialogState extends State<ProcessRulesDialog> {
  AutoKillRule? _editing;

  @override
  Widget build(BuildContext context) {
    final m = widget.monitor;
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 620),
        child: AnimatedBuilder(
          animation: m,
          builder: (context, _) => GlassPanel(
            strong: true,
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.bolt_rounded,
                      color: AppColors.warning,
                      size: 20,
                    ),
                    const SizedBox(width: 9),
                    const Expanded(
                      child: Text(
                        'Avtomatik tugatish qoidalari',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Switch(
                      value: m.autoKillEnabled,
                      activeThumbColor: AppColors.warning,
                      onChanged: m.setAutoKill,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  m.autoKillEnabled
                      ? 'Yoqilgan. Faqat sizning ($currentUser) himoyalanmagan '
                            'jarayonlaringizga tegadi — tizim xizmatlariga hech '
                            'qachon tegmaydi.'
                      : 'O\'chirilgan. Qoidalar saqlanadi, lekin ishlamaydi.',
                  style: TextStyle(
                    fontSize: 12,
                    color: m.autoKillEnabled
                        ? AppColors.warning
                        : AppColors.textFaint,
                  ),
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: _editing != null
                      ? _RuleEditor(
                          rule: _editing!,
                          onCancel: () => setState(() => _editing = null),
                          onSave: (r) async {
                            await m.saveRule(r);
                            if (mounted) setState(() => _editing = null);
                          },
                        )
                      : _RuleList(
                          monitor: m,
                          onEdit: (r) => setState(() => _editing = r.copy()),
                        ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (_editing == null)
                      GhostButton(
                        label: 'Qoida qo\'shish',
                        icon: Icons.add_rounded,
                        onPressed: () => setState(() {
                          _editing = AutoKillRule(
                            id: DateTime.now().microsecondsSinceEpoch
                                .toString(),
                          );
                        }),
                      ),
                    const Spacer(),
                    GhostButton(
                      label: 'Yopish',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RuleList extends StatelessWidget {
  const _RuleList({required this.monitor, required this.onEdit});

  final ProcessMonitor monitor;
  final ValueChanged<AutoKillRule> onEdit;

  @override
  Widget build(BuildContext context) {
    if (monitor.rules.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Text(
          'Hali qoida yo\'q.\n\nMisol: nomi "Helper", 1500 MB dan oshsa va '
          '60 soniya shunday tursa — tugatilsin.',
          style: TextStyle(fontSize: 12.5, color: AppColors.textFaint),
        ),
      );
    }
    return ListView(
      shrinkWrap: true,
      children: [
        for (final r in monitor.rules)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(11),
              border: Border.all(
                color: r.enabled && r.isUsable
                    ? AppColors.warning.withValues(alpha: 0.35)
                    : AppColors.stroke,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.summary,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        r.force
                            ? 'Majburiy tugatish (SIGKILL)'
                            : 'Yumshoq tugatish (SIGTERM)',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textFaint,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Tahrirlash',
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  onPressed: () => onEdit(r),
                ),
                IconButton(
                  tooltip: 'O\'chirish',
                  icon: const Icon(Icons.delete_outline_rounded, size: 17),
                  color: AppColors.danger,
                  onPressed: () => monitor.removeRule(r.id),
                ),
                Switch(
                  value: r.enabled,
                  activeThumbColor: AppColors.warning,
                  onChanged: (v) => monitor.toggleRule(r.id, v),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RuleEditor extends StatefulWidget {
  const _RuleEditor({
    required this.rule,
    required this.onSave,
    required this.onCancel,
  });

  final AutoKillRule rule;
  final ValueChanged<AutoKillRule> onSave;
  final VoidCallback onCancel;

  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  late final _name = TextEditingController(text: widget.rule.namePattern);
  late final _mem = TextEditingController(
    text: widget.rule.minMemoryMB == 0 ? '' : '${widget.rule.minMemoryMB}',
  );
  late final _cpu = TextEditingController(
    text: widget.rule.minCpu == 0 ? '' : widget.rule.minCpu.toStringAsFixed(0),
  );
  late final _sustain = TextEditingController(
    text: '${widget.rule.sustainSeconds}',
  );
  late bool _force = widget.rule.force;

  @override
  void dispose() {
    _name.dispose();
    _mem.dispose();
    _cpu.dispose();
    _sustain.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Field(
            label: 'Nomi shu matnni o\'z ichiga olsa',
            hint: 'masalan: Helper, node, dart (bo\'sh — nom muhim emas)',
            controller: _name,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Field(
                  label: 'Xotira ≥ (MB)',
                  hint: '0 — muhim emas',
                  controller: _mem,
                  numeric: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Field(
                  label: 'CPU ≥ (%)',
                  hint: '0 — muhim emas',
                  controller: _cpu,
                  numeric: true,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _Field(
                  label: 'Shu holatda (soniya)',
                  hint: '30',
                  controller: _sustain,
                  numeric: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Switch(
                value: _force,
                activeThumbColor: AppColors.danger,
                onChanged: (v) => setState(() => _force = v),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _force
                      ? 'Majburiy (SIGKILL) — ilova saqlamasdan yopiladi'
                      : 'Yumshoq (SIGTERM) — ilova o\'zini tartibli yopadi',
                  style: TextStyle(
                    fontSize: 12,
                    color: _force ? AppColors.danger : AppColors.textDim,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              GhostButton(label: 'Bekor', onPressed: widget.onCancel),
              const Spacer(),
              GradientButton(label: 'Saqlash', compact: true, onPressed: _save),
            ],
          ),
        ],
      ),
    );
  }

  void _save() {
    final r = widget.rule
      ..namePattern = _name.text.trim()
      ..minMemoryMB = int.tryParse(_mem.text.trim()) ?? 0
      ..minCpu = double.tryParse(_cpu.text.trim()) ?? 0
      ..sustainSeconds = (int.tryParse(_sustain.text.trim()) ?? 30).clamp(
        5,
        3600,
      )
      ..force = _force;
    if (!r.isUsable) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Kamida bitta shart kiriting — nom, xotira yoki CPU'),
          behavior: SnackBarBehavior.floating,
          width: 420,
        ),
      );
      return;
    }
    widget.onSave(r);
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.label,
    required this.hint,
    required this.controller,
    this.numeric = false,
  });

  final String label;
  final String hint;
  final TextEditingController controller;
  final bool numeric;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: AppColors.textDim),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: numeric ? TextInputType.number : TextInputType.text,
          inputFormatters: numeric
              ? [FilteringTextInputFormatter.digitsOnly]
              : null,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              fontSize: 12,
              color: AppColors.textFaint,
            ),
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
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: AppColors.accent2),
            ),
          ),
        ),
      ],
    );
  }
}

/// Tugatishlar tarixi — avtomatik qoidalar nima qilganini ko'rsatadi.
class KillLogDialog extends StatelessWidget {
  const KillLogDialog({super.key, required this.monitor});

  final ProcessMonitor monitor;

  @override
  Widget build(BuildContext context) {
    final log = monitor.log;
    return Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 560),
        child: GlassPanel(
          strong: true,
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.history_rounded, size: 19),
                  const SizedBox(width: 9),
                  const Text(
                    'Tugatishlar tarixi',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  Text(
                    '${log.length} ta yozuv',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textFaint,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Flexible(
                child: log.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 30),
                        child: Text(
                          'Hali hech qanday jarayon tugatilmagan.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textFaint,
                          ),
                        ),
                      )
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: log.length,
                        itemBuilder: (_, i) {
                          final e = log[i];
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 9),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  e.ok
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.error_outline_rounded,
                                  size: 15,
                                  color: e.ok
                                      ? AppColors.success
                                      : AppColors.danger,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${e.name} · ${e.pid} · '
                                        '${formatBytes(e.memoryBytes)}',
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                      Text(
                                        '${_time(e.at)} · ${e.reason}'
                                        '${e.error == null ? '' : ' · ${e.error}'}',
                                        style: const TextStyle(
                                          fontSize: 11,
                                          color: AppColors.textFaint,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerRight,
                child: GhostButton(
                  label: 'Yopish',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _time(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:'
      '${t.minute.toString().padLeft(2, '0')}:'
      '${t.second.toString().padLeft(2, '0')}';
}
