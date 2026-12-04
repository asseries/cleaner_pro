import 'dart:io';
import 'package:flutter/material.dart';

import '../../services/permissions.dart';
import '../theme.dart';
import 'glass.dart';

/// Ruxsat yo'qligini aytadigan panel.
///
/// Sandbox o'chirilgan bo'lsa ham macOS `~/Desktop`, `~/Downloads`,
/// `~/Documents` va `~/.Trash` ga kirishni alohida so'raydi — bo'lim shu
/// sababdan bo'sh ko'rinadi. Foydalanuvchi buni bilishi va bir bosishda
/// tuzata olishi kerak.
class PermissionBanner extends StatelessWidget {
  const PermissionBanner({
    super.key,
    required this.denied,
    required this.fullDiskAccess,
    required this.onRecheck,
    this.checking = false,
  });

  final List<AccessResult> denied;
  final bool fullDiskAccess;
  final VoidCallback onRecheck;
  final bool checking;

  @override
  Widget build(BuildContext context) {
    if (denied.isEmpty) return const SizedBox.shrink();

    if (Platform.isWindows) {
      final recycleBin = denied.any((d) => d.path == 'Recycle Bin');
      return GlassPanel(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              recycleBin
                  ? 'Windows chiqindi qutisini Explorer orqali ko‘ring va boshqaring.'
                  : 'Quyidagi papkalarni o‘qib bo‘lmadi. Explorer orqali yo‘l va kirish ruxsatlarini tekshiring.',
              style: const TextStyle(color: AppColors.textDim),
            ),
            for (final d in denied)
              Text(
                '${d.path}: ${d.error ?? ''}',
                style: const TextStyle(color: AppColors.textFaint),
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 9,
              children: [
                if (recycleBin)
                  GhostButton(
                    label: 'Chiqindi qutisini ochish',
                    icon: Icons.delete_outline,
                    onPressed: () => Permissions.openPane(PrivacyPane.fullDisk),
                  ),
                GhostButton(
                  label: 'Qayta tekshirish',
                  icon: Icons.refresh,
                  onPressed: checking ? null : onRecheck,
                ),
              ],
            ),
          ],
        ),
      );
    }

    return GlassPanel(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      borderColor: AppColors.warning.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.lock_outline_rounded,
                size: 18,
                color: AppColors.warning,
              ),
              const SizedBox(width: 9),
              const Expanded(
                child: Text(
                  'Bu joylarga kirish cheklangan',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.warning,
                  ),
                ),
              ),
              if (checking)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 1.6),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            Platform.isWindows
                ? 'Windows chiqindi qutisini Explorer orqali boshqaring. Boshqa papkalar uchun Explorer orqali kirish ruxsatini tekshiring.'
                : fullDiskAccess
                ? 'Full Disk Access yoqilgan, lekin quyidagilarga hali ruxsat '
                      'yo\'q. Ro\'yxatdan Cleaner Pro ni o\'chirib qayta '
                      'qo\'shing yoki ilovani qayta ishga tushiring.'
                : '1) "Full Disk Access" tugmasini bosing.  2) Ro\'yxatga '
                      'Cleaner Pro ni qo\'shing — "Ilovani Finder\'da '
                      'ko\'rsatish" uni topib beradi, o\'sha ilovani '
                      'ro\'yxatga sudrang.  3) "Ilovani qayta ishga '
                      'tushirish" — macOS ruxsatni faqat shundan keyin '
                      'qo\'llaydi.',
            style: const TextStyle(fontSize: 12, color: AppColors.textDim),
          ),
          const SizedBox(height: 10),
          for (final d in denied.take(6))
            Padding(
              padding: const EdgeInsets.only(bottom: 3),
              child: Row(
                children: [
                  const Icon(
                    Icons.block_rounded,
                    size: 12,
                    color: AppColors.textFaint,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      d.shortPath,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontFamily: 'Menlo',
                        color: AppColors.textFaint,
                      ),
                    ),
                  ),
                  if (d.error != null)
                    Text(
                      d.error!,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textFaint,
                      ),
                    ),
                ],
              ),
            ),
          if (denied.length > 6)
            Text(
              '… va yana ${denied.length - 6} ta',
              style: const TextStyle(
                fontSize: 11.5,
                color: AppColors.textFaint,
              ),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 9,
            runSpacing: 8,
            children: [
              GhostButton(
                label: Platform.isWindows
                    ? 'Chiqindi qutisini ochish'
                    : 'Full Disk Access',
                icon: Icons.shield_outlined,
                onPressed: () => Permissions.openPane(PrivacyPane.fullDisk),
              ),
              GhostButton(
                label: 'Fayl va papkalar',
                icon: Icons.folder_open_rounded,
                onPressed: () =>
                    Permissions.openPane(PrivacyPane.filesAndFolders),
              ),
              GhostButton(
                label: 'Ilovani papkada ko‘rsatish',
                icon: Icons.my_location_rounded,
                onPressed: Permissions.revealApp,
              ),
              GhostButton(
                label: 'Qayta tekshirish',
                icon: Icons.refresh_rounded,
                onPressed: checking ? null : onRecheck,
              ),
              // Ruxsat berilgandan keyin macOS uni faqat qayta ishga
              // tushirgandan so'ng qo'llaydi.
              GhostButton(
                label: 'Ilovani qayta ishga tushirish',
                icon: Icons.restart_alt_rounded,
                onPressed: Permissions.restartApp,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
