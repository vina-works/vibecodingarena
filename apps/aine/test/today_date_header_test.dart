import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_aine/today_date_header.dart';
import 'package:vca_dsm/vca_dsm.dart';

Future<void> _pump(
  WidgetTester tester,
  DateTime Function() now, {
  SimoneThemeMode mode = SimoneThemeMode.clair,
}) async {
  tester.view.physicalSize = const Size(375, 667);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildSimoneTheme(taille: SimoneTaille.senior, mode: mode),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [TodayDateHeader(now: now)],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('le jour, le numéro et le mois se lisent séparément', (tester) async {
    await _pump(tester, () => DateTime(2026, 12, 5, 9, 41));

    expect(find.text('Samedi'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('décembre'), findsOneWidget);
  });

  testWidgets('le lecteur d\'écran lit la date en une phrase, comme un titre', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, () => DateTime(2026, 12, 5));

    expect(
      tester.getSemantics(find.byType(TodayDateHeader)),
      matchesSemantics(label: "Aujourd'hui, samedi 5 décembre", isHeader: true),
    );
    semantics.dispose();
  });

  testWidgets('le jour est écrit sur le bandeau vert foncé du thème', (tester) async {
    await _pump(tester, () => DateTime(2026, 12, 5));

    final band = tester.widget<ColoredBox>(
      find.ancestor(of: find.text('Samedi'), matching: find.byType(ColoredBox)).first,
    );
    final scheme = Theme.of(tester.element(find.text('Samedi'))).colorScheme;
    expect(band.color, scheme.primary);
    final weekday = tester.widget<Text>(find.text('Samedi'));
    expect(weekday.style?.color, scheme.onPrimary);
  });

  testWidgets('la date la plus longue tient sur 375 px, sans déborder, en 48 px de haut', (
    tester,
  ) async {
    await _pump(tester, () => DateTime(2026, 9, 30));

    expect(find.text('Mercredi'), findsOneWidget);
    expect(find.text('septembre'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(TodayDateHeader)).height, lessThanOrEqualTo(48));
  });

  testWidgets('en sombre aussi, la date reste lisible sans déborder', (tester) async {
    await _pump(tester, () => DateTime(2026, 12, 5), mode: SimoneThemeMode.sombre);

    final scheme = Theme.of(tester.element(find.text('Samedi'))).colorScheme;
    expect(tester.widget<Text>(find.text('Samedi')).style?.color, scheme.onPrimary);
    expect(tester.takeException(), isNull);
  });

  testWidgets('à minuit, la date passe au jour suivant sans relancer l\'app', (tester) async {
    var now = DateTime(2026, 12, 5, 23, 59, 30);
    await _pump(tester, () => now);
    expect(find.text('Samedi'), findsOneWidget);

    now = DateTime(2026, 12, 6, 0, 0, 1);
    await tester.pump(const Duration(seconds: 31));

    expect(find.text('Dimanche'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);
  });

  testWidgets('texte agrandi à 200 % : la date grandit sans déborder', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _pump(tester, () => DateTime(2026, 9, 30));

    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(TodayDateHeader)).height, greaterThan(48));
  });
}
