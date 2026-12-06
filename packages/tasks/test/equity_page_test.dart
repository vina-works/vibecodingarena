import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/equity_counter.dart';
import 'package:vca_tasks/src/domain/usecases/get_equity_counter.dart';
import 'package:vca_tasks/src/presentation/equity_page.dart';

final _nbsp = String.fromCharCode(0xa0);

const _counter = EquityCounter([
  EquityShare(
    profileId: 'profil-kate',
    displayName: 'Kate',
    doneTasks: 1,
    paidCents: 14000,
  ),
  EquityShare(
    profileId: 'moi',
    displayName: 'Antoine',
    doneTasks: 3,
    paidCents: 18050,
  ),
  EquityShare(profileId: 'profil-leo'),
]);

Widget _app(GetEquityCounter get, {ThemeData? theme}) => MaterialApp(
  theme: theme,
  home: Scaffold(
    body: EquityPage(
      careRecipientId: 'proche-1',
      getEquityCounter: get,
      currentUserId: () => 'moi',
    ),
  ),
);

void main() {
  testWidgets('montre le temps donné et l\'argent avancé de tout le cercle', (
    tester,
  ) async {
    String? asked;
    await tester.pumpWidget(
      _app((id) async {
        asked = id;
        return const Result.ok(_counter);
      }),
    );
    await tester.pumpAndSettle();

    expect(asked, 'proche-1');
    expect(find.text('Équité du cercle'), findsOneWidget);
    expect(find.text('Tâches faites'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Argent avancé'), findsOneWidget);
    expect(find.text('320,50$_nbsp€'), findsOneWidget);
  });

  testWidgets(
    'liste chaque membre, le plus présent en premier, « Toi » pour soi',
    (tester) async {
      await tester.pumpWidget(_app((_) async => const Result.ok(_counter)));
      await tester.pumpAndSettle();

      expect(find.text('Toi : 3'), findsOneWidget);
      expect(find.text('Kate : 1'), findsOneWidget);
      expect(find.text('Un membre du cercle : 0'), findsOneWidget);
      expect(find.text('Toi : 180,50$_nbsp€'), findsOneWidget);
      expect(find.text('Kate : 140,00$_nbsp€'), findsOneWidget);
      final done = [
        for (final t in tester.widgetList<Text>(
          find.textContaining(RegExp(r' : \d+$')),
        ))
          t.data,
      ];
      expect(done, ['Toi : 3', 'Kate : 1', 'Un membre du cercle : 0']);
    },
  );

  testWidgets('chaque membre garde sa couleur d\'aidant dans les deux jauges', (
    tester,
  ) async {
    final theme = buildSimoneTheme();
    await tester.pumpWidget(
      _app((_) async => const Result.ok(_counter), theme: theme),
    );
    await tester.pumpAndSettle();

    final couleurs = theme.extension<SimoneCouleurs>()!;
    final segments = tester
        .widgetList<ColoredBox>(find.byKey(const ValueKey('jauge-segment')))
        .map((b) => b.color)
        .toList();
    // Kate est 1re (rang par nom dans le cercle), Antoine 2e ; Léo, à zéro, n'a pas de segment.
    expect(segments, [
      couleurs.aidant(2), couleurs.aidant(1), // tâches : Antoine 3, Kate 1
      couleurs.aidant(2),
      couleurs.aidant(1), // argent : Antoine 180,50, Kate 140
    ]);
  });

  testWidgets('dit quand rien n\'est encore fait ni payé', (tester) async {
    await tester.pumpWidget(
      _app(
        (_) async => const Result.ok(
          EquityCounter([
            EquityShare(profileId: 'moi', displayName: 'Antoine'),
          ]),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        "Rien encore : les tâches faites et les dépenses payées s'afficheront ici.",
      ),
      findsOneWidget,
    );
  });

  testWidgets('une erreur se lit et se réessaie', (tester) async {
    const error = AppError(
      AppErrorCode.unexpected,
      "Les membres du cercle n'ont pas pu se charger.",
    );
    var fail = true;
    await tester.pumpWidget(
      _app(
        (_) async => fail ? const Result.err(error) : const Result.ok(_counter),
      ),
    );
    await tester.pumpAndSettle();

    final message = find.text(error.message);
    expect(message, findsOneWidget);
    expect(
      tester
          .widget<Semantics>(
            find.ancestor(of: message, matching: find.byType(Semantics)).first,
          )
          .properties
          .liveRegion,
      isTrue,
    );

    fail = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text('Toi : 3'), findsOneWidget);
  });

  testWidgets('montre un indicateur pendant le chargement', (tester) async {
    final gate = Completer<Result<EquityCounter?>>();
    await tester.pumpWidget(_app((_) => gate.future));
    await tester.pump();

    expect(
      find.bySemanticsLabel("Chargement du compteur d'équité"),
      findsOneWidget,
    );
    gate.complete(const Result.ok(EquityCounter([])));
    await tester.pumpAndSettle();
  });

  testWidgets('hors connexion, invite à se reconnecter', (tester) async {
    await tester.pumpWidget(_app((_) async => const Result.ok(null)));
    await tester.pumpAndSettle();

    expect(
      find.text("Reconnecte-toi pour voir le compteur d'équité."),
      findsOneWidget,
    );
  });

  testWidgets('respecte les règles d\'accessibilité de Flutter', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _app((_) async => const Result.ok(_counter), theme: buildSimoneTheme()),
    );
    await tester.pumpAndSettle();

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
