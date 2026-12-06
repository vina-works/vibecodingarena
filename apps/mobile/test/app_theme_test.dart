import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_mobile/app.dart';
import 'package:vca_shared/vca_shared.dart';

/// Personne n'est connecté : l'app affiche la connexion, ce qui suffit pour
/// lire le thème.
class _NobodySignedIn implements AuthRepository {
  @override
  Future<Result<Profile?>> currentProfile() async => const Result.ok(null);

  @override
  Stream<void> get passwordRecoveryStarted => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<ThemeData> _themeOf(WidgetTester tester, Brightness platform) async {
  tester.platformDispatcher.platformBrightnessTestValue = platform;
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  final auth = AuthController(AuthUseCases.fromRepository(_NobodySignedIn()));
  await auth.init();
  await tester.pumpWidget(App(auth: auth));
  await tester.pumpAndSettle();
  return Theme.of(tester.element(find.byType(Scaffold).first));
}

void main() {
  testWidgets("le calendrier de l'app Famille s'affiche en français", (tester) async {
    await _themeOf(tester, Brightness.light);
    final context = tester.element(find.byType(Scaffold).first);
    final date = DateTime(2026, 12, 10);
    final selected = showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2026),
      lastDate: DateTime(2027),
    );
    await tester.pumpAndSettle();

    expect(find.text('décembre 2026', findRichText: true), findsOneWidget);
    expect(find.text('Annuler'), findsOneWidget);
    final dialog = tester.element(find.byType(DatePickerDialog));
    expect(MaterialLocalizations.of(dialog).firstDayOfWeekIndex, 1);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(await selected, isNull);
  });

  testWidgets('thème Simone famille : couleurs du design system, boutons de 56 px',
      (tester) async {
    final theme = await _themeOf(tester, Brightness.light);

    expect(theme.colorScheme, simoneClair);
    expect(theme.extension<SimoneCouleurs>(), SimoneCouleurs.clair);
    expect(
      theme.filledButtonTheme.style?.minimumSize?.resolve({}),
      Size(0, SimoneTaille.famille.cible),
    );
    expect(theme.textTheme.bodyLarge?.fontSize, SimoneTaille.famille.corps);
  });

  testWidgets('le téléphone en mode sombre donne le thème Simone sombre',
      (tester) async {
    final theme = await _themeOf(tester, Brightness.dark);

    expect(theme.colorScheme, simoneSombre);
    expect(theme.extension<SimoneCouleurs>(), SimoneCouleurs.sombre);
  });
}
