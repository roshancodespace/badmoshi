import 'package:flutter_test/flutter_test.dart';
import 'package:remote_coder/core/editor_mirror.dart';

void main() {
  group('EditorMirror', () {
    test('tracks snapshot, focus, and nav.state events', () {
      final mirror = EditorMirror();
      mirror.applyEvent('hello', {
        'workspace': {'name': 'badmoshi'}
      });
      mirror.applyEvent('state.snapshot', {
        'focused': true,
        'active': {
          'path': 'lib/main.dart',
          'version': 1,
          'isDirty': false,
          'eol': '\n',
          'content': 'void main() {}',
          'selections': [
            {
              'anchor': {'line': 0, 'character': 4},
              'active': {'line': 0, 'character': 4},
            }
          ],
        },
      });

      expect(mirror.workspaceName, 'badmoshi');
      expect(mirror.focused, isTrue);
      expect(mirror.active?.cursorOffset, 4);

      mirror.applyEvent('window.focused', {'focused': false});
      expect(mirror.focused, isFalse);

      mirror.applyEvent('nav.state', {
        'open': true,
        'value': 'main.dart',
        'resolution': {'status': 'open', 'path': 'lib/main.dart'},
      });
      expect(mirror.navState.open, isTrue);
      expect(mirror.navState.resolutionStatus, 'open');
      expect(mirror.navState.resolutionPath, 'lib/main.dart');
    });

    test('applies doc.changed deltas high-to-low accurately', () {
      final mirror = EditorMirror();
      mirror.applyEvent('editor.active', {
        'path': 'a.txt',
        'version': 1,
        'isDirty': false,
        'eol': '\n',
        'content': 'hello world',
        'selections': [],
      });

      mirror.applyEvent('doc.changed', {
        'path': 'a.txt',
        'version': 2,
        'isDirty': true,
        'changes': [
          {'rangeOffset': 0, 'rangeLength': 5, 'text': 'hi'},
          {'rangeOffset': 6, 'rangeLength': 5, 'text': 'dart'},
        ],
      });

      expect(mirror.active?.content, 'hi dart');
      expect(mirror.active?.version, 2);
      expect(mirror.active?.isDirty, isTrue);
      expect(mirror.active?.cursorOffset, 7);
    });
  });
}

