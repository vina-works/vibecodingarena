import 'package:flutter/material.dart';
import 'package:vca_dsm/vca_dsm.dart';

import '../domain/entities/task.dart';

/// Marque d'un jour du calendrier : ce qui reste le plus urgent ce jour-là.
enum DayMark { nobody, waiting, takenCare }

/// Personne passe avant en attente, qui passe avant pris en charge. Une tâche
/// « à faire » qui a un responsable, ou faite, compte comme prise en charge :
/// quelqu'un s'en occupe.
DayMark? dayMarkOf(Iterable<Task> tasks) {
  if (tasks.isEmpty) return null;
  final indications = tasks.map((task) => task.statusIndication).toSet();
  if (indications.contains(TaskStatusIndication.nobody)) return DayMark.nobody;
  if (indications.contains(TaskStatusIndication.waiting)) return DayMark.waiting;
  return DayMark.takenCare;
}

String dayMarkLabel(DayMark mark) => switch (mark) {
  DayMark.nobody => "Il manque quelqu'un",
  DayMark.waiting => "En attente d'une réponse",
  DayMark.takenCare => 'Tout est pris en charge',
};

final monthNames =
    ('janvier février mars avril mai juin juillet août '
            'septembre octobre novembre décembre')
        .split(' ');
final _shortMonthNames =
    ('Janv. Févr. Mars Avr. Mai Juin '
            'Juil. Août Sept. Oct. Nov. Déc.')
        .split(' ');
final _weekDays = 'LMMJVSD'.split('');

/// Les couleurs Simone du thème. Un thème sans l'extension (tests, écrans
/// isolés) prend la palette qui suit sa luminosité.
SimoneCouleurs simoneColorsOf(BuildContext context) {
  final theme = Theme.of(context);
  return theme.extension<SimoneCouleurs>() ??
      (theme.brightness == Brightness.dark ? SimoneCouleurs.sombre : SimoneCouleurs.clair);
}

