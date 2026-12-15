import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:topsheet/screens/settings/discord_server_card.dart';
import 'package:topsheet/services/discord_server_service.dart';

void main() {
  testWidgets('shows the server name and both counts on a narrow screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 220,
              child: DiscordServerCard(
                stats: DiscordServerStats(
                  name: 'TheKami',
                  members: 122,
                  online: 9,
                ),
                onJoin: _noop,
              ),
            ),
          ),
        ),
      ),
    );
    expect(find.text('TheKami'), findsOneWidget);
    expect(find.byType(Card), findsOneWidget);
    expect(find.text('122 members', findRichText: true), findsOneWidget);
    expect(find.text('9 online', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('join remains enabled when live stats are unavailable', (
    tester,
  ) async {
    var joined = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DiscordServerCard(
            stats: const DiscordServerStats(),
            onJoin: () => joined = true,
          ),
        ),
      ),
    );
    expect(find.text('Live stats unavailable'), findsOneWidget);
    final joinIcon = find.descendant(
      of: find.byWidgetPredicate((widget) => widget is FilledButton),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is FaIcon && widget.icon == FontAwesomeIcons.discord.data,
      ),
    );
    expect(joinIcon, findsOneWidget);
    await tester.tap(find.text('Join Server'));
    expect(joined, isTrue);
  });
}

void _noop() {}
