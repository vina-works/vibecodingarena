import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_shared/vca_shared.dart';

class _LoggedOut implements AuthRepository {
  @override
  Future<Result<Profile?>> currentProfile() async => const Result.ok(null);

  @override
  Stream<void> get passwordRecoveryStarted => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _logo = Key('logo');

void main() {
  testWidgets('connexion et inscription : nom et logo au-dessus des champs', (
    tester,
  ) async {
    final c = AuthController(AuthUseCases.fromRepository(_LoggedOut()));
    await c.init();
    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(
          controller: c,
          brand: const AuthBrand(
            name: 'Simone Famille',
            logo: SizedBox(key: _logo, width: 96, height: 96),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    void expectAbove(String field) {
      final logoY = tester.getTopLeft(find.byKey(_logo)).dy;
      final nameY = tester.getTopLeft(find.text('Simone Famille')).dy;
      final fieldY = tester.getTopLeft(find.widgetWithText(TextField, field)).dy;
      expect(logoY, lessThan(nameY));
      expect(nameY, lessThan(fieldY));
    }

    expectAbove('E-mail');
    expect(tester.getBottomLeft(find.text('Se connecter')).dy, lessThan(600));
    await tester.tap(find.text("Pas encore de compte ? S'inscrire"));
    await tester.pumpAndSettle();
    expectAbove('Pseudo');
  });

  testWidgets('sans marque, rien de plus à l\'écran', (tester) async {
    final c = AuthController(AuthUseCases.fromRepository(_LoggedOut()));
    await c.init();
    await tester.pumpWidget(MaterialApp(home: AuthGate(controller: c)));
    await tester.pumpAndSettle();

    expect(find.byKey(_logo), findsNothing);
  });
}
