import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_shared/vca_shared.dart';
import 'package:vca_tasks/src/domain/entities/equity_counter.dart';
import 'package:vca_tasks/src/domain/usecases/get_equity_counter.dart';
import 'package:vca_tasks/src/presentation/equity_page.dart';

final _nbsp = String.fromCharCode(0xa0);

/// Les espaces d'une durée ou d'un montant sont insécables : « 4 h 30 » ne se coupe pas.
String _n(String s) =>
    s.replaceAll(' h', '${_nbsp}h').replaceAll('h 30', 'h${_nbsp}30').replaceAll(' €', '$_nbsp€');

final _counter = EquityCounter(
  const [
    EquityShare(profileId: 'profil-kate', displayName: 'Kate', minutes: 90, paidCents: 14000),
    EquityShare(profileId: 'moi', displayName: 'Antoine', minutes: 180, paidCents: 18050),
    EquityShare(profileId: 'profil-leo'),
  ],
  monthlyMinutes: [0, 0, 0, 0, 0, 0, 180, 0, 0, 0, 0, 90],
  monthlyCents: [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 32050],
);

Widget _app(GetEquityCounter get, {ThemeData? theme, DateTime Function()? now}) => MaterialApp(
  theme: theme,
  home: Scaffold(
    body: EquityPage(
      careRecipientId: 'proche-1',
      getEquityCounter: get,
      currentUserId: () => 'moi',
      now: now ?? () => DateTime(2026, 12, 6, 10),
    ),
  ),
);

List<Color> _segments(WidgetTester tester) => [
  for (final b in tester.widgetList<ColoredBox>(find.byKey(const ValueKey('jauge-segment'))))
    b.color,
];

