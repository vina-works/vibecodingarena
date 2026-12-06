import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_journal/src/domain/entities/elder_journal.dart';
import 'package:vca_journal/src/domain/entities/journal_entry.dart';
import 'package:vca_journal/src/presentation/elder_journal_page.dart';
import 'package:vca_shared/vca_shared.dart';

JournalEntry _entry({
  required String id,
  required String content,
  required DateTime date,
  required DateTime createdAt,
  bool isVisit = false,
}) => JournalEntry(
  id: id,
  careRecipientId: 'cr-1',
  content: content,
  entryDate: date,
  createdAt: createdAt,
  isVisit: isVisit,
);

void main() {
  testWidgets('chargement puis affichage d\'une seule nouvelle', (
    tester,
  ) async {
    final entry = _entry(
      id: 'e1',
      content: 'Éliane a réalisé un très joli bol.',
      date: DateTime(2026, 12, 6),
      createdAt: DateTime.utc(2026, 12, 6, 11, 30),
    );

    Future<Result<ElderJournal>> loader({
      required String careRecipientId,
    }) async => Result.ok(
      ElderJournal(organizationName: 'EHPAD des Tilleuls', entries: [entry]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ElderJournalPage(
          careRecipientId: 'cr-1',
          loadElderJournal: loader,
        ),
      ),
    );

    expect(find.bySemanticsLabel('Chargement des nouvelles'), findsOneWidget);

    await tester.pumpAndSettle();

    expect(find.text('Les nouvelles'), findsOneWidget);
    expect(find.text('EHPAD des Tilleuls'), findsOneWidget);
    expect(find.text('Nouvelle du 6 décembre 2026'), findsOneWidget);
    expect(find.text('Éliane a réalisé un très joli bol.'), findsOneWidget);
    expect(find.text('Publiée le 6 décembre 2026'), findsOneWidget);
    expect(find.text('1 sur 1'), findsOneWidget);
  });

  testWidgets(
    "une visite passée s'intitule « Visite du <jour> », sans date de publication",
    (tester) async {
      final visit = _entry(
        id: 'visite-r1',
        content: 'Visite de Bob, de 15 h à 16 h.',
        date: DateTime(2026, 12, 5),
        createdAt: DateTime(2026, 12, 5, 16),
        isVisit: true,
      );

      Future<Result<ElderJournal>> loader({
        required String careRecipientId,
      }) async =>
          Result.ok(ElderJournal(organizationName: null, entries: [visit]));

      await tester.pumpWidget(
        MaterialApp(
          home: ElderJournalPage(
            careRecipientId: 'cr-1',
            loadElderJournal: loader,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Visite du 5 décembre 2026'), findsOneWidget);
      expect(find.text('Visite de Bob, de 15 h à 16 h.'), findsOneWidget);
      expect(find.textContaining('Nouvelle du'), findsNothing);
      expect(find.textContaining('Publiée le'), findsNothing);
    },
  );

  testWidgets('une nouvelle se présente par sa date : Nouvelle du <jour>', (
    tester,
  ) async {
    final entry = _entry(
      id: 'e1',
      content: 'Promenade au parc ensoleillé.',
      date: DateTime(2026, 12, 5),
      createdAt: DateTime.utc(2026, 12, 5, 14),
    );

    Future<Result<ElderJournal>> loader({
      required String careRecipientId,
    }) async => Result.ok(
      ElderJournal(organizationName: 'EHPAD des Tilleuls', entries: [entry]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ElderJournalPage(
          careRecipientId: 'cr-1',
          loadElderJournal: loader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nouvelle du 5 décembre 2026'), findsOneWidget);
    expect(find.text('Promenade au parc ensoleillé.'), findsOneWidget);
  });

  testWidgets(
    'journal vide affiche la phrase et un bouton Actualiser qui relance',
    (tester) async {
      var calls = 0;
      Future<Result<ElderJournal>> loader({
        required String careRecipientId,
      }) async {
        calls++;
        return const Result.ok(
          ElderJournal(organizationName: 'EHPAD des Tilleuls', entries: []),
        );
      }

      await tester.pumpWidget(
        MaterialApp(
          home: ElderJournalPage(
            careRecipientId: 'cr-1',
            loadElderJournal: loader,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text("Votre établissement n'a pas encore publié de nouvelle."),
        findsOneWidget,
      );
      expect(find.text('EHPAD des Tilleuls'), findsOneWidget);
      expect(find.text('Actualiser'), findsOneWidget);
      expect(calls, 1);

      await tester.tap(find.text('Actualiser'));
      await tester.pumpAndSettle();
      expect(calls, 2);
    },
  );

  testWidgets('journal vide sans établissement affiche une phrase dédiée', (
    tester,
  ) async {
    Future<Result<ElderJournal>> loader({
      required String careRecipientId,
    }) async =>
        const Result.ok(ElderJournal(organizationName: null, entries: []));

    await tester.pumpWidget(
      MaterialApp(
        home: ElderJournalPage(
          careRecipientId: 'cr-1',
          loadElderJournal: loader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text("Aucun établissement n'est relié à votre fiche."),
      findsOneWidget,
    );
    expect(
      find.text("Votre établissement n'a pas encore publié de nouvelle."),
      findsNothing,
    );
  });

  testWidgets('erreur affiche le message et un bouton Réessayer qui relance', (
    tester,
  ) async {
    var calls = 0;
    Future<Result<ElderJournal>> loader({
      required String careRecipientId,
    }) async {
      calls++;
      if (calls == 1) {
        return const Result.err(
          AppError(
            AppErrorCode.unexpected,
            "Les nouvelles n'ont pas pu se charger. Réessayez.",
          ),
        );
      }
      return Result.ok(
        ElderJournal(
          organizationName: 'EHPAD des Tilleuls',
          entries: [
            _entry(
              id: 'e1',
              content: 'Corps',
              date: DateTime(2026, 12, 6),
              createdAt: DateTime.utc(2026, 12, 6, 10),
            ),
          ],
        ),
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        home: ElderJournalPage(
          careRecipientId: 'cr-1',
          loadElderJournal: loader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text("Les nouvelles n'ont pas pu se charger. Réessayez."),
      findsOneWidget,
    );
    expect(find.text('Réessayer'), findsOneWidget);

    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(find.text('Nouvelle du 6 décembre 2026'), findsOneWidget);
    expect(find.text('Corps'), findsOneWidget);
  });

  testWidgets(
    'navigation entre deux nouvelles : Suivante, Précédente, compteur et isolation',
    (tester) async {
      final e1 = _entry(
        id: 'e1',
        content: 'Premier texte très long.',
        date: DateTime(2026, 12, 6),
        createdAt: DateTime.utc(2026, 12, 6, 12),
      );
      final e2 = _entry(
        id: 'e2',
        content: 'Deuxième texte très long.',
        date: DateTime(2026, 12, 5),
        createdAt: DateTime.utc(2026, 12, 5, 12),
      );

      Future<Result<ElderJournal>> loader({
        required String careRecipientId,
      }) async => Result.ok(
        ElderJournal(organizationName: 'EHPAD des Tilleuls', entries: [e1, e2]),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: ElderJournalPage(
            careRecipientId: 'cr-1',
            loadElderJournal: loader,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Première nouvelle affichée
      expect(find.text('Nouvelle du 6 décembre 2026'), findsOneWidget);
      expect(find.text('Premier texte très long.'), findsOneWidget);
      expect(find.text('Deuxième texte très long.'), findsNothing);
      expect(find.text('1 sur 2'), findsOneWidget);

      // Bouton précédente désactivé
      final prevBtnFinder = find.widgetWithText(OutlinedButton, 'Précédente');
      final nextBtnFinder = find.widgetWithText(FilledButton, 'Suivante');
      expect(tester.widget<OutlinedButton>(prevBtnFinder).enabled, isFalse);
      expect(tester.widget<FilledButton>(nextBtnFinder).enabled, isTrue);

      // Clic sur Suivante
      await tester.tap(nextBtnFinder);
      await tester.pumpAndSettle();

      expect(find.text('Nouvelle du 5 décembre 2026'), findsOneWidget);
      expect(find.text('Deuxième texte très long.'), findsOneWidget);
      expect(find.text('Premier texte très long.'), findsNothing);
      expect(find.text('2 sur 2'), findsOneWidget);
      expect(tester.widget<FilledButton>(nextBtnFinder).enabled, isFalse);
      expect(tester.widget<OutlinedButton>(prevBtnFinder).enabled, isTrue);

      // Clic sur Précédente
      await tester.tap(prevBtnFinder);
      await tester.pumpAndSettle();

      expect(find.text('Nouvelle du 6 décembre 2026'), findsOneWidget);
      expect(find.text('1 sur 2'), findsOneWidget);
    },
  );

  testWidgets(
    'le corps reprend le style bodyLarge du thème et les boutons sont hauts (>= 48)',
    (tester) async {
      final entry = _entry(
        id: 'e1',
        content: 'Grand corps de texte pour personne aidée.',
        date: DateTime(2026, 12, 6),
        createdAt: DateTime.utc(2026, 12, 6, 10),
      );

      Future<Result<ElderJournal>> loader({
        required String careRecipientId,
      }) async => Result.ok(
        ElderJournal(organizationName: 'EHPAD des Tilleuls', entries: [entry]),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            textTheme: const TextTheme(bodyLarge: TextStyle(fontSize: 26)),
          ),
          home: ElderJournalPage(
            careRecipientId: 'cr-1',
            loadElderJournal: loader,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final textWidget = tester.widget<Text>(
        find.text('Grand corps de texte pour personne aidée.'),
      );
      expect(textWidget.style?.fontSize, 26);
      expect(textWidget.style?.height, 1.4);

      final prevSize = tester.getSize(
        find.widgetWithText(OutlinedButton, 'Précédente'),
      );
      final nextSize = tester.getSize(
        find.widgetWithText(FilledButton, 'Suivante'),
      );
      expect(prevSize.height, greaterThanOrEqualTo(48));
      expect(nextSize.height, greaterThanOrEqualTo(48));
    },
  );

  testWidgets('lecture seule : aucun champ ni bouton de publication', (
    tester,
  ) async {
    final entry = _entry(
      id: 'e1',
      content: 'Corps',
      date: DateTime(2026, 12, 6),
      createdAt: DateTime.utc(2026, 12, 6, 10),
    );

    Future<Result<ElderJournal>> loader({
      required String careRecipientId,
    }) async => Result.ok(
      ElderJournal(organizationName: 'EHPAD des Tilleuls', entries: [entry]),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ElderJournalPage(
          careRecipientId: 'cr-1',
          loadElderJournal: loader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsNothing);
    expect(find.text('Publier dans le journal'), findsNothing);
    expect(find.byIcon(Icons.send), findsNothing);
  });

  testWidgets('à 320 px et texte agrandi, la page ne déborde pas', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });

    final entries = [
      _entry(
        id: 'e1',
        content:
            'Un corps de texte assez long pour occuper la page et vérifier '
            'que rien ne déborde horizontalement.',
        date: DateTime(2026, 12, 6),
        createdAt: DateTime.utc(2026, 12, 6, 10),
      ),
      _entry(
        id: 'e2',
        content: 'Un autre corps.',
        date: DateTime(2026, 12, 5),
        createdAt: DateTime.utc(2026, 12, 5, 10),
      ),
    ];

    Future<Result<ElderJournal>> loader({
      required String careRecipientId,
    }) async => Result.ok(
      ElderJournal(organizationName: 'EHPAD des Tilleuls', entries: entries),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ElderJournalPage(
          careRecipientId: 'cr-1',
          loadElderJournal: loader,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('1 sur 2'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Suivante'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('2 sur 2'), findsOneWidget);
  });
}