/// Le mois d'une personne aidée : une grille du lundi au dimanche, chaque jour
/// marqué du statut le plus urgent de ses tâches, et le mois d'avant et d'après.
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.selectedDay,
    required this.today,
    required this.marks,
    required this.onSelectDay,
    required this.onChangeMonth,
  });

  /// Le premier jour du mois affiché.
  final DateTime month;
  final DateTime selectedDay;
  final DateTime today;

  /// Marque de chaque jour, la clé à minuit.
  final Map<DateTime, DayMark> marks;
  final ValueChanged<DateTime> onSelectDay;

  /// Reçoit le premier jour du mois demandé.
  final ValueChanged<DateTime> onChangeMonth;

  @override
  Widget build(BuildContext context) {
    final previous = DateTime(month.year, month.month - 1);
    final next = DateTime(month.year, month.month + 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading = month.weekday - 1;
    final title = '${_capitalize(monthNames[month.month - 1])} ${month.year}';
    final cells = <Widget>[
      for (var i = 0; i < leading; i++) const SizedBox.shrink(),
      for (var d = 1; d <= daysInMonth; d++)
        _dayCell(context, DateTime(month.year, month.month, d)),
    ];
    while (cells.length % 7 != 0) {
      cells.add(const SizedBox.shrink());
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Le mois sur sa ligne, les flèches dessous : avec un texte agrandi,
        // tout tient encore sur 375 px.
        Semantics(
          header: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 8,
          children: [
            _monthButton(previous, 'Mois précédent', Icons.chevron_left, IconAlignment.start),
            _monthButton(next, 'Mois suivant', Icons.chevron_right, IconAlignment.end),
          ],
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: _week([
            for (final day in _weekDays)
              Text(
                day,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
          ], stretch: false),
        ),
        const SizedBox(height: 4),
        Semantics(
          label: title,
          container: true,
          child: Column(
            children: [
              for (var start = 0; start < cells.length; start += 7)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  // Hauteur fixe, qui suit la taille du texte : sur un écran
                  // large, des cases carrées pousseraient la liste du jour hors de vue.
                  child: SizedBox(
                    height: MediaQuery.textScalerOf(context).scale(24) + 32,
                    child: _week(cells.sublist(start, start + 7)),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _monthButton(DateTime target, String hint, IconData icon, IconAlignment side) {
    void go() => onChangeMonth(target);
    return Semantics(
      label: '$hint, ${monthNames[target.month - 1]}',
      button: true,
      excludeSemantics: true,
      onTap: go,
      child: OutlinedButton.icon(
        onPressed: go,
        icon: Icon(icon),
        iconAlignment: side,
        label: Text(_shortMonthNames[target.month - 1]),
        style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
      ),
    );
  }

  Widget _dayCell(BuildContext context, DateTime day) {
    final scheme = Theme.of(context).colorScheme;
    final isToday = DateUtils.isSameDay(day, today);
    final isSelected = DateUtils.isSameDay(day, selectedDay);
    final mark = marks[day];
    final label = [
      '${day.day} ${monthNames[day.month - 1]}',
      if (isToday) "aujourd'hui",
      if (mark != null) dayMarkLabel(mark).toLowerCase(),
    ].join(', ');
    // Comme la maquette : trait fort pour aujourd'hui, fond sauge pour le jour choisi.
    final side = isSelected || isToday
        ? BorderSide(color: scheme.onSurface, width: isSelected ? 2 : 3)
        : BorderSide.none;
    return Semantics(
      label: label,
      button: true,
      selected: isSelected,
      excludeSemantics: true,
      onTap: () => onSelectDay(day),
      child: Material(
        color: isSelected ? scheme.primaryContainer : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: side),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => onSelectDay(day),
          child: Padding(
            padding: const EdgeInsets.only(top: 4),
            // Sur une case étroite, le chiffre se réduit plutôt que de déborder.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.topCenter,
              child: Column(
                children: [
                  Text(
                    '${day.day}',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isSelected ? scheme.onPrimaryContainer : null,
                    ),
                  ),
                  if (mark != null) DayMarkDot(mark: mark, key: ValueKey('day-mark-${day.day}')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Une semaine : sept colonnes égales, les mêmes pour les initiales et les jours.
Widget _week(List<Widget> days, {bool stretch = true}) => Row(
  crossAxisAlignment: stretch ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
  children: [
    for (var i = 0; i < days.length; i++)
      Expanded(
        child: Padding(
          padding: EdgeInsets.only(left: i == 0 ? 0 : 2, right: i == 6 ? 0 : 2),
          child: days[i],
        ),
      ),
  ],
);

String _capitalize(String word) => word[0].toUpperCase() + word.substring(1);

/// Marque d'un jour : un point pour en attente et pris en charge, un « ! »
/// cerclé pour personne, qui doit sauter aux yeux.
class DayMarkDot extends StatelessWidget {
  const DayMarkDot({super.key, required this.mark});

  final DayMark mark;

  @override
  Widget build(BuildContext context) {
    final colors = simoneColorsOf(context);
    if (mark == DayMark.nobody) {
      return DecoratedBox(
        decoration: BoxDecoration(color: colors.statutPersonne, shape: BoxShape.circle),
        child: SizedBox.square(
          dimension: 18,
          child: Center(
            child: Text(
              '!',
              style: TextStyle(
                color: colors.statutPersonneFond,
                fontSize: 12,
                height: 1,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: mark == DayMark.waiting ? colors.statutAttente : colors.statutOk,
          shape: BoxShape.circle,
        ),
        child: const SizedBox.square(dimension: 10),
      ),
    );
  }
}

/// La légende sous le calendrier : la couleur n'est jamais seule, chaque
/// marque a son mot.
class CalendarLegend extends StatelessWidget {
  const CalendarLegend({super.key});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        for (final mark in [DayMark.takenCare, DayMark.waiting, DayMark.nobody])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(child: DayMarkDot(mark: mark)),
              const SizedBox(width: 8),
              Flexible(child: Text(dayMarkLabel(mark))),
            ],
          ),
      ],
    );
  }
}
