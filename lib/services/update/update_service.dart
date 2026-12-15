import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../install_source_service.dart';
import 'github_release_service.dart';
import 'play_update_client.dart';
import 'update_models.dart';
import 'version.dart';

typedef VersionReader = Future<String?> Function();
typedef ChannelReader = Future<InstallChannel> Function();
typedef AbiReader = Future<List<String>> Function();
typedef ExternalOpener = Future<bool> Function(Uri uri);
typedef Clock = DateTime Function();
typedef PrefsLoader = Future<SharedPreferences> Function();

/// Central update-checking service.
///
/// Responsibilities: installed version, distribution channel, GitHub release
/// lookup, Play In-App Updates lookup, version comparison, ignored-version
/// persistence, rate limiting and update actions. All side effects are
/// injectable so the logic can be tested without network, platform channels
/// or a real Play Store installation.
class UpdateService {
  UpdateService({
    GithubReleaseService? github,
    PlayUpdateClient? play,
    VersionReader? installedVersion,
    ChannelReader? channel,
    AbiReader? abis,
    ExternalOpener? openExternal,
    PrefsLoader? prefs,
    Clock? now,
    this.checkInterval = const Duration(hours: 6),
  }) : _github = github ?? GithubReleaseService(),
       _play = play ?? const MethodChannelPlayUpdateClient(),
       _installedVersion = installedVersion ?? _defaultInstalledVersion,
       _channel = channel ?? InstallSourceService.instance.installChannel,
       _abis = abis ?? InstallSourceService.instance.supportedAbis,
       _openExternal = openExternal ?? _defaultOpenExternal,
       _prefs = prefs ?? SharedPreferences.getInstance,
       _now = now ?? DateTime.now;

  static final UpdateService instance = UpdateService();

  static const _lastCheckKey = 'update_last_check_ms';
  static const _ignoredGithubKey = 'update_ignored_github_version';
  static const _ignoredPlayKey = 'update_ignored_play_version_code';

  final GithubReleaseService _github;
  final PlayUpdateClient _play;
  final VersionReader _installedVersion;
  final ChannelReader _channel;
  final AbiReader _abis;
  final ExternalOpener _openExternal;
  final PrefsLoader _prefs;
  final Clock _now;
  final Duration checkInterval;

  bool _checking = false;
  final Set<String> _prompted = {};

