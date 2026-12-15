import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:topsheet/services/discord_server_service.dart';

void main() {
  const id = '1475297254460887132';

  test(
    'combines widget presence with member count and icon from invite',
    () async {
      final client = MockClient((request) async {
        if (request.url.path == '/api/v10/guilds/$id/widget.json') {
          return http.Response(
            jsonEncode({
              'name': 'TheKami',
              'presence_count': 0,
              'instant_invite': 'https://discord.gg/example',
            }),
            200,
          );
        }
        expect(request.url.path, '/api/v10/invites/example');
        expect(request.url.queryParameters['with_counts'], 'true');
        return http.Response(
          jsonEncode({
            'guild': {'id': id, 'icon': 'abc123'},
            'approximate_member_count': 122,
            'approximate_presence_count': 4,
          }),
          200,
        );
      });
      final service = DiscordServerService(client: client);
      addTearDown(service.close);
      final stats = await service.fetch();
      expect(stats.name, 'TheKami');
      expect(stats.online, 0);
      expect(stats.members, 122);
      expect(
        stats.icon?.toString(),
        'https://cdn.discordapp.com/icons/$id/abc123.png?size=128',
      );
    },
  );

  test('keeps online count when the widget invite is unavailable', () async {
    final service = DiscordServerService(
      client: MockClient((request) async {
        if (request.url.path.endsWith('/widget.json')) {
          return http.Response(
            '''{"presence_count":9,"instant_invite":"https://discord.com/invite/example"}''',
            200,
          );
        }
        return http.Response('', 404);
      }),
    );
    addTearDown(service.close);
    final stats = await service.fetch();
    expect(stats.online, 9);
    expect(stats.members, isNull);
    expect(stats.icon, isNull);
  });

  test('reports unknown counts, not zero, when Discord is offline', () async {
    final service = DiscordServerService(
      client: MockClient((request) async {
        throw http.ClientException('Offline');
      }),
    );
    addTearDown(service.close);
    final stats = await service.fetch();
    expect(stats.online, isNull);
    expect(stats.members, isNull);
  });
}
