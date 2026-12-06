import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_circle/src/domain/entities/care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/create_care_recipient.dart';
import 'package:vca_circle/src/domain/usecases/list_circle_members.dart';
import 'package:vca_circle/src/domain/usecases/list_my_care_recipients.dart';
import 'package:vca_circle/src/domain/usecases/update_care_recipient_interests.dart';
import 'package:vca_circle/src/presentation/circle_page.dart';
import 'package:vca_shared/vca_shared.dart';

import 'fake_care_recipient_repository.dart';

const _simone = CareRecipient(id: 'proche-1', fullName: 'Simone', interests: ['Jeux']);
const _marcel = CareRecipient(id: 'proche-2', fullName: 'Marcel', interests: ['Musique']);

final _draft = find.widgetWithText(TextField, "Centre d'intérêt à ajouter");
final _save = find.text("Enregistrer les centres d'intérêt");

Widget _app(FakeCareRecipientRepository repo) => MaterialApp(
      home: Scaffold(
        body: CirclePage(
          onCareRecipientSelected: (_) {},
          listMyCareRecipients: makeListMyCareRecipients(repository: repo),
          createCareRecipient: makeCreateCareRecipient(repository: repo),
          listCircleMembers: makeListCircleMembers(repository: repo),
          updateCareRecipientInterests: makeUpdateCareRecipientInterests(repository: repo),
        ),
      ),
    );

