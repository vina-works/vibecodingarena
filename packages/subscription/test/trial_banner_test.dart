import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_subscription/src/presentation/trial_banner.dart';

Future<void> _show(WidgetTester tester, Widget child) => tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));

void main() {
  test("dit le nombre de jours d'essai, au pluriel", () {
    expect(trialBannerText(5), "Il te reste 5 jours d'essai");
    expect(trialBannerText(14), "Il te reste 14 jours d'essai");
  });

  test('dit « 1 jour » au singulier', () {
    expect(trialBannerText(1), "Il te reste 1 jour d'essai");
  });

  testWidgets('le bandeau affiche la phrase', (tester) async {
    await _show(tester, const TrialBanner(daysLeft: 4));
    expect(find.text("Il te reste 4 jours d'essai"), findsOneWidget);
  });
}
