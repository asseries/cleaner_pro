import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/models.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'section_page.dart';

/// Loyihalar bo'limi — foydalanuvchi papkalarni qo'shadi, ilova eslab qoladi.
class ProjectsPage extends StatelessWidget {
  const ProjectsPage({super.key, required this.state, required this.accent});

  final AppState state;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return SectionPage(
      state: state,
      section: ScanSection.projects,
      accent: accent,
      subtitle:
          'Qo\'shilgan papkalar eslab qolinadi. Skan build, .dart_tool, '
          'node_modules, Pods kabi qayta yaratiluvchi qismlarni topadi.',
      canScan: state.projects.any((p) => p.enabled),
      emptyHint: state.projects.isEmpty
          ? 'Avval loyiha papkasi qo\'shing'
          : 'Skanerlashni boshlang',
      header: _ProjectsPanel(state: state, accent: accent),
    );
  }
}

class _ProjectsPanel extends StatelessWidget {
  const _ProjectsPanel({required this.state, required this.accent});

  final AppState state;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'MENING LOYIHALARIM',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: AppColors.textDim,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${state.projects.length}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: accent,
                  ),
                ),
              ),
              const Spacer(),
              GhostButton(
                label: 'Papka qo\'shish',
                icon: Icons.create_new_folder_outlined,
                onPressed: () => _pickFolder(context),
              ),
            ],
          ),
          if (state.projects.isNotEmpty) ...[
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 168),
              child: SingleChildScrollView(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final p in state.projects)
                      _ProjectChip(
                        project: p,
                        accent: accent,
                        onToggle: (v) => state.toggleProject(p.path, v),
                        onRemove: () => state.removeProject(p.path),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _pickFolder(BuildContext context) async {
    final dir = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Loyiha papkasini tanlang',
    );
    if (dir == null) return;
    if (!Directory(dir).existsSync()) return;
    await state.addProject(dir);
  }
}

class _ProjectChip extends StatefulWidget {
  const _ProjectChip({
    required this.project,
    required this.accent,
    required this.onToggle,
    required this.onRemove,
  });

  final ProjectEntry project;
  final Color accent;
  final ValueChanged<bool> onToggle;
  final VoidCallback onRemove;

  @override
  State<_ProjectChip> createState() => _ProjectChipState();
}

class _ProjectChipState extends State<_ProjectChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final on = p.enabled;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: () => widget.onToggle(!on),
        child: Tooltip(
          message: p.lastCleaned == null
              ? p.path
              : '${p.path}\nOxirgi tozalash: ${formatAge(p.lastCleaned)} '
                    '(${formatBytes(p.lastFreedBytes)})',
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.fromLTRB(11, 8, 7, 8),
            decoration: BoxDecoration(
              color: on
                  ? widget.accent.withValues(alpha: _hover ? 0.2 : 0.13)
                  : AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: on
                    ? widget.accent.withValues(alpha: 0.42)
                    : AppColors.stroke,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  on ? Icons.check_circle_rounded : Icons.circle_outlined,
                  size: 15,
                  color: on ? widget.accent : AppColors.textFaint,
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 190),
                  child: Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: on ? AppColors.text : AppColors.textFaint,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                AnimatedOpacity(
                  opacity: _hover ? 1 : 0,
                  duration: const Duration(milliseconds: 140),
                  child: IconButton(
                    onPressed: _hover ? widget.onRemove : null,
                    icon: const Icon(Icons.close_rounded, size: 14),
                    color: AppColors.textFaint,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 20,
                      minHeight: 20,
                    ),
                    tooltip: 'Ro\'yxatdan olib tashlash',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
