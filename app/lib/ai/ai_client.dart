import 'dart:convert';
import 'package:http/http.dart' as http;
import '../core/ai_models.dart';
import '../core/config.dart';
import '../core/zip_filter.dart';

class AiCallResult<T> {
  final T data;
  final AiProvider provider;
  final String model;
  final int keyIndex;

  const AiCallResult({
    required this.data,
    required this.provider,
    required this.model,
    required this.keyIndex,
  });
}

class AiClient {
  Future<AiCallResult<({String name, List<ProjectFile> files})>> generateProject({
    required AppConfig config,
    required String topic,
    required AiProjectSize size,
  }) {
    final prompt = buildProjectPrompt(topic: topic, size: size);
    return _runWithFailover(
      config: config,
      prompt: prompt,
      jsonMode: true,
      parser: (raw) => parseGeneratedProjectJson(raw, 'ai-project'),
    );
  }

  Future<AiCallResult<({String name, List<ProjectFile> files})>>
      generateNextFeature({
    required AppConfig config,
    required String projectName,
    required List<String> existingPaths,
    String? hint,
  }) {
    final prompt = buildNextFeaturePrompt(
      projectName: projectName,
      existingPaths: existingPaths,
      hint: hint,
    );
    return _runWithFailover(
      config: config,
      prompt: prompt,
      jsonMode: true,
      parser: (raw) => parseGeneratedProjectJson(raw, projectName),
    );
  }

  Future<AiCallResult<String>> continueOpenFile({
    required AppConfig config,
    required String filePath,
    required String contentUpToCursor,
    String? instruction,
  }) {
    final prompt = buildContinueFilePrompt(
      filePath: filePath,
      contentUpToCursor: contentUpToCursor,
      instruction: instruction,
    );
    return _runWithFailover(
      config: config,
      prompt: prompt,
      jsonMode: false,
      parser: parseGeneratedSnippet,
    );
  }

  Future<AiCallResult<T>> _runWithFailover<T>({
    required AppConfig config,
    required String prompt,
    required bool jsonMode,
    required T Function(String raw) parser,
  }) async {
    final geminiKeys = parseKeyList(config.geminiApiKeys);
    final groqKeys = parseKeyList(config.groqApiKeys);

    final geminiModel = normalizeGeminiModel(config.geminiModel);
    final groqModel = normalizeGroqModel(config.groqModel);
    final attempts = <({AiProvider provider, String model, String key, int idx})>[];
    if (config.aiProvider == AiProvider.gemini) {
      for (var i = 0; i < geminiKeys.length; i++) {
        attempts.add((
          provider: AiProvider.gemini,
          model: geminiModel,
          key: geminiKeys[i],
          idx: i + 1,
        ));
      }
      for (var i = 0; i < groqKeys.length; i++) {
        attempts.add((
          provider: AiProvider.groq,
          model: groqModel,
          key: groqKeys[i],
          idx: i + 1,
        ));
      }
    } else {
      for (var i = 0; i < groqKeys.length; i++) {
        attempts.add((
          provider: AiProvider.groq,
          model: groqModel,
          key: groqKeys[i],
          idx: i + 1,
        ));
      }
      for (var i = 0; i < geminiKeys.length; i++) {
        attempts.add((
          provider: AiProvider.gemini,
          model: geminiModel,
          key: geminiKeys[i],
          idx: i + 1,
        ));
      }
    }

    if (attempts.isEmpty) {
      throw StateError(
        'No API keys configured. Add Gemini or Groq keys in Settings.',
      );
    }

    final errors = <String>[];
    for (final attempt in attempts) {
      try {
        final raw = attempt.provider == AiProvider.gemini
            ? await _callGemini(
                apiKey: attempt.key,
                model: attempt.model,
                prompt: prompt,
                jsonMode: jsonMode,
              )
            : await _callGroq(
                apiKey: attempt.key,
                model: attempt.model,
                prompt: prompt,
                jsonMode: jsonMode,
              );
        final parsed = parser(raw);
        return AiCallResult(
          data: parsed,
          provider: attempt.provider,
          model: attempt.model,
          keyIndex: attempt.idx,
        );
      } catch (e) {
        final label = '${attempt.provider.name}#${attempt.idx}';
        errors.add('$label: ${e.toString().replaceFirst('Exception: ', '')}');
      }
    }

    throw Exception('All ${attempts.length} API keys failed (${errors.last})');
  }

