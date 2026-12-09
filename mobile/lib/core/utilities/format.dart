import 'package:intl/intl.dart';

abstract final class Fmt {
  static const _symbols = {
    'INR': '₹',
    'USD': r'$',
    'EUR': '€',
    'GBP': '£',
    'SGD': r'S$',
    'AED': 'AED ',
  };

  /// Compact money: INR uses Lakh/Crore (₹50L, ₹2Cr); other currencies use K/M.
  static String money(num? v, [String currency = 'INR']) {
    if (v == null) return '—';
    final s = _symbols[currency] ?? '$currency ';
    if (currency == 'INR') {
      if (v >= 1e7) return '$s${_trim(v / 1e7)}Cr';
      if (v >= 1e5) return '$s${_trim(v / 1e5)}L';
      return '$s${NumberFormat.decimalPattern('en_IN').format(v)}';
    }
    return '$s${NumberFormat.compact().format(v)}';
  }

  static String range(num? min, num? max, [String currency = 'INR']) {
    if (min == null && max == null) return 'Flexible';
    if (min == null) return 'Up to ${money(max, currency)}';
    if (max == null) return '${money(min, currency)}+';
    return '${money(min, currency)}–${money(max, currency)}';
  }

  static String _trim(num v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);

  static String number(num? v) =>
      v == null ? '—' : NumberFormat.decimalPattern('en_IN').format(v);
  static String compact(num v) => NumberFormat.compact().format(v);

  static String relative(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inSeconds < 60) return 'now';
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 24) return '${d.inHours}h';
    if (d.inDays < 7) return '${d.inDays}d';
    return DateFormat('d MMM').format(t);
  }

  static String time(DateTime t) => DateFormat.jm().format(t);
  static String date(DateTime t) => DateFormat('d MMM yyyy').format(t);
  static String dateTime(DateTime t) =>
      DateFormat('EEE, d MMM · h:mm a').format(t);

  static String dayLabel(DateTime t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(t.year, t.month, t.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat('EEEE, d MMMM').format(t);
  }

  static String greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning!';
    if (h < 17) return 'Good afternoon!';
    return 'Good evening!';
  }

  static String fileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }
}
