import 'version.dart';

/// Where the installed copy of TopSheet came from.
enum UpdateChannel {
  /// GitHub Releases APK (sideloaded/direct install).
  github,

  /// Google Play Store install, using the Play In-App Updates API.
  playStore,
}

class GithubAsset {
  const GithubAsset({required this.name, required this.downloadUrl});

  final String name;
  final String downloadUrl;
}

class GithubRelease {
  const GithubRelease({
    required this.version,
    required this.tag,
    required this.notes,
    required this.releaseUrl,
    required this.assets,
  });

  final SemanticVersion version;
  final String tag;
  final String notes;
  final String releaseUrl;
  final List<GithubAsset> assets;
}

/// A validated, user-facing update notification.
class AvailableUpdate {
  const AvailableUpdate({
    required this.channel,
    required this.currentVersion,
    required this.newVersion,
    this.notes = '',
    this.releaseUrl,
    this.assets = const [],
    this.newVersionCode,
    this.githubRun,
    this.currentGithubRun,
  });

  final UpdateChannel channel;
  final String currentVersion;

  /// Empty for Play Store updates: the API reports a version code, not a
  /// user-facing version name.
  final String newVersion;
  final String notes;
  final String? releaseUrl;
  final List<GithubAsset> assets;
  final int? newVersionCode;
  final int? githubRun;
  final int? currentGithubRun;

  String get githubReleaseKey =>
      githubRun == null ? newVersion : '$newVersion-$githubRun';
  String get currentVersionLabel => currentGithubRun == null
      ? currentVersion
      : '$currentVersion (build $currentGithubRun)';
  String get newVersionLabel =>
      githubRun == null ? newVersion : '$newVersion (build $githubRun)';

  bool get hasNotes => notes.trim().isNotEmpty;

  /// Identifies one notification within the current app session, so the
  /// same update can never open two dialogs.
  String get sessionKey => channel == UpdateChannel.github
      ? 'github:$githubReleaseKey'
      : 'play:$newVersionCode';
}
