import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vca_activities/vca_activities.dart';
import 'package:vca_dsm/vca_dsm.dart';
import 'package:vca_journal/vca_journal.dart';

import 'elder_error_message.dart';
import 'recap_speech.dart';
import 'speech.dart';

/// Le seul geste de l'accueil : écouter ou arrêter le récap de la journée.
class RecapPlayer extends StatefulWidget {
  const RecapPlayer({
    super.key,
    required this.careRecipientId,
    required this.getDailyRecap,
    required this.speech,
    this.listTodayAgenda,
  });

  final String careRecipientId;
  final GetDailyRecap getDailyRecap;
  final SpeechSynthesizer speech;

  /// Ce qui est prévu aujourd'hui, activités et visites acceptées. Absent : le
  /// récap ne lit que les nouvelles publiées.
  final ListTodayAgenda? listTodayAgenda;

  @override
  State<RecapPlayer> createState() => _RecapPlayerState();
}

class _RecapPlayerState extends State<RecapPlayer> {
  bool _loading = true;
  bool _playing = false;
  bool _hasPlayed = false;
  DailyRecap? _recap;
  List<AgendaEntry> _agenda = const [];
  String? _loadError;
  String? _speechError;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool showLoading = true}) async {
    if (showLoading) {
      setState(() {
        _loading = true;
        _loadError = null;
        _speechError = null;
      });
    } else {
      setState(() {
        _loadError = null;
        _speechError = null;
      });
    }
    final day = DateTime.now();
    // Les deux sources se chargent ensemble et l'une peut tomber sans l'autre :
    // une visite prévue se lit même si les nouvelles ne sont pas arrivées.
    final agendaLoad = widget.listTodayAgenda?.call(
      careRecipientId: widget.careRecipientId,
    );
    final res = await widget.getDailyRecap(
      careRecipientId: widget.careRecipientId,
      day: day,
    );
    final agendaRes = await agendaLoad;
    if (!mounted) return;
    final agenda = agendaRes?.when(ok: (entries) => entries, err: (_) => null);
    setState(() {
      _loading = false;
      _agenda = agenda ?? const [];
      res.when(
        ok: (recap) => _recap = recap,
        err: (error) {
          // Sans nouvelles mais avec un agenda, on lit l'agenda seul.
          if (agenda != null) {
            _recap = DailyRecap(
              careRecipientId: widget.careRecipientId,
              day: day,
              entries: const [],
            );
            return;
          }
          _recap = null;
          _loadError = elderErrorMessage(
            error,
            fallback: "Votre récap n'a pas pu se charger. Réessayez.",
          );
        },
      );
    });
  }

  Future<void> _play() async {
    if (_playing) return;
    // Chaque tap relit le récap : une nouvelle publiée pendant que l'accueil
    // reste ouvert doit être prononcée, sans attendre un redémarrage.
    await _load(showLoading: false);
    if (!mounted) return;
    final recap = _recap;
    if (recap == null) return;
    final generation = ++_generation;
    setState(() {
      _playing = true;
      _hasPlayed = false;
      _speechError = null;
    });
    final res = await widget.speech.speak(
      buildRecapSpeech(recap, agenda: _agenda),
    );
    if (!mounted || generation != _generation) return;
    setState(() {
      _playing = false;
      res.when(
        ok: (_) => _hasPlayed = true,
        err: (error) {
          _hasPlayed = false;
          _speechError = error.message;
        },
      );
    });
  }

  @override
  void dispose() {
    _generation++;
    unawaited(widget.speech.stop());
    super.dispose();
  }

  Future<void> _stop() async {
    // Toute réponse de la lecture interrompue devient obsolète, même si une
    // nouvelle lecture a déjà commencé pendant l'appel à stop.
    final generation = ++_generation;
    setState(() {
      _playing = false;
      _hasPlayed = true;
      _speechError = null;
    });
    final res = await widget.speech.stop();
    if (!mounted || generation != _generation) return;
    res.when(
      ok: (_) {},
      err: (error) => setState(() {
        _hasPlayed = false;
        _speechError = error.message;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_loading) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: 'Chargement',
            child: const CircularProgressIndicator(),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: SimoneTaille.senior.cible,
            child: FilledButton(onPressed: null, child: Text('Préparation')),
          ),
        ],
      );
    }
    if (_loadError case final message?) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _load,
            icon: const Icon(Icons.refresh, size: 32),
            label: const Text('Réessayer'),
          ),
        ],
      );
    }

    final label = _playing
        ? 'Arrêter'
        : _hasPlayed
        ? 'Réécouter'
        : 'Écouter';
    final icon = _playing
        ? Icons.stop
        : _hasPlayed
        ? Icons.replay
        : Icons.play_arrow;
    final scheme = theme.colorScheme;
    // Le bouton « Écouter ma journée » de la maquette : une pilule claire bordée d'encre, la
    // flèche dans un disque vert foncé. Pendant la lecture, le fond passe au vert sauge, comme un
    // bouton resté enfoncé.
    final button = SizedBox(
      width: double.infinity,
      height: SimoneTaille.senior.cible,
      child: FilledButton(
        onPressed: _playing ? _stop : _play,
        style: FilledButton.styleFrom(
          backgroundColor: _playing ? scheme.primaryContainer : scheme.surfaceContainerLowest,
          foregroundColor: scheme.onSurface,
          shape: StadiumBorder(side: BorderSide(color: scheme.onSurface, width: 3)),
          padding: const EdgeInsets.fromLTRB(10, 0, 24, 0),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
              child: SizedBox.square(
                dimension: 60,
                child: Icon(icon, size: 40, color: scheme.onPrimary),
              ),
            ),
            const SizedBox(width: 16),
            // Un texte très agrandi rapetisse un peu plutôt que de couper le mot.
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (_speechError == null) return button;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        button,
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            _speechError!,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ),
      ],
    );
  }
}