void main() {
  testWidgets("montre le temps donné et l'argent avancé du mois, tout le cercle", (tester) async {
    (String, EquityPeriod?)? asked;
    await tester.pumpWidget(
      _app((id, {period}) async {
        asked = (id, period);
        return Result.ok(_counter);
      }),
    );
    await tester.pumpAndSettle();

    expect(asked, ('proche-1', EquityPeriod.month(DateTime(2026, 12))));
    expect(find.text('Ce mois-ci'), findsOneWidget);
    expect(find.text('Temps donné'), findsOneWidget);
    expect(find.text(_n('4 h 30')), findsOneWidget);
    expect(find.text(_n('Les plus présents : Toi 3 h, Kate 1 h 30.')), findsOneWidget);
    expect(find.text('Argent avancé'), findsOneWidget);
    expect(find.text(_n('320,50 €')), findsOneWidget);
    expect(find.text(_n('Les plus gros montants : Toi 180,50 €, Kate 140 €.')), findsOneWidget);
    expect(find.textContaining('sans heure de fin'), findsNothing);
  });

  testWidgets("chaque membre garde la couleur de son rang dans le cercle, pastille comprise", (
    tester,
  ) async {
    final theme = buildSimoneTheme();
    final couleurs = theme.extension<SimoneCouleurs>()!;
    await tester.pumpWidget(_app((_, {period}) async => Result.ok(_counter), theme: theme));
    await tester.pumpAndSettle();

    // Kate arrive 1re dans le cercle, Antoine 2e ; Léo, à zéro, n'a pas de segment.
    final kate = couleurs.aidant(1), antoine = couleurs.aidant(2);
    expect(_segments(tester), [kate, antoine, kate, antoine]);
    expect(tester.getSize(find.byKey(const ValueKey('jauge-segment')).first).height, 26);
    final pastille = find.descendant(
      of: find.widgetWithText(FilterChip, 'Kate'),
      matching: find.byKey(const ValueKey('pastille')),
    );
    expect(((tester.widget<Container>(pastille).decoration!) as BoxDecoration).color, kate);
  });

  testWidgets("choisir un prénom montre sa part et éteint celle des autres", (tester) async {
    final theme = buildSimoneTheme();
    final couleurs = theme.extension<SimoneCouleurs>()!;
    await tester.pumpWidget(_app((_, {period}) async => Result.ok(_counter), theme: theme));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilterChip, 'Kate'));
    await tester.pumpAndSettle();

    expect(find.text(_n('Kate : 1 h 30')), findsOneWidget);
    expect(find.text(_n('33 % du temps du cercle, sur 4 h 30.')), findsOneWidget);
    expect(find.text(_n('Kate : 140 €')), findsOneWidget);
    expect(find.text(_n('44 % des dépenses, sur 320,50 €.')), findsOneWidget);
    final (on, off) = (couleurs.aidant(1), couleurs.aidantEteint);
    expect(_segments(tester), [on, off, on, off]);

    await tester.tap(find.widgetWithText(FilterChip, 'Tout le cercle'));
    await tester.pumpAndSettle();
    expect(find.text(_n('4 h 30')), findsOneWidget);
  });

  testWidgets("des tâches faites sans heure de fin ne passent pas pour « rien »", (tester) async {
    await tester.pumpWidget(
      _app(
        (_, {period}) async => const Result.ok(
          EquityCounter([
            EquityShare(profileId: 'moi', displayName: 'Antoine', doneTasks: 1),
          ], withoutDuration: 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Rien encore'), findsNothing);
    expect(find.text('2 tâches faites sans heure de fin : comptées sans durée.'), findsOneWidget);
  });

  testWidgets("« Sur 1 an » montre l'année, mois par mois", (tester) async {
    final periods = <EquityPeriod?>[];
    await tester.pumpWidget(
      _app((_, {period}) async {
        periods.add(period);
        return Result.ok(
          EquityCounter(
            _counter.shares,
            withoutDuration: 1,
            monthlyMinutes: _counter.monthlyMinutes,
            monthlyCents: _counter.monthlyCents,
          ),
        );
      }),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sur 1 an'));
    await tester.pumpAndSettle();

    expect(periods.last, EquityPeriod.year(DateTime(2026)));
    expect(find.text(_n('En 2026 : 4 h 30 et 320,50 €')), findsOneWidget);
    expect(find.text('1 tâche faite sans heure de fin : comptée sans durée.'), findsOneWidget);
    expect(find.text('Heures par mois'), findsOneWidget);
    expect(find.text(_n('Mois le plus chargé : juillet (3 h).')), findsOneWidget);
    expect(find.text('Euros par mois'), findsOneWidget);
    expect(find.text(_n('Mois le plus cher : décembre (320,50 €).')), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('Heures par mois, 2026 : janvier 0${_nbsp}h')),
      findsOneWidget,
    );
  });

  testWidgets("dit quand rien n'est encore fait ni payé", (tester) async {
    await tester.pumpWidget(
      _app(
        (_, {period}) async =>
            const Result.ok(EquityCounter([EquityShare(profileId: 'moi', displayName: 'Antoine')])),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        "Rien encore sur cette période : le temps donné et l'argent avancé "
        "s'afficheront ici.",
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
      _app((_, {period}) async => fail ? const Result.err(error) : Result.ok(_counter)),
    );
    await tester.pumpAndSettle();

    final message = find.text(error.message);
    expect(message, findsOneWidget);
    expect(
      tester
          .widget<Semantics>(find.ancestor(of: message, matching: find.byType(Semantics)).first)
          .properties
          .liveRegion,
      isTrue,
    );

    fail = false;
    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(find.text(_n('4 h 30')), findsOneWidget);
  });

  testWidgets('une réponse arrivée après le passage au mois suivant s\'affiche', (tester) async {
    var now = DateTime(2026, 12, 31, 23, 59);
    final gate = Completer<Result<EquityCounter?>>();
    await tester.pumpWidget(_app((_, {period}) => gate.future, now: () => now));
    now = DateTime(2027);
    gate.complete(Result.ok(_counter));
    await tester.pumpAndSettle();

    expect(find.text(_n('4 h 30')), findsOneWidget);
  });

  testWidgets('montre un indicateur pendant le chargement', (tester) async {
    final gate = Completer<Result<EquityCounter?>>();
    await tester.pumpWidget(_app((_, {period}) => gate.future));
    await tester.pump();

    expect(find.bySemanticsLabel("Chargement du compteur d'équité"), findsOneWidget);
    gate.complete(const Result.ok(EquityCounter([])));
    await tester.pumpAndSettle();
  });

  for (final mode in [SimoneThemeMode.clair, SimoneThemeMode.sombre]) {
    testWidgets("respecte les règles d'accessibilité de Flutter, en ${mode.name}", (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app((_, {period}) async => Result.ok(_counter), theme: buildSimoneTheme(mode: mode)),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Kate'));
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await tester.tap(find.text('Sur 1 an'));
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    });
  }
}
