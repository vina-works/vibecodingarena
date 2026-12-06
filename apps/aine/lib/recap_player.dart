import 'dart:async';

import 'package:flutter/material.dart';
import 'package:vca_journal/vca_journal.dart';

import 'recap_speech.dart';
import 'speech.dart';

/// Le seul geste de l'accueil : écouter ou arrêter le récap de la journée.
class RecapPlayer extends StatefulWidget {
  const RecapPlayer({
    super.key,
    required this.careRecipientId,
    required this.getDailyRecap,
    required this.speech,
  });

  final String careRecipientId;
  final GetDailyRecap getDailyRecap;
  final SpeechSynthesizer speech;

  @override
  State<RecapPlayer> createState() => _RecapPlayerState();
}

class _RecapPlayerState extends State<RecapPlayer> {
  bool _loading = true;
  bool _playing = false;
  bool _refreshing = false;
  bool _hasPlayed = false;
  DailyRecap? _recap;
  String? _loadError;
  String? _speechError;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
      _speechError = null;
    });
    final res = await widget.getDailyRecap(
      careRecipientId: widget.careRecipientId,
      day: DateTime.now(),
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      res.when(
        ok: (recap) => _recap = recap,
        err: (error) {
          _recap = null;
          _loadError = error.message;
        },
      );
    });
  }

  Future<void> _play() async {
    if (_playing || _refreshing) return;
    // Relu à chaque appui : le personnel a pu publier une nouvelle depuis le
    // chargement de l'accueil. Si la relecture échoue, le récap du jour déjà
    // chargé vaut mieux que le silence.
    setState(() => _refreshing = true);
    final fetched = await widget.getDailyRecap(
      careRecipientId: widget.careRecipientId,
      day: DateTime.now(),
    );
    if (!mounted) return;
    var recap = _recap;
    fetched.when(
      ok: (fresh) => recap = fresh,
      err: (error) {
        if (recap == null || !_isToday(recap!.day)) {
          recap = null;
          _loadError = error.message;
        }
      },
    );
    _recap = recap;
    setState(() => _refreshing = false);
    if (recap == null || !_isToday(recap!.day)) return;
    final generation = ++_generation;
    setState(() {
      _playing = true;
      _hasPlayed = false;
      _speechError = null;
    });
    final res = await widget.speech.speak(buildRecapSpeech(recap!));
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
          const SizedBox(
            width: double.infinity,
            height: 180,
            child: FilledButton(
              onPressed: null,
              child: Text('Préparation'),
            ),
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
            : Icons.volume_up;
    final button = SizedBox(
      width: double.infinity,
      height: 180,
      child: FilledButton.icon(
        onPressed: _playing ? _stop : _play,
        icon: Icon(icon, size: 64),
        label: Text(
          label,
          style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold),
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

bool _isToday(DateTime day) {
  final now = DateTime.now();
  return day.year == now.year && day.month == now.month && day.day == now.day;
}
