import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../models/models.dart';
import '../../services/safety.dart';
import '../../state/app_state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'section_page.dart';

/// Katta va eski fayllar. Bular foydalanuvchi fayllari — hech qachon
/// avtomatik belgilanmaydi, faqat ko'rsatiladi.
class LargeFilesPage extends StatelessWidget {
  const LargeFilesPage({super.key, required this.state, required this.accent});

  final AppState state;
  final Color accent;

  static const _sizes = <int>[
    50 * 1024 * 1024,
    100 * 1024 * 1024,
    200 * 1024 * 1024,
    500 * 1024 * 1024,
    1024 * 1024 * 1024,
  ];

  static const _ages = <int, String>{
    0: 'Muddat muhim emas',
    30: '1 oydan eski',
    90: '3 oydan eski',
    180: '6 oydan eski',
    365: '1 yildan eski',
  };

  @override
  Widget build(BuildContext context) {
    return SectionPage(
      state: state,
      section: ScanSection.largeFiles,
      accent: accent,
      subtitle:
          '${formatBytes(state.largeMinBytes, decimals: 0)} dan katta '
          '${state.largeMinAgeDays == 0 ? 'fayllar' : 'va ${_ages[state.largeMinAgeDays] ?? '${state.largeMinAgeDays} kundan eski'} fayllar'}. '
          'Bular sizning fayllaringiz — o\'zingiz tanlaysiz.',
      canScan: state.largeRoots.isNotEmpty,
      emptyHint: state.largeRoots.isEmpty
          ? 'Qidiriladigan papka qo\'shing'
          : 'Skanerlashni boshlang',
      header: GlassPanel(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'QIDIRISH HUDUDI',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: AppColors.textDim,
                  ),
                ),
                const Spacer(),
                GhostButton(
                  label: 'Papka qo\'shish',
                  icon: Icons.create_new_folder_outlined,
                  onPressed: () async {
                    final dir = await FilePicker.platform.getDirectoryPath(
                      dialogTitle: 'Qidiriladigan papkani tanlang',
                    );
                    if (dir != null) await state.addLargeRoot(dir);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in state.largeRoots)
                  Chip(
                    label: Text(
                      r.replaceFirst(Safety.home, '~'),
                      style: const TextStyle(fontSize: 12),
                    ),
                    backgroundColor: AppColors.surface,
                    side: const BorderSide(color: AppColors.stroke),
                    deleteIcon: const Icon(Icons.close_rounded, size: 14),
                    onDeleted: () => state.removeLargeRoot(r),
                  ),
                if (state.largeRoots.isEmpty)
                  const Text(
                    'Masalan ~/Downloads yoki ~/Movies qo\'shing',
                    style: TextStyle(fontSize: 12, color: AppColors.textFaint),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text(
                  'CHEGARALAR',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: AppColors.textDim,
                  ),
                ),
                _Dropdown<int>(
                  value: _sizes.contains(state.largeMinBytes)
                      ? state.largeMinBytes
                      : _sizes[2],
                  items: {
                    for (final b in _sizes)
                      b: '${formatBytes(b, decimals: 0)} dan katta',
                  },
                  onChanged: (v) => state.setLargeMinBytes(v),
                ),
                _Dropdown<int>(
                  value: _ages.containsKey(state.largeMinAgeDays)
                      ? state.largeMinAgeDays
                      : 90,
                  items: _ages,
                  onChanged: (v) => state.setLargeMinAgeDays(v),
                ),
                const Text(
                  'O\'zgartirgach qayta skanerlang',
                  style: TextStyle(fontSize: 11, color: AppColors.textFaint),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Ilova uslubidagi ixcham tanlov ro'yxati.
class _Dropdown<T> extends StatelessWidget {
  const _Dropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final T value;
  final Map<T, String> items;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.stroke),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isDense: true,
          borderRadius: BorderRadius.circular(10),
          dropdownColor: const Color(0xFF141222),
          icon: const Icon(Icons.expand_more_rounded, size: 16),
          style: const TextStyle(fontSize: 12, color: AppColors.text),
          items: [
            for (final e in items.entries)
              DropdownMenuItem(value: e.key, child: Text(e.value)),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }
}
