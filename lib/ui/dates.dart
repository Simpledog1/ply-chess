const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

/// `2 Jan`.
String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

/// `2 Jan 2026`.
String fullDate(DateTime d) => '${shortDate(d)} ${d.year}';

/// A PGN date tag (`2026.01.02`) as [fullDate]. The parts a PGN leaves open
/// (`2026.01.??`) are left out: `Jan 2026`, `2026`, or nothing at all.
String pgnDate(String tag) {
  final parts = tag.split('.');
  final year = int.tryParse(parts.first);
  if (year == null) return '';
  final month = parts.length > 1 ? int.tryParse(parts[1]) : null;
  if (month == null || month < 1 || month > 12) return '$year';
  final day = parts.length > 2 ? int.tryParse(parts[2]) : null;
  final name = '${_months[month - 1]} $year';
  return day == null || day < 1 || day > 31 ? name : '$day $name';
}
