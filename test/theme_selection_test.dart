import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:topsheet/core/app_themes.dart';
import 'package:topsheet/core/theme_reveal.dart';
import 'package:topsheet/main.dart' show applyThemeMode, themeModeNotifier;
import 'package:topsheet/screens/themes/theme_swatch_grid.dart';

PaletteColors _colors(Color accent) => PaletteColors(
  bg: Colors.black,
  surface: Colors.black,
  surface2: Colors.black,
  border: Colors.white24,
  text: Colors.white,
  text2: Colors.white70,
  accent: accent,
  accent2: accent,
  success: Colors.green,
  error: Colors.red,
);

final _entries = [
  ThemeEntry('first', 'First', _colors(Colors.red), const [
    Colors.red,
    Colors.orange,
    Colors.yellow,
  ]),
  ThemeEntry('second', 'Second', _colors(Colors.blue), const [
    Colors.blue,
    Colors.cyan,
    Colors.green,
  ]),
];

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    themePaletteNotifier.value = 'first';
    themeModeNotifier.value = ThemeMode.system;
  });

  test('colour selection updates the notifier synchronously', () async {
    final pending = applyThemePalette('second');

    // The indicator listens to this notifier, so it is already final before
    // the SharedPreferences write completes.
    expect(themePaletteNotifier.value, 'second');

    await pending;
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('themePalette'), 'second');
  });

  test('rapid colour selection keeps the last colour', () async {
    final first = applyThemePalette('second');
    final second = applyThemePalette('first');
    final third = applyThemePalette('second');

    expect(themePaletteNotifier.value, 'second');
    await Future.wait([first, second, third]);
    expect(themePaletteNotifier.value, 'second');

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('themePalette'), 'second');
  });

  testWidgets('selected indicator moves immediately on tap', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<String>(
            valueListenable: themePaletteNotifier,
            builder: (context, current, _) =>
                ThemeGrid(entries: _entries, current: current),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('theme-check-first')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-check-second')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('theme-swatch-second')));

    // No pump needed: the notifier, which drives the indicator, is updated
    // during the tap callback.
    expect(themePaletteNotifier.value, 'second');

    await tester.pump();
    expect(find.byKey(const ValueKey('theme-check-second')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-check-first')), findsNothing);
  });

  testWidgets('selection is painted before the circular reveal starts', (
    tester,
  ) async {
    String? paletteWhenCheckmarkBuilds;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => ThemeRevealHost(child: child!),
        home: Scaffold(
          body: ValueListenableBuilder<String>(
            valueListenable: themePaletteNotifier,
            builder: (context, current, _) =>
                ThemeGrid(entries: _entries, current: current),
          ),
        ),
      ),
    );

    final secondSwatch = find.byKey(const ValueKey('theme-swatch-second'));
    final secondCheck = find.byKey(const ValueKey('theme-check-second'));
    await tester.tap(secondSwatch);
    expect(themePaletteNotifier.value, 'first');

    // Inspect the first rendered frame, before the reveal installs its overlay.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (secondCheck.evaluate().isNotEmpty) {
        paletteWhenCheckmarkBuilds = themePaletteNotifier.value;
      }
    });
    await tester.pump();
    expect(paletteWhenCheckmarkBuilds, 'first');
    expect(secondCheck, findsOneWidget);
    expect(find.byKey(const ValueKey('theme-check-first')), findsNothing);

    await tester.pumpAndSettle();
    expect(themePaletteNotifier.value, 'second');
    expect(secondCheck, findsOneWidget);
  });

  testWidgets('rapid taps end with the last selected indicator', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<String>(
            valueListenable: themePaletteNotifier,
            builder: (context, current, _) =>
                ThemeGrid(entries: _entries, current: current),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('theme-swatch-second')));
    await tester.tap(find.byKey(const ValueKey('theme-swatch-first')));
    await tester.tap(find.byKey(const ValueKey('theme-swatch-second')));
    await tester.pump();

    expect(themePaletteNotifier.value, 'second');
    expect(find.byKey(const ValueKey('theme-check-second')), findsOneWidget);
    expect(find.byKey(const ValueKey('theme-check-first')), findsNothing);
  });

  test('dark, light and system modes still apply immediately', () async {
    var pending = applyThemeMode('dark');
    expect(themeModeNotifier.value, ThemeMode.dark);
    await pending;

    pending = applyThemeMode('light');
    expect(themeModeNotifier.value, ThemeMode.light);
    await pending;

    pending = applyThemeMode('system');
    expect(themeModeNotifier.value, ThemeMode.system);
    await pending;

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('themeMode'), 'system');
  });
}
