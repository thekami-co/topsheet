/// Builds a filename that is safe for Android document providers and share
/// targets. The visible title is kept elsewhere; this is only the file name.
String safePdfFileName(String name) {
  final cleaned = name
      .replaceAll(RegExp(r'[\x00-\x1F\x7F/\\:*?"<>|]'), '_')
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
  final base = cleaned.isEmpty ? 'topsheet' : cleaned;
  final bounded = base.length > 80 ? base.substring(0, 80).trim() : base;
  return '${bounded.isEmpty ? 'topsheet' : bounded}.pdf';
}
