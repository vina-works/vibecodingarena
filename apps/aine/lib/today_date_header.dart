import 'dart:async';

import 'package:flutter/material.dart';

const _weekdays = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
const _months = [
  'janvier',
  'février',
  'mars',
  'avril',
  'mai',
  'juin',
  'juillet',
  'août',
  'septembre',
  'octobre',
  'novembre',
  'décembre',
];

/// La date du jour en tête de l'accueil, comme sur la maquette « Ma journée » : le jour sur un
/// bandeau vert foncé, puis le numéro en grand et le mois.
///
/// Version en une ligne : l'accueil ne défile pas sur 375 x 667 (#310), et la place laissée par
/// la salutation ne dépasse pas 48 px.
class TodayDateHeader extends StatefulWidget {
  const TodayDateHeader({super.key, this.now = DateTime.now});

  /// L'heure courante. Remplacée dans les tests pour passer minuit.
  final DateTime Function() now;

  @override
  State<TodayDateHeader> createState() => _TodayDateHeaderState();
}

class _TodayDateHeaderState extends State<TodayDateHeader> {
  late DateTime _day;
  Timer? _midnight;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _day = widget.now();
    _scheduleMidnight();
    // Une app restée ouverte la nuit, puis rouverte : la date doit déjà être celle du jour.
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  /// L'accueil reste souvent ouvert des jours entiers : la date change seule à minuit.
  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = widget.now();
    final next = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now), () {
      _refresh();
      _scheduleMidnight();
    });
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _day = widget.now());
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final weekday = _weekdays[_day.weekday - 1];
    final month = _months[_day.month - 1];
    final title = theme.textTheme.titleLarge ?? const TextStyle();
    return Semantics(
      header: true,
      label: "Aujourd'hui, ${weekday.toLowerCase()} ${_day.day} $month",
      excludeSemantics: true,
      child: Card(
        clipBehavior: Clip.antiAlias,
        // La hauteur suit la taille du texte choisie sur le téléphone : un réglage agrandi
        // agrandit la date au lieu de la couper.
        child: SizedBox(
          height: MediaQuery.textScalerOf(context).scale(36) + 6,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Le bandeau prend au plus la moitié de la ligne, même avec un texte très agrandi.
              Flexible(
                child: ColoredBox(
                  color: scheme.primary,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          weekday,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: 26,
                            height: 1.2,
                            fontWeight: FontWeight.bold,
                            color: scheme.onPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                  // Les dates longues (« Mercredi 30 septembre ») réduisent un peu le numéro
                  // et le mois plutôt que de déborder ou de passer à la ligne.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text('${_day.day}', style: title.copyWith(fontSize: 36, height: 1.0)),
                        const SizedBox(width: 10),
                        Text(month, style: title.copyWith(fontSize: 26, height: 1.2)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
