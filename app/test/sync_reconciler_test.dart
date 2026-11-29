import 'package:flutter_test/flutter_test.dart';
import 'package:remote_coder/core/sync_reconciler.dart';

void main() {
  group('planLineStep', () {
    test('skips matching VS Code auto-indent at start of line', () {
      final step = planLineStep(
        targetLines: ['void f() {', '  return;', '}'],
        lineIdx: 1,
        colIdx: 0,
        rawLiveContent: 'void f() {\n  \n}',
        rawLiveCursorOffset: 13,
      );
      expect(step, isA<LineStepSkipIndent>());
      expect((step as LineStepSkipIndent).newCol, 2);
    });

    test('deletes excess auto-indent when target line is less indented', () {
      final step = planLineStep(
        targetLines: ['if (a) {', '  b();', '}'],
        lineIdx: 2,
        colIdx: 0,
        rawLiveContent: 'if (a) {\n  b();\n  ',
        rawLiveCursorOffset: 18,
      );
      expect(step, isA<LineStepBackspace>());
      final bs = step as LineStepBackspace;
      expect(bs.count, 2);
      expect(bs.newCol, 0);
    });

    test('steps over auto-closed bracket right after cursor', () {
      final step = planLineStep(
        targetLines: ['foo()'],
        lineIdx: 0,
        colIdx: 4,
        rawLiveContent: 'foo()',
        rawLiveCursorOffset: 4,
      );
      expect(step, isA<LineStepOverCloser>());
      expect((step as LineStepOverCloser).newCol, 5);
    });

    test('detects auto-closed closing brace on next line', () {
      final step = planLineStep(
        targetLines: ['void f() {', '  x();', '}'],
        lineIdx: 1,
        colIdx: 6,
        rawLiveContent: 'void f() {\n  x();\n}',
        rawLiveCursorOffset: 17,
      );
      expect(step, isA<LineStepSkipAutoClosedNextLine>());
      final skip = step as LineStepSkipAutoClosedNextLine;
      expect(skip.nextLineIdx, 2);
      expect(skip.nextCol, 1);
    });

    test('computeResumePosition finds partially typed line and column', () {
      final pos = computeResumePosition(
        targetLines: ['line1', '  line2', 'line3'],
        rawLiveContent: 'line1\r\n  li',
      );
      expect(pos.lineIdx, 1);
      expect(pos.colIdx, 4);
    });
  });

  group('self-healing planner', () {
    test('computeSmartResumeFrontier keeps existing matching prefix across stops', () {
      const target = 'def a():\n    x = 1\n    return x\n';
      final frontier = computeSmartResumeFrontier(
        target: target,
        rawLiveContent: 'def a():\r\n    x = 1\r\n    ret',
      );
      expect(frontier, 'def a():\n    x = 1\n    ret'.length);
    });

    test('computeSmartResumeFrontier preserves matching lines below a corrupted line', () {
      const target = 'def a():\n    x = 1\n    return x';
      final frontier = computeSmartResumeFrontier(
        target: target,
        rawLiveContent: 'def aXX():\n    x = 1\n    ret',
      );
      expect(frontier, 'def a():\n    x = 1\n    ret'.length);
    });

    test('planHealStep deletes stray injected characters by navigating right after them', () {
      const target = 'def hello():\n    return 1\n';
      final frontier = 'def hello():\n    return 1'.length;
      final step = planHealStep(
        target: target,
        frontierOffset: frontier,
        rawLiveContent: 'def heXXllo():\n    return 1',
        rawLiveCursorOffset: 27,
      );
      expect(step, isA<HealBackspace>());
      final bs = step as HealBackspace;
      expect(bs.line, 0);
      expect(bs.col, 8); // right after "heXX"
      expect(bs.count, 2);
    });

    test('planHealStep inserts missing characters dropped or deleted mid-buffer', () {
      const target = 'def hello():\n    return 1\n';
      final frontier = 'def hello():\n    return 1'.length;
      final step = planHealStep(
        target: target,
        frontierOffset: frontier,
        rawLiveContent: 'def heo():\n    return 1',
        rawLiveCursorOffset: 23,
      );
      expect(step, isA<HealInsert>());
      final ins = step as HealInsert;
      expect(ins.line, 0);
      expect(ins.col, 6); // right after "def he"
      expect(ins.text, 'll');
    });

    test('planHealStep moves misaligned cursor back when buffer matches target', () {
      const target = 'print("hi")\nreturn 0';
      const frontier = 11;
      final step = planHealStep(
        target: target,
        frontierOffset: frontier,
        rawLiveContent: 'print("hi")',
        rawLiveCursorOffset: 3,
      );
      expect(step, isA<HealMoveCursor>());
      final mv = step as HealMoveCursor;
      expect(mv.line, 0);
      expect(mv.col, 11);
    });

    test('planHealStep preserves pending VS Code auto-closers ahead of cursor', () {
      const target = 'foo(bar)\n';
      const frontier = 4; // "foo("
      final step = planHealStep(
        target: target,
        frontierOffset: frontier,
        rawLiveContent: 'foo()',
        rawLiveCursorOffset: 4,
      );
      expect(step, isA<HealDone>());
    });

    test('planHealStep preserves VS Code auto-indent at line start so indent and heal never fight', () {
      const target = 'if (a) {\n  b();\n}';
      const frontier = 9; // right after "if (a) {\n" (line 1, col 0)
      final step = planHealStep(
        target: target,
        frontierOffset: frontier,
        rawLiveContent: 'if (a) {\n    ', // VS Code auto-indented 4 spaces
        rawLiveCursorOffset: 13,
      );
      expect(step, isA<HealDone>());
    });

    test('planHealStep does not move cursor before YAML auto-indent on blank line transition', () {
      const target = '  tools:\n    python: latest\n\n# Build';
      const frontier = '  tools:\n    python: latest\n'.length;
      final step = planHealStep(
        target: target,
        frontierOffset: frontier,
        rawLiveContent: '  tools:\n    python: latest\n    ',
        rawLiveCursorOffset: '  tools:\n    python: latest\n    '.length,
      );
      expect(step, isA<HealDone>());
    });
  });

  group('language-aware rules (HTML, JSX, JSDoc, Python)', () {
    test('HTML auto-closed closing tag ahead of cursor is preserved by heal', () {
      final html = LanguageProfile.resolve(path: 'index.html', languageId: 'html');
      const target = '<div>hello</div>';
      const frontier = '<div>he'.length;
      final step = planHealStep(
        target: target,
        frontierOffset: frontier,
        rawLiveContent: '<div>he</div>',
        rawLiveCursorOffset: frontier,
        language: html,
      );
      expect(step, isA<HealDone>());
    });

    test('HTML steps cleanly over auto-closed closing tag', () {
      final html = LanguageProfile.resolve(path: 'index.html');
      final step = planLineStep(
        targetLines: ['<div>hello</div>'],
        lineIdx: 0,
        colIdx: '<div>hello'.length,
        rawLiveContent: '<div>hello</div>',
        rawLiveCursorOffset: '<div>hello'.length,
        language: html,
      );
      expect(step, isA<LineStepOverCloser>());
      final over = step as LineStepOverCloser;
      expect(over.steps, '</div>'.length);
      expect(over.newCol, '<div>hello</div>'.length);
    });

    test('HTML detects auto-closed closing tag on next line after Enter', () {
      final html = LanguageProfile.resolve(languageId: 'html');
      final step = planLineStep(
        targetLines: ['<div>', '  hello', '</div>'],
        lineIdx: 1,
        colIdx: 7,
        rawLiveContent: '<div>\n  hello\n</div>',
        rawLiveCursorOffset: '<div>\n  hello'.length,
        language: html,
      );
      expect(step, isA<LineStepSkipAutoClosedNextLine>());
      final skip = step as LineStepSkipAutoClosedNextLine;
      expect(skip.nextLineIdx, 2);
      expect(skip.nextCol, '</div>'.length);
    });

    test('JSX auto-closed component tag and fragment are preserved and stepped over', () {
      final tsx = LanguageProfile.resolve(path: 'App.tsx');
      const target = '<Card><>ok</></Card>';
      const frontier = '<Card><>o'.length;
      expect(
        planHealStep(
          target: target,
          frontierOffset: frontier,
          rawLiveContent: '<Card><>o</></Card>',
          rawLiveCursorOffset: frontier,
          language: tsx,
        ),
        isA<HealDone>(),
      );

      final step = planLineStep(
        targetLines: [target],
        lineIdx: 0,
        colIdx: '<Card><>ok'.length,
        rawLiveContent: '<Card><>ok</></Card>',
        rawLiveCursorOffset: '<Card><>ok'.length,
        language: tsx,
      );
      expect(step, isA<LineStepOverCloser>());
      expect((step as LineStepOverCloser).steps, '</>'.length);
    });

    test('JSDoc auto-inserted * prefix is skipped when target has it and trimmed when not', () {
      final js = LanguageProfile.resolve(languageId: 'javascript');
      final skipStep = planLineStep(
        targetLines: ['/**', ' * hello', ' */'],
        lineIdx: 1,
        colIdx: 0,
        rawLiveContent: '/**\n * \n */',
        rawLiveCursorOffset: '/**\n * '.length,
        language: js,
      );
      expect(skipStep, isA<LineStepSkipIndent>());
      expect((skipStep as LineStepSkipIndent).newCol, 3);

      final trimStep = planLineStep(
        targetLines: ['/*', '  hello', '*/'],
        lineIdx: 1,
        colIdx: 0,
        rawLiveContent: '/*\n * \n*/',
        rawLiveCursorOffset: '/*\n * '.length,
        language: js,
      );
      expect(trimStep, isA<LineStepBackspace>());
      expect((trimStep as LineStepBackspace).count, 2);
      expect(trimStep.newCol, 1);
    });

    test('JSON handles }, after auto-closed } without duplicating braces', () {
      final json = LanguageProfile.resolve(path: 'package.json');
      final targetLines = [
        '{',
        '  "scripts": {',
        '    "build": "tsc"',
        '  },',
        '  "private": true',
        '}',
      ];
      final live = '{\n  "scripts": {\n    "build": "tsc"\n  }\n}';
      final step = planLineStep(
        targetLines: targetLines,
        lineIdx: 2,
        colIdx: targetLines[2].length,
        rawLiveContent: live,
        rawLiveCursorOffset: '{\n  "scripts": {\n    "build": "tsc"'.length,
        language: json,
      );
      expect(step, isA<LineStepSkipAutoClosedNextLine>());
      final skip = step as LineStepSkipAutoClosedNextLine;
      expect(skip.nextLineIdx, 3);
      expect(skip.nextCol, 3); // right before ','
    });

    test('JSON escaped quote does not skip over closing quote', () {
      final json = LanguageProfile.resolve(path: 'tsconfig.json');
      final target = '  "val": "a\\"b"';
      final live = '  "val": "a\\"';
      final step = planLineStep(
        targetLines: [target],
        lineIdx: 0,
        colIdx: '  "val": "a\\'.length,
        rawLiveContent: live,
        rawLiveCursorOffset: '  "val": "a\\'.length,
        language: json,
      );
      expect(step, isA<LineStepTypeChar>());
      expect((step as LineStepTypeChar).char, '"');
    });

    test('JSON opening quote types instead of skipping single stray quote', () {
      final json = LanguageProfile.resolve(path: 'package.json');
      final target = '  "name": "app"';
      final live = '  "name": "';
      final step = planLineStep(
        targetLines: [target],
        lineIdx: 0,
        colIdx: '  "name": '.length,
        rawLiveContent: live,
        rawLiveCursorOffset: '  "name": '.length,
        language: json,
      );
      expect(step, isA<LineStepTypeChar>());
      expect((step as LineStepTypeChar).char, '"');
    });
  });
}
