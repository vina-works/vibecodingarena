// Contrôles transverses d'un écran e2e : les textes en français suivent les règles
// d'AGENTS.md, et les zones tactiles sont nommées et assez grandes.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Les caractères bannis du texte visible (AGENTS.md, « Langue et style »).
/// Écrits en échappements : la règle s'applique aussi à ce fichier.
const _emDash = '\u2014';
const _middleDot = '\u00B7';

/// `Extended_Pictographic` et non `Emoji` : la propriété `Emoji` couvre aussi les
/// chiffres, `#` et `*`, qui ont une variante emoji. Le lint `valid_regexps` ignore
/// `unicode: true` et rejette `\p{...}` à tort ; les tests prouvent que l'expression marche.
// ignore: valid_regexps
final _emoji = RegExp(r'\p{Extended_Pictographic}', unicode: true);

/// Les textes fautifs de [texts], chacun avec la raison. Le tiret court reste permis.
List<String> frenchTextIssues(Iterable<String> texts) => [
      for (final text in texts)
        if (text.contains(_emDash))
          '« $text » contient un tiret cadratin'
        else if (text.contains(_middleDot))
          '« $text » contient un point médian'
        else if (_emoji.hasMatch(text))
          '« $text » contient un emoji',
    ];

/// Échoue si un `Text` affiché contient un tiret cadratin, un point médian ou un emoji.
/// Seuls les `Text` comptent : une `Icon` dessine son glyphe par un `RichText`.
void expectCleanFrenchText(WidgetTester tester) {
  final texts = [
    for (final widget in tester.widgetList<Text>(find.byType(Text)))
      widget.data ?? widget.textSpan?.toPlainText() ?? '',
  ];
  final issues = frenchTextIssues(texts);
  if (issues.isNotEmpty) fail('Texte affiché hors des règles :\n${issues.join('\n')}');
}

/// Vérifie que chaque zone tactile a un nom lu par le lecteur d'écran et mesure au
/// moins 48 x 48 : `labeledTapTargetGuideline` et `androidTapTargetGuideline`.
Future<void> expectA11yGuidelines(WidgetTester tester) async {
  final handle = tester.ensureSemantics();
  try {
    await tester.pump();
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  } finally {
    handle.dispose();
  }
}
