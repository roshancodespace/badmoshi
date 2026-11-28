class GitHubArchiveTarget {
  final String owner;
  final String repo;
  final String? branch;
  final Uri archiveUri;

  const GitHubArchiveTarget({
    required this.owner,
    required this.repo,
    required this.branch,
    required this.archiveUri,
  });

  String get displayName => branch == null ? '$owner/$repo' : '$owner/$repo@$branch';
}

GitHubArchiveTarget? parseGitHubRepoUrl(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;

  Uri? uri;
  try {
    uri = Uri.parse(trimmed.startsWith('http') ? trimmed : 'https://$trimmed');
  } catch (_) {
    return null;
  }

  final host = uri.host.toLowerCase();
  if (host != 'github.com' && host != 'www.github.com') return null;

  final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segments.length < 2) return null;

  final owner = segments[0];
  var repo = segments[1];
  if (repo.endsWith('.git')) {
    repo = repo.substring(0, repo.length - 4);
  }
  if (owner.isEmpty || repo.isEmpty) return null;

  String? branch;
  if (segments.length >= 4 && (segments[2] == 'tree' || segments[2] == 'blob')) {
    branch = segments[3];
  } else if (segments.length >= 5 &&
      segments[2] == 'archive' &&
      segments[3] == 'refs' &&
      segments[4] == 'heads' &&
      segments.length >= 6) {
    final last = segments[5];
    branch = last.endsWith('.zip') ? last.substring(0, last.length - 4) : last;
  }

  final archivePath = branch == null
      ? '/$owner/$repo/archive/HEAD.zip'
      : '/$owner/$repo/archive/refs/heads/$branch.zip';

  return GitHubArchiveTarget(
    owner: owner,
    repo: repo,
    branch: branch,
    archiveUri: Uri.https('github.com', archivePath),
  );
}