  String _extractApiError(http.Response res) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map<String, dynamic>) {
        final err = decoded['error'];
        if (err is Map<String, dynamic>) {
          final msg = (err['message'] as String?)?.trim();
          final code = (err['code'] as String?)?.trim();
          if (msg != null && msg.isNotEmpty) {
            final shortMsg = msg.length > 120 ? '${msg.substring(0, 120)}...' : msg;
            return code != null && code.isNotEmpty
                ? 'HTTP ${res.statusCode} ($code): $shortMsg'
                : 'HTTP ${res.statusCode}: $shortMsg';
          }
        }
      }
    } catch (_) {
      // Ignore non-JSON error bodies.
    }
    return 'HTTP ${res.statusCode}';
  }

  Future<String> _callGemini({
    required String apiKey,
    required String model,
    required String prompt,
    required bool jsonMode,
    bool allowFallback = true,
  }) async {
    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/${Uri.encodeComponent(model.trim())}:generateContent',
      {'key': apiKey.trim()},
    );
    final body = <String, dynamic>{
      'contents': [
        {
          'parts': [
            {'text': prompt}
          ]
        }
      ],
      'generationConfig': {
        'temperature': 0.85,
        'maxOutputTokens': 16384,
        if (jsonMode) 'responseMimeType': 'application/json',
      },
    };

    final res = await http
        .post(
          uri,
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 75));

    if (res.statusCode == 400 && jsonMode && allowFallback) {
      return _callGemini(
        apiKey: apiKey,
        model: model,
        prompt: prompt,
        jsonMode: false,
        allowFallback: false,
      );
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractApiError(res));
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final candidates = decoded['candidates'] as List<dynamic>? ?? const [];
    if (candidates.isEmpty) {
      throw Exception('Empty Gemini response');
    }
    final content = candidates.first['content'] as Map<String, dynamic>?;
    final parts = content?['parts'] as List<dynamic>? ?? const [];
    final text = parts.isNotEmpty ? parts.first['text'] as String? : null;
    if (text == null || text.trim().isEmpty) {
      throw Exception('No text in Gemini response');
    }
    return text;
  }

  Future<String> _callGroq({
    required String apiKey,
    required String model,
    required String prompt,
    required bool jsonMode,
    bool includeMaxTokens = true,
  }) async {
    final uri = Uri.parse('https://api.groq.com/openai/v1/chat/completions');
    final body = <String, dynamic>{
      'model': model.trim(),
      'temperature': 0.85,
      if (includeMaxTokens) 'max_tokens': 8192,
      'messages': [
        {'role': 'user', 'content': prompt}
      ],
      if (jsonMode) 'response_format': {'type': 'json_object'},
    };

    final res = await http
        .post(
          uri,
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${apiKey.trim()}',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 75));

    // Groq returns HTTP 400 (json_validate_failed) when strict JSON mode
    // trips on reasoning tags, escaping, or token limits; retry without it.
    if (res.statusCode == 400 && (jsonMode || includeMaxTokens)) {
      return _callGroq(
        apiKey: apiKey,
        model: model,
        prompt: prompt,
        jsonMode: false,
        includeMaxTokens: false,
      );
    }

    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception(_extractApiError(res));
    }

    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    final choices = decoded['choices'] as List<dynamic>? ?? const [];
    if (choices.isEmpty) {
      throw Exception('Empty Groq response');
    }
    final message = choices.first['message'] as Map<String, dynamic>?;
    final text = message?['content'] as String?;
    if (text == null || text.trim().isEmpty) {
      throw Exception('No text in Groq response');
    }
    return text;
  }
}

