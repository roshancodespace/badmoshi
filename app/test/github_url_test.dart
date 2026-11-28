import 'package:flutter_test/flutter_test.dart';
import 'package:remote_coder/core/github_url.dart';

void main() {
  group('parseGitHubRepoUrl', () {
    test('parses root repo URL to HEAD zip', () {
      final parsed = parseGitHubRepoUrl('https://github.com/flutter/flutter');
      expect(parsed?.owner, 'flutter');
      expect(parsed?.repo, 'flutter');
      expect(parsed?.branch, isNull);
      expect(parsed?.archiveUri.toString(), 'https://github.com/flutter/flutter/archive/HEAD.zip');
    });

    test('strips .git suffix', () {
      final parsed = parseGitHubRepoUrl('github.com/user/demo.git');
      expect(parsed?.repo, 'demo');
      expect(parsed?.archiveUri.toString(), 'https://github.com/user/demo/archive/HEAD.zip');
    });

    test('parses /tree/<branch> URL', () {
      final parsed = parseGitHubRepoUrl('https://github.com/user/demo/tree/dev');
      expect(parsed?.branch, 'dev');
      expect(parsed?.archiveUri.toString(), 'https://github.com/user/demo/archive/refs/heads/dev.zip');
    });

    test('rejects non-GitHub or malformed URLs', () {
      expect(parseGitHubRepoUrl('https://gitlab.com/a/b'), isNull);
      expect(parseGitHubRepoUrl('https://github.com/onlyowner'), isNull);
      expect(parseGitHubRepoUrl(''), isNull);
    });
  });
}

