import 'dart:convert';

const String kGithubOwner = 'roshancodespace';
const String kGithubRepo = 'badmoshi';
const String kLatestReleaseUrl =
    'https://api.github.com/repos/$kGithubOwner/$kGithubRepo/releases/latest';

class ReleaseInfo {
  final String version;
  final String tagName;
  final String? apkUrl;
  final String htmlUrl;
  final String notes;

  const ReleaseInfo({
    required this.version,
    required this.tagName,
    required this.apkUrl,
    required this.htmlUrl,
    required this.notes,
  });
}

/// Strips leading 'v' and trailing '+build' metadata, then compares X.Y.Z.
int compareSemver(String a, String b) {
  List<int> parse(String v) {
    final clean = v.trim().replaceFirst(RegExp(r'^v'), '').split('+').first.split('-').first;
    final parts = clean.split('.');
    return [
      parts.isNotEmpty ? int.tryParse(parts[0]) ?? 0 : 0,
      parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0,
      parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0,
    ];
  }

  final pa = parse(a);
  final pb = parse(b);
  for (var i = 0; i < 3; i++) {
    if (pa[i] != pb[i]) return pa[i].compareTo(pb[i]);
  }
  return 0;
}

ReleaseInfo? parseLatestRelease(String jsonBody) {
  final decoded = jsonDecode(jsonBody);
  if (decoded is! Map<String, dynamic>) return null;

  final tagName = (decoded['tag_name'] as String?)?.trim() ?? '';
  if (tagName.isEmpty) return null;

  final version = tagName.replaceFirst(RegExp(r'^v'), '');
  final htmlUrl = (decoded['html_url'] as String?) ?? '';
  final notes = (decoded['body'] as String?) ?? '';

  String? apkUrl;
  final assets = decoded['assets'];
  if (assets is List) {
    for (final asset in assets) {
      if (asset is Map<String, dynamic>) {
        final name = (asset['name'] as String?) ?? '';
        if (name.toLowerCase().endsWith('.apk')) {
          apkUrl = asset['browser_download_url'] as String?;
          break;
        }
      }
    }
  }

  return ReleaseInfo(
    version: version,
    tagName: tagName,
    apkUrl: apkUrl,
    htmlUrl: htmlUrl,
    notes: notes,
  );
}
