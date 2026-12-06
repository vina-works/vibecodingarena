import 'package:flutter_test/flutter_test.dart';
import 'package:vca_tasks/src/domain/entities/equity_counter.dart';

void main() {
  test('un mois va du 1er à minuit au 1er du mois suivant, heure locale', () {
    final period = EquityPeriod.month(DateTime(2026, 12, 6, 15));

    expect(period.start, DateTime(2026, 12));
    expect(period.end, DateTime(2027));
    expect(period.isYear, isFalse);
  });

  test("une année va du 1er janvier au 1er janvier suivant", () {
    final period = EquityPeriod.year(DateTime(2026, 7, 14));

    expect(period.start, DateTime(2026));
    expect(period.end, DateTime(2027));
    expect(period.isYear, isTrue);
  });
}
