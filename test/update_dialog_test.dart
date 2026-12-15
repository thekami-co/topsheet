import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:topsheet/screens/update/update_dialog.dart';
import 'package:topsheet/screens/update/update_prompt.dart';
import 'package:topsheet/services/update/update_models.dart';

const _githubUpdate = AvailableUpdate(
  channel: UpdateChannel.github,
  currentVersion: '1.0.1',
  newVersion: '1.0.2',
  notes: 'Bug fixes and improvements.',
  releaseUrl: 'https://github.com/thekami-co/topsheet/releases/tag/v1.0.2',
);

Future<Future<UpdateDialogChoice?>> _open(
  WidgetTester tester,
  AvailableUpdate update,
) async {
  late Future<UpdateDialogChoice?> choice;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => choice = showUpdateDialog(context, update),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return choice;
}

void main() {
  testWidgets('a foreground Play download shows the restart prompt', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      const MaterialApp(
        home: UpdatePrompt(child: Scaffold(body: Text('Library'))),
      ),
    );

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    await messenger.handlePlatformMessage(
      'topsheet/play_update',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('updateDownloaded'),
      ),
      (_) {},
    );
    await tester.pumpAndSettle();
    expect(find.text('Restart'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows versions, notes and both actions', (tester) async {
    await _open(tester, _githubUpdate);

    expect(find.text('New Update Available'), findsOneWidget);
    expect(find.textContaining('Current version'), findsOneWidget);
    expect(find.text('1.0.1'), findsOneWidget);
    expect(find.textContaining('New version'), findsOneWidget);
    expect(find.text('1.0.2'), findsOneWidget);
    expect(find.text("What's new"), findsOneWidget);
    expect(find.text('Bug fixes and improvements.'), findsOneWidget);
    expect(find.text('Ignore'), findsOneWidget);
    expect(find.text('Update Now'), findsOneWidget);
  });

  testWidgets('Update Now returns the update choice', (tester) async {
    final choice = await _open(tester, _githubUpdate);
    await tester.tap(find.text('Update Now'));
    await tester.pumpAndSettle();

    expect(await choice, UpdateDialogChoice.updateNow);
    expect(find.text('New Update Available'), findsNothing);
  });

  testWidgets('Ignore returns the ignore choice', (tester) async {
    final choice = await _open(tester, _githubUpdate);
    await tester.tap(find.text('Ignore'));
    await tester.pumpAndSettle();

    expect(await choice, UpdateDialogChoice.ignore);
  });

  testWidgets('Play update does not fake a version name', (tester) async {
    await _open(
      tester,
      const AvailableUpdate(
        channel: UpdateChannel.playStore,
        currentVersion: '1.0.1',
        newVersion: '',
        newVersionCode: 42,
      ),
    );

    expect(find.textContaining('Current version'), findsOneWidget);
    expect(find.text('Available on Google Play'), findsOneWidget);
    expect(find.text("What's new"), findsNothing);
  });
}
