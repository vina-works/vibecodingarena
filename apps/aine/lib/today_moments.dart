import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';

import 'elder_error_message.dart';

/// Les moments du jour, comme la liste « Aujourd'hui » de la maquette « Ma journée » : l'heure
/// en gras à gauche, puis ce qui est prévu (activités et visites acceptées).
///
/// Un jour sans rien de prévu, le bloc ne prend aucune place : l'accueil ne défile toujours pas
/// sur 375 x 667 (#310).
class TodayMoments extends StatefulWidget {
  const TodayMoments({
    super.key,
    required this.careRecipientId,
    required this.listTodayAgenda,
    this.now = DateTime.now,
  });

  final String careRecipientId;
  final ListTodayAgenda listTodayAgenda;

  /// L'heure courante. Remplacée dans les tests pour passer minuit.
  final DateTime Function() now;

  @override
  State<TodayMoments> createState() => _TodayMomentsState();
}

class _TodayMomentsState extends State<TodayMoments> {
  List<AgendaEntry> _entries = const [];
  String? _error;
  DateTime? _day;
  int _loadVersion = 0;
  Timer? _midnight;
  late final AppLifecycleListener _lifecycle;

  // L'accueil reste souvent ouvert des jours entiers : la liste se relit au retour dans l'app
  // (une visite acceptée entre-temps par la famille) et à minuit (le nouveau jour).
  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
    _load();
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    _midnight?.cancel();
    final now = widget.now().toLocal();
    final next = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(next.difference(now), _refresh);
  }

  void _refresh() {
    _scheduleMidnight();
    _load();
  }

  @override
  void dispose() {
    _midnight?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final version = ++_loadVersion;
    final day = DateUtils.dateOnly(widget.now().toLocal());
    if (_day != day) {
      setState(() {
        _day = day;
        _entries = const [];
        _error = null;
      });
    }
    final res = await widget.listTodayAgenda(careRecipientId: widget.careRecipientId);
    if (!mounted || version != _loadVersion) return;
    setState(() {
      res.when(
        ok: (entries) {
          _entries = entries;
          _error = null;
        },
        err: (error) {
          _entries = const [];
          _error = elderErrorMessage(error, fallback: "Votre journée n'a pas pu se charger.");
        },
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_error case final message?) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Semantics(
          liveRegion: true,
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.error),
          ),
        ),
      );
    }
    if (_entries.isEmpty) return const SizedBox.shrink();
    final body = theme.textTheme.bodyLarge;
    final hourStyle = theme.textTheme.titleLarge?.copyWith(fontSize: body?.fontSize);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text("Aujourd'hui", style: body?.copyWith(fontWeight: FontWeight.bold)),
          ),
          for (final (index, entry) in _entries.indexed)
            DecoratedBox(
              decoration: BoxDecoration(
                border: index == _entries.length - 1
                    ? null
                    : Border(bottom: BorderSide(color: theme.colorScheme.outlineVariant, width: 2)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Assez large pour « 18 h 30 » : les titres restent alignés entre eux.
                    SizedBox(width: 110, child: Text(_hourLabel(entry.startsAt), style: hourStyle)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(entry.title.trim(), style: body)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// « 15 h » ou « 18 h 30 », comme sur la maquette.
String _hourLabel(DateTime time) => time.minute == 0
    ? '${time.hour} h'
    : '${time.hour} h ${time.minute.toString().padLeft(2, '0')}';
