import 'package:flutter_test/flutter_test.dart';
import 'package:lyr/core/utils/release_notes.dart';

void main() {
  group('formatReleaseNotes', () {
    test('drops the version title and leading What\'s new heading', () {
      const source = '''
# Lyr 1.0.1

## What's new

- Faster update checks with a signed manifest.
- Offline downloads for JioSaavn and YouTube songs.

## Notes

- Android updates need the "Install unknown apps" permission.
''';
      expect(
        formatReleaseNotes(source),
        '• Faster update checks with a signed manifest.\n'
        '• Offline downloads for JioSaavn and YouTube songs.\n'
        '\n'
        'Notes\n'
        '\n'
        '• Android updates need the "Install unknown apps" permission.',
      );
    });

    test('drops What\'s new even when an intro line comes first', () {
      const source = '''
# Lyr 1.0.2

Short intro.

## What's new

- One change.

## Fixes

- One fix.
''';
      expect(
        formatReleaseNotes(source),
        'Short intro.\n\n• One change.\n\nFixes\n\n• One fix.',
      );
    });

    test('keeps a leading heading other than What\'s new', () {
      expect(
        formatReleaseNotes('# Lyr 2.0.0\n\n## Highlights\n\n- One\n'),
        'Highlights\n\n• One',
      );
      expect(
        formatReleaseNotes("# Lyr 2.0.0\n\n## What's new\n\n- One\n"),
        '• One',
      );
    });

    test('strips inline markdown and understands CRLF line endings', () {
      const source =
          '# Lyr 1.2.0\r\n\r\n## Fixes\r\n\r\n- **Bold** and *italic* and `code`\r\n'
          '- See [the guide](https://example.com/guide)\r\n- ![icon](https://example.com/i.png) Caption\r\n';
      expect(
        formatReleaseNotes(source),
        'Fixes\n\n'
        '• Bold and italic and code\n'
        '• See the guide (https://example.com/guide)\n'
        '• Caption',
      );
    });

    test('handles plain lines, numbered items, rules and blank input', () {
      expect(formatReleaseNotes(''), '');
      expect(formatReleaseNotes('   \n\n  '), '');
      expect(
        formatReleaseNotes('Intro line\n\n---\n1. First step\n\n\n2. Second step\n'),
        'Intro line\n\n1. First step\n\n2. Second step',
      );
    });

    test('never emits leading, trailing or repeated blank lines', () {
      final formatted = formatReleaseNotes('\n\n# Title\n\n## Notes\n\n\n\n- item\n\n\n');
      expect(formatted, 'Notes\n\n• item');
      expect(formatted.contains('\n\n\n'), isFalse);
    });
  });
}
