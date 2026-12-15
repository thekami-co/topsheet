import 'dart:async';

import 'package:flutter/services.dart';

/// Result of a Google Play In-App Updates check.
class PlayUpdateStatus {
  const PlayUpdateStatus({
    required this.updateAvailable,
    required this.downloaded,
    this.availableVersionCode,
  });

  final bool updateAvailable;

  /// True once a flexible update has finished downloading and is waiting to
  /// be installed by `completeFlexibleUpdate`.
  final bool downloaded;
  final int? availableVersionCode;
}

/// Thin abstraction over the Play In-App Updates API. The real implementation
/// talks to the Android Play Core library through a method channel; tests use
/// a fake so no Play Store or network access is needed.
abstract class PlayUpdateClient {
  Future<PlayUpdateStatus?> checkForUpdate();

  /// Starts Play's flexible update flow. Returns true when the user accepted
  /// the update, false when they cancelled or the flow could not start.
  Future<bool> startFlexibleUpdate();

  /// Installs an already downloaded flexible update.
  Future<bool> completeFlexibleUpdate();
}

class MethodChannelPlayUpdateClient implements PlayUpdateClient {
  const MethodChannelPlayUpdateClient();

  static const _channel = MethodChannel('topsheet/play_update');
  static final _downloadEvents = StreamController<void>.broadcast();

  static Stream<void> get downloadEvents {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'updateDownloaded') _downloadEvents.add(null);
    });
    return _downloadEvents.stream;
  }

  @override
  Future<PlayUpdateStatus?> checkForUpdate() async {
    try {
      final map = await _channel.invokeMapMethod<String, dynamic>(
        'checkForUpdate',
      );
      if (map == null) return null;
      return PlayUpdateStatus(
        updateAvailable: map['updateAvailable'] == true,
        downloaded: map['downloaded'] == true,
        availableVersionCode: map['availableVersionCode'] is int
            ? map['availableVersionCode'] as int
            : null,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> startFlexibleUpdate() async {
    try {
      return await _channel.invokeMethod<bool>('startFlexibleUpdate') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> completeFlexibleUpdate() async {
    try {
      return await _channel.invokeMethod<bool>('completeFlexibleUpdate') ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
