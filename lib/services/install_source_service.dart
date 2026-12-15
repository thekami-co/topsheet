import 'package:flutter/services.dart';

/// How this copy of TopSheet was installed.
enum InstallChannel {
  playStore,

  /// Sideloaded, including GitHub Release APKs and ADB installs.
  github,

  /// The installer package could not be read (rare platform error).
  unknown,
}

/// Detects whether the app was installed from the Play Store or sideloaded
/// (e.g. a GitHub Release APK) — used to decide which update channel to use
/// and whether to prompt for a Play rating or a GitHub star.
class InstallSourceService {
  InstallSourceService._();
  static final InstallSourceService instance = InstallSourceService._();

  static const _channel = MethodChannel('topsheet/install_source');

  InstallChannel? _channelCache;

  Future<InstallChannel> installChannel() async {
    final cached = _channelCache;
    if (cached != null) return cached;
    InstallChannel channel;
    try {
      final installer = await _channel.invokeMethod<String>('getInstaller');
      channel = installer == 'com.android.vending'
          ? InstallChannel.playStore
          : InstallChannel.github;
    } catch (_) {
      channel = InstallChannel.unknown;
    }
    _channelCache = channel;
    return channel;
  }

  Future<bool> isFromPlayStore() async {
    final channel = await installChannel();
    return channel == InstallChannel.playStore;
  }

  /// Android's preferred ABIs, most preferred first. Used to pick the right
  /// split APK from a GitHub release. Empty when the platform cannot answer.
  Future<List<String>> supportedAbis() async {
    try {
      final abis = await _channel.invokeListMethod<String>('getSupportedAbis');
      return abis ?? const [];
    } catch (_) {
      return const [];
    }
  }
}
