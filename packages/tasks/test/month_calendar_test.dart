import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_tasks/src/domain/entities/task.dart';
import 'package:vca_tasks/src/presentation/month_calendar.dart';

Task _task(TaskStatus status, {String? assignedTo}) => Task(
  id: '$status-$assignedTo',
  careRecipientId: 'proche-1',
  title: 'Tâche',
  type: TaskType.rdv,
  dueAt: DateTime(2026, 12, 10, 10),
  status: status,
  assignedTo: assignedTo,
);

Widget _calendar({
  Brightness brightness = Brightness.light,
  Map<DateTime, DayMark> marks = const {},
  ValueChanged<DateTime>? onSelectDay,
  ValueChanged<DateTime>? onChangeMonth,
}) => MaterialApp(
  theme: ThemeData(
    brightness: brightness,
    extensions: [brightness == Brightness.light ? SimoneCouleurs.clair : SimoneCouleurs.sombre],
  ),
  home: Scaffold(
    body: ListView(
      children: [
        MonthCalendar(
          month: DateTime(2026, 12),
          selectedDay: DateTime(2026, 12, 10),
          today: DateTime(2026, 12, 5),
          marks: marks,
          onSelectDay: onSelectDay ?? (_) {},
          onChangeMonth: onChangeMonth ?? (_) {},
        ),
        const CalendarLegend(),
      ],
    ),
  ),
);

void main() {
  test('la marque du jour garde le statut le plus urgent', () {
    final taken = _task(TaskStatus.prisEnCharge, assignedTo: 'a');
    final volunteered = _task(TaskStatus.aFaire, assignedTo: 'b');
    final done = _task(TaskStatus.fait, assignedTo: 'c');
    final waiting = _task(TaskStatus.enAttente);
    expect(dayMarkOf([taken, waiting, _task(TaskStatus.aFaire)]), DayMark.nobody);
    expect(dayMarkOf([taken, waiting]), DayMark.waiting);
    expect(dayMarkOf([taken, volunteered, done]), DayMark.takenCare);
    expect(dayMarkOf(const []), isNull);
  });

  testWidgets('pose les jours sous L M M J V S D, le 1er décembre 2026 un mardi', (tester) async {
    await tester.pumpWidget(_calendar());

    expect(find.text('Décembre 2026'), findsOneWidget);
    final monday = tester.getCenter(find.text('L'));
    final tuesday = tester.getCenter(find.text('M').first);
    expect(tester.getCenter(find.text('1')).dx, moreOrLessEquals(tuesday.dx));
    expect(tester.getCenter(find.text('7')).dx, moreOrLessEquals(monday.dx));
    expect(find.text('31'), findsOneWidget);
    expect(find.text('32'), findsNothing);
    expect(find.text('Tout est pris en charge'), findsOneWidget);
    expect(find.text("En attente d'une réponse"), findsOneWidget);
    expect(find.text("Il manque quelqu'un"), findsOneWidget);
  });

  testWidgets('dit le statut, aujourd\'hui et le jour choisi, aux couleurs Simone', (tester) async {
    final handle = tester.ensureSemantics();
    for (final brightness in Brightness.values) {
      final colors = brightness == Brightness.light ? SimoneCouleurs.clair : SimoneCouleurs.sombre;
      await tester.pumpWidget(
        _calendar(
          brightness: brightness,
          marks: {
            DateTime(2026, 12, 5): DayMark.takenCare,
            DateTime(2026, 12, 10): DayMark.nobody,
            DateTime(2026, 12, 12): DayMark.waiting,
          },
        ),
      );
      // Le thème passe de clair à sombre par une animation : on attend la fin.
      await tester.pumpAndSettle();

      final ten = find.bySemanticsLabel("10 décembre, il manque quelqu'un");
      expect(find.bySemanticsLabel("5 décembre, aujourd'hui, tout est pris en charge"), findsOne);
      expect(find.bySemanticsLabel("12 décembre, en attente d'une réponse"), findsOneWidget);
      expect(find.bySemanticsLabel('4 décembre'), findsOneWidget);
      expect(
        tester.getSemantics(ten),
        matchesSemantics(
          label: "10 décembre, il manque quelqu'un",
          isButton: true,
          hasTapAction: true,
          isSelected: true,
          hasSelectedState: true,
        ),
      );

      Color markColor(int day) {
        final mark = find.byKey(ValueKey('day-mark-$day'));
        final box = find.descendant(of: mark, matching: find.byType(DecoratedBox));
        return (tester.widget<DecoratedBox>(box).decoration as BoxDecoration).color!;
      }

      expect(markColor(5), colors.statutOk);
      expect(markColor(10), colors.statutPersonne);
      expect(markColor(12), colors.statutAttente);
      expect(find.byKey(const ValueKey('day-mark-4')), findsNothing);
    }
    handle.dispose();
  });

  testWidgets('choisir un jour et changer de mois préviennent la page', (tester) async {
    DateTime? chosen;
    final months = <DateTime>[];
    await tester.pumpWidget(
      _calendar(onSelectDay: (day) => chosen = day, onChangeMonth: months.add),
    );

    await tester.tap(find.text('12'));
    expect(chosen, DateTime(2026, 12, 12));
    await tester.tap(find.bySemanticsLabel('Mois précédent, novembre'));
    await tester.tap(find.bySemanticsLabel('Mois suivant, janvier'));
    expect(months, [DateTime(2026, 11), DateTime(2027, 1)]);
  });
}