  static Future<String?> _defaultInstalledVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      // GitHub's run number is not the Android versionCode, particularly
      // for split APKs. Compare the same CI identifier on both sides.
      const run = int.fromEnvironment('GITHUB_RELEASE_RUN');
      return run > 0 ? '${info.version}-$run' : info.version;
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _defaultOpenExternal(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  /// Returns a validated update, or null when there is nothing to show.
  ///
  /// Never throws: network, platform and storage failures are treated as
  /// "no update information available".
  Future<AvailableUpdate?> check({bool force = false}) async {
    if (_checking) return null;
    _checking = true;
    try {
      final prefs = await _prefs();
      final now = _now();
      final last = prefs.getInt(_lastCheckKey);
      if (!force &&
          last != null &&
          now.difference(DateTime.fromMillisecondsSinceEpoch(last)) <
              checkInterval) {
        return null;
      }

      final current = SemanticVersion.parse(await _installedVersion());
      if (current == null) return null;

      final installChannel = await _channel();
      // Never guess the distribution channel. A null installer means a
      // sideloaded/GitHub install; an unreadable installer (unknown) means we
      // skip this check rather than show a Play prompt to a GitHub user or
      // vice versa. Play installs are reliably reported as
      // com.android.vending.
      if (installChannel == InstallChannel.unknown) return null;

      final update = installChannel == InstallChannel.playStore
          ? await _checkPlay(prefs, current)
          : await _checkGithub(prefs, current);

      await _recordCheck(prefs, now);
      if (update == null) return null;
      if (_prompted.contains(update.sessionKey)) return null;
      return update;
    } catch (_) {
      return null;
    } finally {
      _checking = false;
    }
  }

  Future<AvailableUpdate?> _checkGithub(
    SharedPreferences prefs,
    SemanticVersion current,
  ) async {
    final release = await _github.fetchLatest();
    if (release == null) return null;
    final newer =
        release.version.isNewerThan(current) ||
        (current.build > 0 &&
            release.version.compareGithubReleaseTo(current) > 0);
    if (!newer) return null;

    final ignored = SemanticVersion.parse(prefs.getString(_ignoredGithubKey));
    if (ignored != null &&
        release.version.compareGithubReleaseTo(ignored) <= 0) {
      return null;
    }

    return AvailableUpdate(
      channel: UpdateChannel.github,
      currentVersion: current.toString(),
      newVersion: release.version.toString(),
      githubRun: release.version.build > 0 ? release.version.build : null,
      currentGithubRun: current.build > 0 ? current.build : null,
      notes: release.notes,
      releaseUrl: release.releaseUrl,
      assets: release.assets,
    );
  }

  Future<AvailableUpdate?> _checkPlay(
    SharedPreferences prefs,
    SemanticVersion current,
  ) async {
    PlayUpdateStatus? status;
    try {
      status = await _play.checkForUpdate();
    } catch (_) {
      return null;
    }
    if (status == null || !status.updateAvailable || status.downloaded)
      return null;

    final code = status.availableVersionCode;
    final ignored = prefs.getInt(_ignoredPlayKey);
    if (code != null && ignored != null && code <= ignored) return null;

    return AvailableUpdate(
      channel: UpdateChannel.playStore,
      currentVersion: current.toString(),
      newVersion: '',
      newVersionCode: code,
    );
  }

  Future<void> _recordCheck(SharedPreferences prefs, DateTime now) async {
    try {
      await prefs.setInt(_lastCheckKey, now.millisecondsSinceEpoch);
    } catch (_) {
      // Rate limiting is an optimisation; never fail an update because of it.
    }
  }

  bool wasPrompted(AvailableUpdate update) =>
      _prompted.contains(update.sessionKey);

  void markPrompted(AvailableUpdate update) => _prompted.add(update.sessionKey);

  /// Persists "don't ask again for this version".
  ///
  /// GitHub ignores are permanent for that version (a newer release shows
  /// again). Play ignores are keyed by version code, so a newer Play release
  /// also shows again.
  Future<void> ignore(AvailableUpdate update) async {
    _prompted.add(update.sessionKey);
    try {
      final prefs = await _prefs();
      switch (update.channel) {
        case UpdateChannel.github:
          await prefs.setString(_ignoredGithubKey, update.githubReleaseKey);
          break;
        case UpdateChannel.playStore:
          final code = update.newVersionCode;
          if (code != null) {
            await prefs.setInt(_ignoredPlayKey, code);
          }
          break;
      }
      await _recordCheck(prefs, _now());
    } catch (_) {
      // An ignored prompt that cannot be persisted simply appears again on
      // the next launch; it must never crash the app.
    }
  }

  /// Performs the "Update Now" action for [update].
  Future<bool> openUpdate(AvailableUpdate update) async {
    if (update.channel == UpdateChannel.playStore) {
      try {
        return await _play.startFlexibleUpdate();
      } catch (_) {
        return false;
      }
    }

    final uri = await _githubUpdateUri(update);
    if (uri == null) return false;
    try {
      return await _openExternal(uri);
    } catch (_) {
      return false;
    }
  }

  Future<Uri?> _githubUpdateUri(AvailableUpdate update) async {
    List<String> abis = const [];
    try {
      abis = await _abis();
    } catch (_) {
      abis = const [];
    }
    final asset = pickApkForAbis(update.assets, abis);
    if (asset != null) {
      final uri = Uri.tryParse(asset.downloadUrl);
      if (uri != null) return uri;
    }
    final release = update.releaseUrl;
    return release == null || release.isEmpty ? null : Uri.tryParse(release);
  }

  /// True when Play has a flexible update downloaded and ready to install.
  Future<bool> playUpdateReady() async {
    try {
      if (await _channel() != InstallChannel.playStore) return false;
      final status = await _play.checkForUpdate();
      return status?.downloaded ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<bool> completePlayUpdate() async {
    try {
      return await _play.completeFlexibleUpdate();
    } catch (_) {
      return false;
    }
  }
}

/// Picks the APK asset matching the device's preferred ABI, most preferred
/// first, with a universal APK as fallback.
GithubAsset? pickApkForAbis(List<GithubAsset> assets, List<String> abis) {
  final apks = [
    for (final asset in assets)
      if (asset.name.toLowerCase().endsWith('.apk')) asset,
  ];
  if (apks.isEmpty) return null;

  for (final abi in abis) {
    final needle = abi.toLowerCase();
    for (final asset in apks) {
      if (asset.name.toLowerCase().contains(needle)) return asset;
    }
  }
  for (final asset in apks) {
    if (asset.name.toLowerCase().contains('universal')) return asset;
  }
  return null;
}
