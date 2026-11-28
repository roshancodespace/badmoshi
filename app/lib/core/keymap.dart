class HidKeyStroke {
  final int usage;
  final int modifiers;

  const HidKeyStroke(this.usage, [this.modifiers = 0]);
}

class HidModifiers {
  static const int none = 0x00;
  static const int lCtrl = 0x01;
  static const int lShift = 0x02;
  static const int lAlt = 0x04;
  static const int lGui = 0x08;
}

class HidSpecialKey {
  static const int enter = 0x28;
  static const int escape = 0x29;
  static const int backspace = 0x2A;
  static const int tab = 0x2B;
  static const int space = 0x2C;
  static const int home = 0x4A;
  static const int delete = 0x4C;
  static const int end = 0x4D;
  static const int right = 0x4F;
  static const int left = 0x50;
  static const int down = 0x51;
  static const int up = 0x52;
}

enum HostOs { windowsLinux, macOs }

const Map<String, HidKeyStroke> _usQwertyMap = {
  // Lowercase letters
  'a': HidKeyStroke(0x04), 'b': HidKeyStroke(0x05), 'c': HidKeyStroke(0x06),
  'd': HidKeyStroke(0x07), 'e': HidKeyStroke(0x08), 'f': HidKeyStroke(0x09),
  'g': HidKeyStroke(0x0A), 'h': HidKeyStroke(0x0B), 'i': HidKeyStroke(0x0C),
  'j': HidKeyStroke(0x0D), 'k': HidKeyStroke(0x0E), 'l': HidKeyStroke(0x0F),
  'm': HidKeyStroke(0x10), 'n': HidKeyStroke(0x11), 'o': HidKeyStroke(0x12),
  'p': HidKeyStroke(0x13), 'q': HidKeyStroke(0x14), 'r': HidKeyStroke(0x15),
  's': HidKeyStroke(0x16), 't': HidKeyStroke(0x17), 'u': HidKeyStroke(0x18),
  'v': HidKeyStroke(0x19), 'w': HidKeyStroke(0x1A), 'x': HidKeyStroke(0x1B),
  'y': HidKeyStroke(0x1C), 'z': HidKeyStroke(0x1D),
  // Uppercase letters
  'A': HidKeyStroke(0x04, HidModifiers.lShift),
  'B': HidKeyStroke(0x05, HidModifiers.lShift),
  'C': HidKeyStroke(0x06, HidModifiers.lShift),
  'D': HidKeyStroke(0x07, HidModifiers.lShift),
  'E': HidKeyStroke(0x08, HidModifiers.lShift),
  'F': HidKeyStroke(0x09, HidModifiers.lShift),
  'G': HidKeyStroke(0x0A, HidModifiers.lShift),
  'H': HidKeyStroke(0x0B, HidModifiers.lShift),
  'I': HidKeyStroke(0x0C, HidModifiers.lShift),
  'J': HidKeyStroke(0x0D, HidModifiers.lShift),
  'K': HidKeyStroke(0x0E, HidModifiers.lShift),
  'L': HidKeyStroke(0x0F, HidModifiers.lShift),
  'M': HidKeyStroke(0x10, HidModifiers.lShift),
  'N': HidKeyStroke(0x11, HidModifiers.lShift),
  'O': HidKeyStroke(0x12, HidModifiers.lShift),
  'P': HidKeyStroke(0x13, HidModifiers.lShift),
  'Q': HidKeyStroke(0x14, HidModifiers.lShift),
  'R': HidKeyStroke(0x15, HidModifiers.lShift),
  'S': HidKeyStroke(0x16, HidModifiers.lShift),
  'T': HidKeyStroke(0x17, HidModifiers.lShift),
  'U': HidKeyStroke(0x18, HidModifiers.lShift),
  'V': HidKeyStroke(0x19, HidModifiers.lShift),
  'W': HidKeyStroke(0x1A, HidModifiers.lShift),
  'X': HidKeyStroke(0x1B, HidModifiers.lShift),
  'Y': HidKeyStroke(0x1C, HidModifiers.lShift),
  'Z': HidKeyStroke(0x1D, HidModifiers.lShift),
  // Digits & shifted digit symbols
  '1': HidKeyStroke(0x1E), '!': HidKeyStroke(0x1E, HidModifiers.lShift),
  '2': HidKeyStroke(0x1F), '@': HidKeyStroke(0x1F, HidModifiers.lShift),
  '3': HidKeyStroke(0x20), '#': HidKeyStroke(0x20, HidModifiers.lShift),
  '4': HidKeyStroke(0x21), r'$': HidKeyStroke(0x21, HidModifiers.lShift),
  '5': HidKeyStroke(0x22), '%': HidKeyStroke(0x22, HidModifiers.lShift),
  '6': HidKeyStroke(0x23), '^': HidKeyStroke(0x23, HidModifiers.lShift),
  '7': HidKeyStroke(0x24), '&': HidKeyStroke(0x24, HidModifiers.lShift),
  '8': HidKeyStroke(0x25), '*': HidKeyStroke(0x25, HidModifiers.lShift),
  '9': HidKeyStroke(0x26), '(': HidKeyStroke(0x26, HidModifiers.lShift),
  '0': HidKeyStroke(0x27), ')': HidKeyStroke(0x27, HidModifiers.lShift),
  // Whitespace
  '\n': HidKeyStroke(HidSpecialKey.enter),
  '\t': HidKeyStroke(HidSpecialKey.tab),
  ' ': HidKeyStroke(HidSpecialKey.space),
  // Punctuation
  '-': HidKeyStroke(0x2D), '_': HidKeyStroke(0x2D, HidModifiers.lShift),
  '=': HidKeyStroke(0x2E), '+': HidKeyStroke(0x2E, HidModifiers.lShift),
  '[': HidKeyStroke(0x2F), '{': HidKeyStroke(0x2F, HidModifiers.lShift),
  ']': HidKeyStroke(0x30), '}': HidKeyStroke(0x30, HidModifiers.lShift),
  '\\': HidKeyStroke(0x31), '|': HidKeyStroke(0x31, HidModifiers.lShift),
  ';': HidKeyStroke(0x33), ':': HidKeyStroke(0x33, HidModifiers.lShift),
  "'": HidKeyStroke(0x34), '"': HidKeyStroke(0x34, HidModifiers.lShift),
  '`': HidKeyStroke(0x35), '~': HidKeyStroke(0x35, HidModifiers.lShift),
  ',': HidKeyStroke(0x36), '<': HidKeyStroke(0x36, HidModifiers.lShift),
  '.': HidKeyStroke(0x37), '>': HidKeyStroke(0x37, HidModifiers.lShift),
  '/': HidKeyStroke(0x38), '?': HidKeyStroke(0x38, HidModifiers.lShift),
};

