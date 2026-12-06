import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_auth/vca_auth.dart';
import 'package:vca_mobile/app.dart';
import 'package:vca_mobile/app_logo.dart';
import 'package:vca_shared/vca_shared.dart';

class _NobodySignedIn implements AuthRepository {
  @override
  Future<Result<Profile?>> currentProfile() async => const Result.ok(null);

  @override
  Stream<void> get passwordRecoveryStarted => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  testWidgets('la connexion montre le nom et le logo au-dessus des champs', (
    tester,
  ) async {
    final auth = AuthController(AuthUseCases.fromRepository(_NobodySignedIn()));
    await auth.init();
    await tester.pumpWidget(App(auth: auth));
    await tester.pumpAndSettle();

    expect(find.text('Simone Famille'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byType(AppLogo)).dy,
      lessThan(tester.getTopLeft(find.widgetWithText(TextField, 'E-mail')).dy),
    );
    // Le logo ne repousse pas « Mot de passe oublié ? » hors d'un écran de 600 px.
    expect(tester.getBottomLeft(find.text('Mot de passe oublié ?')).dy, lessThan(600));
  });
}
