/// Turns the small subset of Markdown used in release notes into compact
/// plain text for the in-app update dialog.
///
/// The dialog already shows the version as its title and labels the notes
/// block "What's new", so a leading `# Lyr x.y.z` title and a leading
/// `## What's new` heading are dropped. Other headings become plain lines,
/// list markers become bullets and basic inline Markdown is stripped.
String formatReleaseNotes(String markdown) {
  final lines = markdown.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n');
  final out = <String>[];
  var seenContent = false;

  for (final raw in lines) {
    final trimmed = raw.trim();
    // Drop H1 title lines such as "# Lyr 1.0.1".
    if (RegExp(r'^#\s+').hasMatch(trimmed)) continue;

    final heading = RegExp(r'^#{2,6}\s+(.*)$').firstMatch(trimmed);
    if (heading != null) {
      final text = _cleanInline(heading.group(1)!);
      if (text.isEmpty) continue;
      if (!seenContent &&
          text.toLowerCase().replaceAll('’', "'") == "what's new") {
        continue;
      }
      if (out.isNotEmpty && out.last.isNotEmpty) out.add('');
      out.add(text);
      out.add('');
      seenContent = true;
      continue;
    }

    if (RegExp(r'^([-*_])\1{2,}$').hasMatch(trimmed)) continue; // horizontal rule

    final bullet = RegExp(r'^\s*[-*+]\s+(.*)$').firstMatch(raw);
    final cleaned = _cleanInline(bullet != null ? bullet.group(1)! : trimmed);
    if (bullet != null) {
      out.add('• $cleaned');
      seenContent = true;
      continue;
    }
    if (cleaned.isEmpty) {
      if (out.isNotEmpty && out.last.isNotEmpty) out.add('');
      continue;
    }
    out.add(cleaned);
    seenContent = true;
  }

  final result = <String>[];
  for (final line in out) {
    if (line.isEmpty && (result.isEmpty || result.last.isEmpty)) continue;
    result.add(line);
  }
  while (result.isNotEmpty && result.last.isEmpty) {
    result.removeLast();
  }
  return result.join('\n');
}

String _cleanInline(String text) {
  var value = text.trim();
  value = value.replaceAllMapped(
    RegExp(r'!\[[^\]]*\]\([^)]+\)'),
    (_) => '',
  );
  value = value.replaceAllMapped(
    RegExp(r'\[([^\]]+)\]\(([^)]+)\)'),
    (match) => '${match.group(1)} (${match.group(2)})',
  );
  value = value.replaceAll('**', '').replaceAll('__', '').replaceAll('`', '');
  value = value.replaceAllMapped(
    RegExp(r'(?<!\*)\*([^*\n]+)\*(?!\*)'),
    (match) => match.group(1)!,
  );
  return value.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
}