const Map<String, String> _asciiFallback = {
  '\u2018': "'",
  '\u2019': "'",
  '\u201C': '"',
  '\u201D': '"',
  '\u2013': '-',
  '\u2014': '-',
  '\u00A0': ' ',
};

const Map<String, String> _qwertyNeighbors = {
  'a': 'sqwz', 'b': 'vghn', 'c': 'xdfv', 'd': 'serfcx', 'e': 'wsdr',
  'f': 'drtgvc', 'g': 'ftyhbv', 'h': 'gyujnb', 'i': 'ujko', 'j': 'huikmn',
  'k': 'jiolm', 'l': 'kop', 'm': 'njk', 'n': 'bhjm', 'o': 'iklp',
  'p': 'ol', 'q': 'wa', 'r': 'edft', 's': 'awdxz', 't': 'rfgy',
  'u': 'yhji', 'v': 'cfgb', 'w': 'qase', 'x': 'zsdc', 'y': 'tghu',
  'z': 'asx',
  '1': '2q', '2': '13w', '3': '24e', '4': '35r', '5': '46t',
  '6': '57y', '7': '68u', '8': '79i', '9': '80o', '0': '9p',
};

String normalizeCharForHid(String ch) => _asciiFallback[ch] ?? ch;

HidKeyStroke? charToHid(String ch) => _usQwertyMap[normalizeCharForHid(ch)];

bool isMappableText(String text) {
  for (final rune in text.runes) {
    final ch = String.fromCharCode(rune);
    if (ch == '\r') continue;
    if (charToHid(ch) == null) return false;
  }
  return true;
}

int countUnmappableChars(String text) {
  var count = 0;
  for (final rune in text.runes) {
    final ch = String.fromCharCode(rune);
    if (ch == '\r') continue;
    if (charToHid(ch) == null) count++;
  }
  return count;
}

String sanitizeTextForHid(String text) {
  final out = StringBuffer();
  final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  for (final rune in normalized.runes) {
    final ch = normalizeCharForHid(String.fromCharCode(rune));
    if (charToHid(ch) != null) {
      out.write(ch);
    }
  }
  return out.toString();
}

String? adjacentTypoChar(String ch, int seed) {
  final neighbors = _qwertyNeighbors[ch.toLowerCase()];
  if (neighbors == null || neighbors.isEmpty) return null;
  final pick = neighbors[seed.abs() % neighbors.length];
  return ch == ch.toUpperCase() && ch != ch.toLowerCase()
      ? pick.toUpperCase()
      : pick;
}

HidKeyStroke navigateShortcut(HostOs os) {
  final primary = os == HostOs.macOs ? HidModifiers.lGui : HidModifiers.lCtrl;
  return HidKeyStroke(0x0D, primary | HidModifiers.lAlt); // J
}

HidKeyStroke saveShortcut(HostOs os) {
  final primary = os == HostOs.macOs ? HidModifiers.lGui : HidModifiers.lCtrl;
  return HidKeyStroke(0x16, primary); // S
}

