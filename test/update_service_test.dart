import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:topsheet/services/install_source_service.dart';
import 'package:topsheet/services/update/github_release_service.dart';
import 'package:topsheet/services/update/play_update_client.dart';
import 'package:topsheet/services/update/update_models.dart';
import 'package:topsheet/services/update/update_service.dart';
import 'package:topsheet/services/update/version.dart';

class _FakePlay implements PlayUpdateClient {
  _FakePlay({
    this.status,
    this.error,
    this.startResult = true,
    this.completeResult = true,
  });

  PlayUpdateStatus? status;
  Object? error;
  bool startResult;
  bool completeResult;
  int completes = 0;

  @override
  Future<PlayUpdateStatus?> checkForUpdate() async {
    if (error != null) throw error!;
    return status;
  }

  @override
  Future<bool> startFlexibleUpdate() async {
    if (error != null) throw error!;
    return startResult;
  }

  @override
  Future<bool> completeFlexibleUpdate() async {
    completes++;
    if (error != null) throw error!;
    return completeResult;
  }
}

String _releaseJson({
  String tag = 'v1.0.2-5',
  String body = 'Bug fixes and improvements.',
  bool draft = false,
  bool prerelease = false,
  List<Map<String, Object>> assets = const [],
  String htmlUrl = 'https://github.com/thekami-co/topsheet/releases/tag/v1.0.2',
}) => jsonEncode({
  'tag_name': tag,
  'body': body,
  'draft': draft,
  'prerelease': prerelease,
  'html_url': htmlUrl,
  'assets': assets,
});

MockClient _jsonClient(
  String body, {
  int status = 200,
  void Function()? onCall,
}) {
  return MockClient((_) async {
    onCall?.call();
    return http.Response(body, status);
  });
}

