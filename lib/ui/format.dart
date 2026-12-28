String formatSize(int n) {
  if (n < 1000) return '$n B';
  var v = n / 1024;
  for (final u in ['KB', 'MB', 'GB']) {
    if (v < 1000) return '${v.toStringAsFixed(v < 10 ? 1 : 0)} $u';
    v /= 1024;
  }
  return '${v.toStringAsFixed(1)} TB';
}
