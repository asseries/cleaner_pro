/// Hajm va sanani odam o'qiydigan ko'rinishga o'tkazish.
library;

String formatBytes(int bytes, {int decimals = 1}) {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final d = unit == 0 ? 0 : decimals;
  return '${value.toStringAsFixed(d)} ${units[unit]}';
}

String formatAge(DateTime? modified) {
  if (modified == null) return '—';
  final days = DateTime.now().difference(modified).inDays;
  if (days < 1) return 'bugun';
  if (days < 30) return '$days kun oldin';
  if (days < 365) return '${(days / 30).floor()} oy oldin';
  return '${(days / 365).floor()} yil oldin';
}