UpdateService _service({
  http.Client? githubClient,
  PlayUpdateClient? play,
  InstallChannel channel = InstallChannel.github,
  String version = '1.0.1',
  List<String> abis = const ['arm64-v8a'],
  ExternalOpener? openExternal,
  Clock? now,
}) {
  return UpdateService(
    github: GithubReleaseService(
      client: githubClient ?? _jsonClient('', status: 500),
    ),
    play: play ?? _FakePlay(),
    installedVersion: () async => version,
    channel: () async => channel,
    abis: () async => abis,
    openExternal: openExternal ?? (_) async => true,
    now: now ?? () => DateTime(2026, 1, 1),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('semantic version comparison', () {
    test('compares numerically, not alphabetically', () {
      expect(
        SemanticVersion.parse('1.0.10')!
            .isNewerThan(SemanticVersion.parse('1.0.9')!),
        isTrue,
      );
      expect(
        SemanticVersion.parse('1.1.0')!
            .isNewerThan(SemanticVersion.parse('1.0.10')!),
        isTrue,
      );
      expect(
        SemanticVersion.parse('1.0.9')!
            .isNewerThan(SemanticVersion.parse('1.0.10')!),
        isFalse,
      );
    });

    test('accepts the repository build suffix but ignores it', () {
      final release = SemanticVersion.parse('v1.0.1-123')!;
      final installed = SemanticVersion.parse('1.0.1+9')!;
      expect(release.isNewerThan(installed), isFalse);
      expect(release, installed);
    });

    test('rejects prereleases and invalid tags', () {
      expect(SemanticVersion.parse('v1.0.2-beta.1'), isNull);
      expect(SemanticVersion.parse('v1.0.2-rc1'), isNull);
      expect(SemanticVersion.parse('latest'), isNull);
      expect(SemanticVersion.parse('release-2026'), isNull);
      expect(SemanticVersion.parse(''), isNull);
      expect(SemanticVersion.parse(null), isNull);
    });
  });

  group('GitHub release checks', () {
    test('no update when the installed version matches', () async {
      final service = _service(
        githubClient: _jsonClient(_releaseJson(tag: 'v1.0.1-99')),
      );
      expect(await service.check(force: true), isNull);
    });

    test('detects and ignores individual runs of the same version', () async {
      final service = _service(
        githubClient: _jsonClient(_releaseJson(tag: 'v1.0.1-99')),
        version: '1.0.1-98',
      );
      final update = await service.check(force: true);
      expect(update?.githubReleaseKey, '1.0.1-99');
      await service.ignore(update!);
      expect(await service.check(force: true), isNull);
      final later = _service(
        githubClient: _jsonClient(_releaseJson(tag: 'v1.0.1-100')),
        version: '1.0.1-98',
      );
      expect((await later.check(force: true))?.githubRun, 100);
    });

    test('detects a newer release', () async {
      final service = _service(githubClient: _jsonClient(_releaseJson()));
      final update = await service.check(force: true);

      expect(update, isNotNull);
      expect(update!.channel, UpdateChannel.github);
      expect(update.currentVersion, '1.0.1');
      expect(update.newVersion, '1.0.2');
      expect(update.notes, contains('Bug fixes'));
    });

    test('rejects an older release', () async {
      final service = _service(
        githubClient: _jsonClient(_releaseJson(tag: 'v1.0.10')),
        version: '1.1.0',
      );
      expect(await service.check(force: true), isNull);
    });

    test('rejects prerelease flags and prerelease tags', () async {
      final flagged = _service(
        githubClient: _jsonClient(_releaseJson(prerelease: true)),
      );
      expect(await flagged.check(force: true), isNull);

      final tagged = _service(
        githubClient: _jsonClient(_releaseJson(tag: 'v1.0.2-beta.1')),
      );
      expect(await tagged.check(force: true), isNull);
    });

    test('rejects draft releases and invalid tags', () async {
      final draft = _service(
        githubClient: _jsonClient(_releaseJson(draft: true)),
      );
      expect(await draft.check(force: true), isNull);

      final invalid = _service(
        githubClient: _jsonClient(_releaseJson(tag: 'latest-build')),
      );
      expect(await invalid.check(force: true), isNull);
    });

    test('missing assets still fall back to the release page', () async {
      Uri? opened;
      final service = _service(
        githubClient: _jsonClient(_releaseJson()),
        openExternal: (uri) async {
          opened = uri;
          return true;
        },
      );
      final update = await service.check(force: true);
      expect(update!.assets, isEmpty);
      expect(await service.openUpdate(update), isTrue);
      expect(opened.toString(), contains('/releases/tag/v1.0.2'));
    });

    test('network failure is never reported as an update', () async {
      final service = _service(
        githubClient: MockClient(
          (_) async => throw http.ClientException('offline'),
        ),
      );
      expect(await service.check(force: true), isNull);
    });

    test('non-200 responses are ignored', () async {
      final service = _service(
        githubClient: _jsonClient(_releaseJson(), status: 503),
      );
      expect(await service.check(force: true), isNull);
    });

    test(
      'ignored version is persisted and newer releases show again',
      () async {
        final first = _service(githubClient: _jsonClient(_releaseJson()));
        final update = await first.check(force: true);
        expect(update, isNotNull);
        await first.ignore(update!);

        final same = _service(githubClient: _jsonClient(_releaseJson()));
        expect(await same.check(force: true), isNull);

        final newer = _service(
          githubClient: _jsonClient(_releaseJson(tag: 'v1.0.3')),
        );
        expect((await newer.check(force: true))?.newVersion, '1.0.3');
      },
    );

    test('rate limiting prevents repeated network calls', () async {
      var requests = 0;
      var now = DateTime(2026, 1, 1, 12);
      final service = _service(
        githubClient: _jsonClient(_releaseJson(), onCall: () => requests++),
        now: () => now,
      );

      expect(await service.check(), isNotNull);
      expect(await service.check(), isNull);
      expect(requests, 1);

      now = now.add(const Duration(hours: 7));
      expect(await service.check(), isNotNull);
      expect(requests, 2);
    });

    test('picks the APK matching the device ABI', () async {
      const assets = [
        GithubAsset(
          name: 'app-armeabi-v7a-release.apk',
          downloadUrl: 'https://example.com/arm.apk',
        ),
        GithubAsset(
          name: 'app-arm64-v8a-release.apk',
          downloadUrl: 'https://example.com/arm64.apk',
        ),
        GithubAsset(
          name: 'app-release.aab',
          downloadUrl: 'https://example.com/app.aab',
        ),
      ];

      expect(
        pickApkForAbis(assets, const ['arm64-v8a'])?.downloadUrl,
        'https://example.com/arm64.apk',
      );
      expect(
        pickApkForAbis(assets, const ['armeabi-v7a', 'armeabi'])?.name,
        'app-armeabi-v7a-release.apk',
      );
      expect(pickApkForAbis(assets, const ['x86_64']), isNull);
      expect(pickApkForAbis(const [], const ['arm64-v8a']), isNull);
    });
  });

  group('Play Store checks', () {
    test('uses Play and never touches GitHub for Play installs', () async {
      var githubCalls = 0;
      final play = _FakePlay(
        status: const PlayUpdateStatus(
          updateAvailable: true,
          downloaded: false,
          availableVersionCode: 42,
        ),
      );
      final service = _service(
        channel: InstallChannel.playStore,
        play: play,
        githubClient: _jsonClient('', onCall: () => githubCalls++),
      );

      final update = await service.check(force: true);
      expect(update, isNotNull);
      expect(update!.channel, UpdateChannel.playStore);
      expect(update.newVersionCode, 42);
      expect(githubCalls, 0);
    });

    test('reports no update when Play says none is available', () async {
      final service = _service(
        channel: InstallChannel.playStore,
        play: _FakePlay(
          status: const PlayUpdateStatus(
            updateAvailable: false,
            downloaded: false,
          ),
        ),
      );
      expect(await service.check(force: true), isNull);
    });

    test('Play API failure and missing services fail safely', () async {
      final failing = _service(
        channel: InstallChannel.playStore,
        play: _FakePlay(error: Exception('Play services unavailable')),
      );
      expect(await failing.check(force: true), isNull);

      final missing = _service(
        channel: InstallChannel.playStore,
        play: _FakePlay(),
      );
      expect(await missing.check(force: true), isNull);
    });

    test(
      'ignored Play version is suppressed until a newer code appears',
      () async {
        final play = _FakePlay(
          status: const PlayUpdateStatus(
            updateAvailable: true,
            downloaded: false,
            availableVersionCode: 42,
          ),
        );
        final first = _service(channel: InstallChannel.playStore, play: play);
        final update = await first.check(force: true);
        expect(update, isNotNull);
        await first.ignore(update!);

        final same = _service(channel: InstallChannel.playStore, play: play);
        expect(await same.check(force: true), isNull);

        play.status = const PlayUpdateStatus(
          updateAvailable: true,
          downloaded: false,
          availableVersionCode: 43,
        );
        final newer = _service(channel: InstallChannel.playStore, play: play);
        expect((await newer.check(force: true))?.newVersionCode, 43);
      },
    );

    test('duplicate prompts are suppressed for the session', () async {
      final service = _service();
      const first = AvailableUpdate(
        channel: UpdateChannel.github,
        currentVersion: '1.0.1',
        newVersion: '1.0.2',
      );
      const same = AvailableUpdate(
        channel: UpdateChannel.github,
        currentVersion: '1.0.1',
        newVersion: '1.0.2',
      );
      const newer = AvailableUpdate(
        channel: UpdateChannel.github,
        currentVersion: '1.0.1',
        newVersion: '1.0.3',
      );

      expect(service.wasPrompted(first), isFalse);
      service.markPrompted(first);
      expect(service.wasPrompted(same), isTrue);
      expect(service.wasPrompted(newer), isFalse);
    });

    test('update flow handles cancellation and failure safely', () async {
      final play = _FakePlay(
        status: const PlayUpdateStatus(
          updateAvailable: true,
          downloaded: false,
          availableVersionCode: 42,
        ),
        startResult: false,
      );
      final service = _service(channel: InstallChannel.playStore, play: play);
      final update = await service.check(force: true);

      expect(await service.openUpdate(update!), isFalse);

      play.error = Exception('flow failed');
      expect(await service.openUpdate(update), isFalse);
      expect(await service.completePlayUpdate(), isFalse);
    });

    test('downloaded flexible update can be completed', () async {
      final play = _FakePlay(
        status: const PlayUpdateStatus(
          updateAvailable: true,
          downloaded: true,
          availableVersionCode: 42,
        ),
      );
      final service = _service(channel: InstallChannel.playStore, play: play);

      expect(await service.playUpdateReady(), isTrue);
      expect(await service.check(force: true), isNull);
      expect(await service.completePlayUpdate(), isTrue);
      expect(play.completes, 1);
    });

    test(
      'unknown install source is skipped to avoid a wrong-channel prompt',
      () async {
        var githubCalls = 0;
        final service = _service(
          channel: InstallChannel.unknown,
          githubClient: _jsonClient(
            _releaseJson(),
            onCall: () => githubCalls++,
          ),
        );
        expect(await service.check(force: true), isNull);
        expect(githubCalls, 0);
      },
    );
  });
}
