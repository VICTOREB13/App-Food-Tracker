/// Parses a localized decimal string into a finite [double], or `null` if invalid.
///
/// Trims surrounding whitespace and normalizes comma decimal separators to dots.
double? parseLocalizedDouble(String raw) {
  final normalized = raw.trim().replaceAll(',', '.');
  if (normalized.isEmpty) return null;
  final parsed = double.tryParse(normalized);
  if (parsed == null || !parsed.isFinite) return null;
  return parsed;
}
