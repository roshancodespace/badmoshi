import 'package:flutter_test/flutter_test.dart';
import 'package:remote_coder/core/ai_models.dart';
import 'package:remote_coder/core/config.dart';

void main() {
  test('parseKeyList splits, trims, and deduplicates stacked keys', () {
    final keys = parseKeyList(' key1 \n key2,key1; key3\n\n');
    expect(keys, ['key1', 'key2', 'key3']);
  });

  test('parseGeneratedProjectJson parses fenced JSON and sanitizes paths', () {
    const raw = '''```json
{
  "projectName": "demo-cache",
  "files": [
    { "path": "./src/../src/main.py", "content": "print('hi')\\r\\n" },
    { "path": "tests/test_main.py", "content": "def test_ok():\\n    assert True" }
  ]
}
```''';
    final parsed = parseGeneratedProjectJson(raw, 'fallback');
    expect(parsed.name, 'demo-cache');
    expect(parsed.files.length, 2);
    expect(parsed.files[0].path, 'src/src/main.py');
    expect(parsed.files[0].content, "print('hi')\n");
    expect(parsed.files[1].content.endsWith('\n'), isTrue);
  });

  test('AppConfig round-trips AI Studio settings cleanly', () {
    const cfg = AppConfig(
      aiProvider: AiProvider.groq,
      geminiApiKeys: 'g1\ng2',
      groqApiKeys: 'q1',
      geminiModel: 'gemini-3.8-flash',
      groqModel: 'llama-3.3-70b-versatile',
      autoExtendQueue: true,
      falseStartsEnabled: true,
    );
    final decoded = AppConfig.fromJson(cfg.toJson());
    expect(decoded.aiProvider, AiProvider.groq);
    expect(decoded.geminiApiKeys, 'g1\ng2');
    expect(decoded.groqApiKeys, 'q1');
    expect(decoded.geminiModel, 'gemini-3.8-flash');
    expect(decoded.autoExtendQueue, isTrue);
    expect(decoded.falseStartsEnabled, isTrue);
  });
}

