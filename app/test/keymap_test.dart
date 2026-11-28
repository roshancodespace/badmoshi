import 'package:flutter_test/flutter_test.dart';
import 'package:remote_coder/core/keymap.dart';

void main() {
  group('charToHid', () {
    test('maps lowercase and uppercase letters with shift', () {
      final lower = charToHid('a');
      expect(lower?.usage, 0x04);
      expect(lower?.modifiers, 0);

      final upper = charToHid('A');
      expect(upper?.usage, 0x04);
      expect(upper?.modifiers, HidModifiers.lShift);
    });

    test('maps digits and shifted symbols', () {
      expect(charToHid('1')?.usage, 0x1E);
      expect(charToHid('1')?.modifiers, 0);
      expect(charToHid('!')?.usage, 0x1E);
      expect(charToHid('!')?.modifiers, HidModifiers.lShift);
      expect(charToHid('{')?.modifiers, HidModifiers.lShift);
      expect(charToHid('[')?.modifiers, 0);
    });

    test('normalizes smart quotes and em-dashes', () {
      expect(charToHid('\u201C')?.usage, charToHid('"')?.usage);
      expect(charToHid('\u2014')?.usage, charToHid('-')?.usage);
    });

    test('counts and sanitizes unsupported chars', () {
      expect(countUnmappableChars('hello 🚀 world'), 1);
      expect(sanitizeTextForHid('hi\r\n🚀!'), 'hi\n!');
    });

    test('host OS shortcuts switch between Ctrl and Cmd', () {
      expect(navigateShortcut(HostOs.windowsLinux).modifiers, HidModifiers.lCtrl | HidModifiers.lAlt);
      expect(navigateShortcut(HostOs.macOs).modifiers, HidModifiers.lGui | HidModifiers.lAlt);
      expect(saveShortcut(HostOs.windowsLinux).modifiers, HidModifiers.lCtrl);
      expect(saveShortcut(HostOs.macOs).modifiers, HidModifiers.lGui);
    });

    test('adjacentTypoChar preserves uppercase and avoids null for letters', () {
      final typo = adjacentTypoChar('K', 0);
      expect(typo, isNotNull);
      expect(typo, typo!.toUpperCase());
      expect(adjacentTypoChar(' ', 0), isNull);
    });
  });
}

