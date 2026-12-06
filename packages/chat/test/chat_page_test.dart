import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_chat/vca_chat.dart';
import 'package:vca_shared/vca_shared.dart';

import 'chat_usecases_test.dart' show FakeChatRepository, message;

Future<FakeChatRepository> pump(
  WidgetTester tester, {
  List<CircleMessage> initial = const [],
  AppError? failWith,
}) async {
  final repository = FakeChatRepository(initial)..failWith = failWith;
  await tester.pumpWidget(MaterialApp(
    home: ChatPage(
      careRecipientId: 'rose',
      currentUserId: 'moi',
      useCases: ChatUseCases.fromRepository(repository),
    ),
  ));
  await tester.pumpAndSettle();
  return repository;
}

void main() {
  testWidgets('montre les messages du plus ancien au plus récent', (tester) async {
    await pump(tester, initial: [message('1', 'Premier'), message('2', 'Second')]);

    expect(find.text('Premier'), findsOneWidget);
    expect(find.text('Second'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Premier')).dy,
        lessThan(tester.getTopLeft(find.text('Second')).dy));
    expect(find.text('Paul, 9 h 00'), findsNWidgets(2));
  });

  testWidgets('invite à écrire le premier message quand le fil est vide', (tester) async {
    await pump(tester);

    expect(find.text('Aucun message pour le moment. Écris le premier.'), findsOneWidget);
  });

  testWidgets('envoie un message, le montre dans le fil et vide le champ', (tester) async {
    final repository = await pump(tester);

    await tester.enterText(find.byType(TextField), 'Super. Je prends les courses mardi.');
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();

    expect(repository.sentBodies, ['Super. Je prends les courses mardi.']);
    expect(find.text('Super. Je prends les courses mardi.'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
  });

  testWidgets('un message vide n\'est pas envoyé et l\'erreur est une phrase', (tester) async {
    final repository = await pump(tester, initial: [message('1', 'Premier')]);

    await tester.enterText(find.byType(TextField), '   ');
    await tester.tap(find.byTooltip('Envoyer'));
    await tester.pumpAndSettle();

    expect(repository.sentBodies, isEmpty);
    expect(find.text('Écris un message avant de l\'envoyer.'), findsOneWidget);
  });

  testWidgets('montre l\'erreur de lecture et permet de réessayer', (tester) async {
    final repository = await pump(
      tester,
      failWith: const AppError(AppErrorCode.unexpected, 'Le fil ne répond pas pour le moment.'),
    );
    expect(find.text('Le fil ne répond pas pour le moment.'), findsOneWidget);

    repository.failWith = null;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(find.text('Le fil ne répond pas pour le moment.'), findsNothing);
    expect(find.text('Aucun message pour le moment. Écris le premier.'), findsOneWidget);
  });
}
