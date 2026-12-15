import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class DiscordServerStats {
  const DiscordServerStats({this.name, this.icon, this.members, this.online});

  final String? name;
  final Uri? icon;
  final int? members;
  final int? online;
}

class DiscordServerService {
  DiscordServerService({http.Client? client})
    : _client = client ?? http.Client();

  static const _serverId = '1475297254460887132';
  static final _inviteCode = RegExp(r'^[a-zA-Z0-9_-]+$');
  final http.Client _client;

  Future<DiscordServerStats> fetch() async {
    final widget = await _getJson(
      Uri.https('discord.com', '/api/v10/guilds/$_serverId/widget.json'),
    );
    final code = _readInviteCode(widget?['instant_invite']);
    final invite = code == null
        ? null
        : await _getJson(
            Uri.https('discord.com', '/api/v10/invites/$code', {
              'with_counts': 'true',
            }),
          );
    // Don't display metadata for a different server, even if Discord returns
    // an invite that points elsewhere.
    final rawGuild = invite?['guild'];
    final guild =
        rawGuild is Map<String, dynamic> && rawGuild['id'] == _serverId
        ? rawGuild
        : null;
    final icon = guild?['icon'];

    return DiscordServerStats(
      name: _text(widget?['name']) ?? _text(guild?['name']),
      online:
          _count(widget?['presence_count']) ??
          (guild != null
              ? _count(invite?['approximate_presence_count'])
              : null),
      members: guild != null
          ? _count(invite?['approximate_member_count'])
          : null,
      icon: icon is String && _inviteCode.hasMatch(icon)
          ? Uri.https('cdn.discordapp.com', '/icons/$_serverId/$icon.png', {
              'size': '128',
            })
          : null,
    );
  }

  Future<Map<String, dynamic>?> _getJson(Uri uri) async {
    try {
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 6));
      if (response.statusCode != 200) return null;
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      return json is Map<String, dynamic> ? json : null;
    } on TimeoutException {
      return null;
    } on http.ClientException {
      return null;
    } on FormatException {
      return null;
    }
  }

  static String? _readInviteCode(Object? value) {
    if (value is! String) return null;
    final uri = Uri.tryParse(value);
    if (uri == null || uri.scheme != 'https') return null;
    final code = switch ((uri.host, uri.pathSegments)) {
      ('discord.gg', [final code]) => code,
      ('discord.com', ['invite', final code]) => code,
      _ => null,
    };
    return code != null && _inviteCode.hasMatch(code) ? code : null;
  }

  static int? _count(Object? value) =>
      value is int && value >= 0 ? value : null;
  static String? _text(Object? value) =>
      value is String && value.trim().isNotEmpty ? value.trim() : null;

  void close() => _client.close();
}
