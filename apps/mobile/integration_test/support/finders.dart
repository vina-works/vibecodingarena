// Attendre et viser un élément dans les scénarios e2e.
//
// Jamais `pumpAndSettle` : les indicateurs de chargement tournent sans fin, il
// n'en sortirait qu'à son propre délai, avec une erreur qui ne dit pas ce qu'on
// attendait. On boucle sur `pump` avec un délai maximum et un message clair.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dsm/vca_dsm.dart';

/// Délai par défaut d'une attente : large, le backend est distant.
const defaultTimeout = Duration(seconds: 15);

const _step = Duration(milliseconds: 100);

/// Pompe jusqu'à ce que [finder] trouve au moins un élément, ou échoue après [timeout].
Future<void> pumpUntilFound(WidgetTester tester, Finder finder, {Duration timeout = defaultTimeout}) =>
    _pumpUntil(tester, () => finder.evaluate().isNotEmpty, timeout, 'apparaître', finder);

/// Pompe jusqu'à ce que [finder] ne trouve plus rien, ou échoue après [timeout].
Future<void> pumpUntilGone(WidgetTester tester, Finder finder, {Duration timeout = defaultTimeout}) =>
    _pumpUntil(tester, () => finder.evaluate().isEmpty, timeout, 'disparaître', finder);

/// Le temps compte de deux façons : en test de widget, `pump` avance une horloge
/// simulée et le chronomètre ne bouge presque pas ; dans un vrai navigateur, une
/// image ou une requête lente peut retarder une frame au-delà du pas. La boucle
/// s'arrête au premier des deux.
Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() done,
  Duration timeout,
  String verb,
  Finder finder,
) async {
  final watch = Stopwatch()..start();
  var pumped = Duration.zero;
  while (!done()) {
    if (pumped >= timeout || watch.elapsed >= timeout) {
      fail('Attendu de voir $verb en ${_seconds(timeout)} : ${finder.describeMatch(Plurality.many)}.');
    }
    await tester.pump(_step);
    pumped += _step;
  }
}

String _seconds(Duration d) =>
    d.inMilliseconds % 1000 == 0 ? '${d.inSeconds} s' : '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';

/// Touche l'onglet [label] de la barre de navigation du bas. « Planning » est
/// aussi un segment du planning : un `find.text` seul toucherait le mauvais.
Future<void> tapNav(WidgetTester tester, String label) async {
  final target = find.descendant(of: find.byType(SimoneBarre), matching: find.text(label));
  expect(target, findsOneWidget, reason: "L'onglet « $label » doit être dans la barre de navigation.");
  await tester.tap(target);
  await tester.pump();
}

/// Fait défiler jusqu'à rendre [finder] visible. Par défaut, la première liste
/// verticale de l'écran ; [scrollable] en vise une autre.
Future<void> scrollTo(WidgetTester tester, Finder finder, {Finder? scrollable, double delta = 200}) async {
  final list = scrollable ??
      find
          .byWidgetPredicate(
            (w) => w is Scrollable && axisDirectionToAxis(w.axisDirection) == Axis.vertical,
            description: 'liste verticale',
          )
          .first;
  await tester.scrollUntilVisible(finder, delta, scrollable: list);
  await tester.pump();
}

/// [matching] dans le dialogue ouvert (AlertDialog, sélecteur de date...).
Finder inDialog(Finder matching) => find.descendant(of: find.byType(Dialog), matching: matching);

/// [matching] dans la carte qui contient le texte [title] (une activité, une tâche...).
Finder inCardOf(String title, Finder matching) => find.descendant(
      of: find.ancestor(of: find.text(title), matching: find.byType(Card)).first,
      matching: matching,
    );

/// [matching] dans la section dont le titre est [title] : la `Column` la plus
/// proche qui contient ce titre, comme les sections de la fiche d'un proche
/// (« La ville de... », « Le cercle de... »). Un titre posé directement dans une
/// liste, sans `Column` autour, n'a pas de section à lui : vise alors une carte
/// avec [inCardOf].
Finder inSection(String title, Finder matching) => find.descendant(
      of: find.ancestor(of: find.text(title), matching: find.byType(Column)).first,
      matching: matching,
    );
