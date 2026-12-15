import 'dart:convert';

import 'package:http/http.dart' as http;

import 'update_models.dart';
import 'version.dart';

/// Reads the latest published, non-prerelease release from GitHub.
class GithubReleaseService {
  GithubReleaseService({
    http.Client? client,
    this.timeout = const Duration(seconds: 8),
  }) : _client = client;

  static const repository = 'thekami-co/topsheet';
  static final latestReleaseUri = Uri.parse(
    'https://api.github.com/repos/$repository/releases/latest',
  );

  final http.Client? _client;
  final Duration timeout;

  Future<GithubRelease?> fetchLatest() async {
    final client = _client ?? http.Client();
    try {
      final response = await client
          .get(
            latestReleaseUri,
            headers: const {
              'Accept': 'application/vnd.github+json',
              'User-Agent': 'TopSheet-Update-Checker',
            },
          )
          .timeout(timeout);
      if (response.statusCode != 200) return null;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['draft'] == true || decoded['prerelease'] == true) {
        return null;
      }

      final tag = decoded['tag_name'];
      if (tag is! String) return null;
      final version = SemanticVersion.parse(tag);
      if (version == null) return null;

      final htmlUrl = decoded['html_url'];
      final releaseUrl = htmlUrl is String ? htmlUrl : '';
      final body = decoded['body'];
      final notes = body is String ? body : '';

      final assets = <GithubAsset>[];
      final rawAssets = decoded['assets'];
      if (rawAssets is List) {
        for (final raw in rawAssets) {
          if (raw is! Map) continue;
          final name = raw['name'];
          final url = raw['browser_download_url'];
          if (name is String && url is String && url.isNotEmpty) {
            assets.add(GithubAsset(name: name, downloadUrl: url));
          }
        }
      }

      return GithubRelease(
        version: version,
        tag: tag,
        notes: notes,
        releaseUrl: releaseUrl,
        assets: List.unmodifiable(assets),
      );
    } catch (_) {
      // Network errors, timeouts, bad JSON and unexpected shapes all mean
      // "no update information", never "an update is available".
      return null;
    } finally {
      if (_client == null) client.close();
    }
  }
}