Future<void> _add(WidgetTester tester, Finder field, String text) async {
  await tester.enterText(field, text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

void main() {
  group('à la création', () {
    testWidgets('ajoute, retire puis enregistre les centres d\'intérêt avec le proche', (tester) async {
      final repo = FakeCareRecipientRepository();
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FloatingActionButton, 'Ajouter un proche'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Nom de ton proche'), 'Simone');
      await _add(tester, _draft, ' Jeux ');
      await _add(tester, _draft, 'Théâtre');
      await tester.tap(find.byTooltip('Retirer Théâtre'));
      await tester.pumpAndSettle();
      // Tapé sans « Ajouter » : il part quand même avec le proche.
      await tester.enterText(_draft, 'Musique');
      await tester.tap(find.text('Créer le cercle'));
      await tester.pumpAndSettle();

      expect(repo.lastInterests, ['Jeux', 'Musique']);
      // Le formulaire se vide : seule la fiche du proche créé, choisi, les montre.
      expect(find.widgetWithText(InputChip, 'Jeux'), findsOneWidget);
      expect(find.text("Les centres d'intérêt de Simone"), findsOneWidget);
      expect(tester.widget<TextField>(_draft.last).controller!.text, isEmpty);
    });

    testWidgets('refuse un doublon avec un message, sans créer le proche', (tester) async {
      final repo = FakeCareRecipientRepository();
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FloatingActionButton, 'Ajouter un proche'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'Nom de ton proche'), 'Simone');
      await _add(tester, _draft, 'Jeux');
      await _add(tester, _draft, 'JEUX');
      expect(find.text('« JEUX » est déjà dans la liste.'), findsOneWidget);

      await tester.tap(find.text('Créer le cercle'));
      await tester.pumpAndSettle();

      expect(find.text('« JEUX » est déjà dans la liste.'), findsOneWidget);
      expect(repo.createCalls, 0);
    });

    testWidgets('retirer une étiquette efface le message d\'erreur', (tester) async {
      await tester.pumpWidget(_app(FakeCareRecipientRepository()));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FloatingActionButton, 'Ajouter un proche'));
      await tester.pumpAndSettle();

      await _add(tester, _draft, 'Jeux');
      await _add(tester, _draft, 'JEUX');
      expect(find.text('« JEUX » est déjà dans la liste.'), findsOneWidget);

      await tester.tap(find.byTooltip('Retirer Jeux'));
      await tester.pumpAndSettle();

      expect(find.text('« JEUX » est déjà dans la liste.'), findsNothing);
    });

    testWidgets('refuse un texte vide ou trop long avec un message', (tester) async {
      await tester.pumpWidget(_app(FakeCareRecipientRepository()));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FloatingActionButton, 'Ajouter un proche'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ajouter'));
      await tester.pumpAndSettle();
      expect(find.text("Écris un centre d'intérêt."), findsOneWidget);

      await _add(tester, _draft, 'a' * 61);
      expect(find.text("Un centre d'intérêt fait 60 caractères au plus."), findsOneWidget);
      expect(find.byType(InputChip), findsNothing);
    });
  });

  group('sur la fiche du proche choisi', () {
    testWidgets('modifie et enregistre, et la fiche suivante repart de ses propres centres d\'intérêt', (tester) async {
      final repo = FakeCareRecipientRepository(careRecipients: [_simone, _marcel]);
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simone'));
      await tester.pumpAndSettle();
      expect(find.text("Les centres d'intérêt de Simone"), findsOneWidget);
      final sectionDraft = _draft.first;
      await _add(tester, sectionDraft, 'Cuisine');
      await tester.tap(find.byTooltip('Retirer Jeux'));
      await tester.pumpAndSettle();
      await tester.tap(_save);
      await tester.pumpAndSettle();

      expect(repo.lastUpdateCareRecipientId, 'proche-1');
      expect(repo.lastInterests, ['Cuisine']);
      expect(find.text("Centres d'intérêt enregistrés."), findsOneWidget);
      expect(repo.careRecipients.first.interests, ['Cuisine']);

      await tester.tap(find.text('Marcel'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(InputChip, 'Musique'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Cuisine'), findsNothing);
    });

    testWidgets('tout retirer efface les centres d\'intérêt', (tester) async {
      final repo = FakeCareRecipientRepository(careRecipients: [_simone]);
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simone'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Retirer Jeux'));
      await tester.pumpAndSettle();
      await tester.tap(_save);
      await tester.pumpAndSettle();

      expect(repo.lastInterests, isEmpty);
      expect(find.text("Centres d'intérêt effacés."), findsOneWidget);
    });

    testWidgets('un brouillon en double est refusé à l\'enregistrement, sans appeler la base', (tester) async {
      final repo = FakeCareRecipientRepository(careRecipients: [_simone]);
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simone'));
      await tester.pumpAndSettle();

      await tester.enterText(_draft.first, 'jeux');
      await tester.tap(_save);
      await tester.pumpAndSettle();

      expect(find.text('« jeux » est déjà dans la liste.'), findsOneWidget);
      expect(repo.updateInterestsCalls, 0);
    });

    testWidgets('retirer une étiquette efface le message d\'erreur', (tester) async {
      await tester.pumpWidget(_app(FakeCareRecipientRepository(careRecipients: [_simone])));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simone'));
      await tester.pumpAndSettle();

      await _add(tester, _draft.first, 'jeux');
      expect(find.text('« jeux » est déjà dans la liste.'), findsOneWidget);

      await tester.tap(find.byTooltip('Retirer Jeux'));
      await tester.pumpAndSettle();

      expect(find.text('« jeux » est déjà dans la liste.'), findsNothing);
    });

    testWidgets('le message reste quand le brouillon affiché est toujours refusé', (tester) async {
      const recipient = CareRecipient(id: 'proche-1', fullName: 'Simone', interests: ['Musique', 'Sport']);
      await tester.pumpWidget(_app(FakeCareRecipientRepository(careRecipients: [recipient])));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simone'));
      await tester.pumpAndSettle();

      await _add(tester, _draft.first, 'musique');
      expect(find.text('« musique » est déjà dans la liste.'), findsOneWidget);

      await tester.tap(find.byTooltip('Retirer Sport'));
      await tester.pumpAndSettle();

      expect(find.text('« musique » est déjà dans la liste.'), findsOneWidget);
    });

    testWidgets('le message disparaît quand le brouillon redevient valide', (tester) async {
      const recipient = CareRecipient(id: 'proche-1', fullName: 'Simone', interests: ['Musique', 'Sport']);
      await tester.pumpWidget(_app(FakeCareRecipientRepository(careRecipients: [recipient])));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simone'));
      await tester.pumpAndSettle();

      await _add(tester, _draft.first, 'musique');
      expect(find.text('« musique » est déjà dans la liste.'), findsOneWidget);

      await tester.tap(find.byTooltip('Retirer Musique'));
      await tester.pumpAndSettle();

      expect(find.text('« musique » est déjà dans la liste.'), findsNothing);
    });

    testWidgets('montre l\'erreur du repository et garde la saisie', (tester) async {
      final repo = FakeCareRecipientRepository(
        careRecipients: [_simone],
        updateInterestsError: const AppError(AppErrorCode.forbidden, "Tu n'as pas le droit de faire ça."),
      );
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simone'));
      await tester.pumpAndSettle();

      await _add(tester, _draft.first, 'Cuisine');
      await tester.tap(_save);
      await tester.pumpAndSettle();

      expect(find.text("Tu n'as pas le droit de faire ça."), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'Cuisine'), findsOneWidget);
    });
  });
}
