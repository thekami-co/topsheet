import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:topsheet/main.dart';

void main() {
  testWidgets('Startup opens the empty library', (tester) async {
    SharedPreferences.setMockInitialValues({'onboardingComplete': true});
    await tester.pumpWidget(const TopsheetApp());
    await tester.pumpAndSettle();

    expect(find.text('Topsheet'), findsWidgets);
    expect(find.text('No topsheets yet'), findsOneWidget);
    expect(find.text('Tap Create to make your first one'), findsOneWidget);
  });
}
